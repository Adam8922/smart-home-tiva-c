import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/appliance_state_notifier.dart';
import 'scheduled_task.dart';

/// Persistent repository for app-side one-shot countdown [ScheduledTask] items.
class ScheduleRepository extends ChangeNotifier {
  /// The key used to persist serialized schedules in [SharedPreferences].
  static const String storageKey = 'scheduled_tasks';

  /// Strict maximum number of schedule records retained.
  static const int maxCapacity = 50;

  final DateTime Function() _clock;
  ApplianceStateNotifier? _notifier;
  SharedPreferences? _prefs;
  Future<void>? _initFuture;
  Timer? _ticker;
  int _idCounter = 0;
  bool _disposed = false;

  final List<ScheduledTask> _tasks = [];
  final Set<String> _dispatchingTaskIds = {};
  final StreamController<List<ScheduledTask>> _tasksController =
      StreamController<List<ScheduledTask>>.broadcast();

  /// Creates a [ScheduleRepository] with optional [preferences] and injectable [clock].
  ScheduleRepository({
    SharedPreferences? preferences,
    DateTime Function()? clock,
  })  : _prefs = preferences,
        _clock = clock ?? DateTime.now;

  /// Binds or replaces the active [ApplianceStateNotifier] used to execute due tasks.
  void attachNotifier(ApplianceStateNotifier? notifier) {
    _notifier = notifier;
  }

  /// Hydrates persisted tasks once (memoized across concurrent/repeated calls).
  Future<void> init([SharedPreferences? preferences]) {
    if (preferences != null) {
      _prefs ??= preferences;
    }
    return _initFuture ??= _performInit();
  }

  Future<void> _performInit() async {
    _prefs ??= await SharedPreferences.getInstance();
    _tasks.clear();

    final rawList = _prefs?.getStringList(storageKey);
    var modified = false;
    if (rawList != null) {
      final now = _clock();
      for (final raw in rawList) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            var task = ScheduledTask.fromJson(decoded);
            if (task.status == ScheduleStatus.pending &&
                !task.executeAt.isAfter(now)) {
              task = task.copyWith(
                status: ScheduleStatus.failed,
                failureReason: 'Missed while app was closed',
              );
              modified = true;
            }
            _tasks.add(task);
          }
        } catch (_) {
          // Skip corrupted or unparseable entries safely.
        }
      }
      _sortNewestFirst();
      if (_pruneToCapacity()) {
        modified = true;
      }
      if (modified) {
        await _persist();
      }
    }

    if (!_disposed) {
      _syncTicker();
      _emitChange();
    }
  }

  /// Returns an unmodifiable snapshot of tasks sorted newest-first by `createdAt`.
  List<ScheduledTask> getTasks() => List.unmodifiable(_tasks);

  /// Broadcast stream emitting updated task lists whenever stored tasks change.
  Stream<List<ScheduledTask>> get tasksStream => _tasksController.stream;

  /// Number of currently pending schedules.
  int get pendingCount =>
      _tasks.where((t) => t.status == ScheduleStatus.pending).length;

  /// Whether at least one finished (`completed` or `failed`) task exists.
  bool get hasFinishedTasks =>
      _tasks.any((t) => t.status != ScheduleStatus.pending);

  /// Shortest remaining duration among pending tasks, or `null` if none are pending.
  Duration? get shortestRemainingDuration {
    Duration? shortest;
    for (final task in _tasks) {
      if (task.status != ScheduleStatus.pending) continue;
      final remaining = remainingDuration(task);
      if (shortest == null || remaining < shortest) {
        shortest = remaining;
      }
    }
    return shortest;
  }

  /// Computes non-negative remaining duration until [task.executeAt] using the injected clock.
  Duration remainingDuration(ScheduledTask task) {
    if (task.status != ScheduleStatus.pending) return Duration.zero;
    final diff = task.executeAt.difference(_clock());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Formats [duration] as `HH:MM:SS`.
  static String formatDuration(Duration duration) {
    final totalSeconds = duration.isNegative ? 0 : duration.inSeconds;
    final hours = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  /// Creates and persists a new pending [ScheduledTask] with [durationSeconds] > 0.
  ///
  /// Safe to call while Bluetooth is disconnected.
  Future<ScheduledTask> createSchedule({
    required ScheduleAction action,
    required int durationSeconds,
  }) async {
    if (durationSeconds <= 0) {
      throw ArgumentError.value(
        durationSeconds,
        'durationSeconds',
        'Duration must be greater than 0 seconds.',
      );
    }

    await init();

    final now = _clock();
    final task = ScheduledTask(
      id: '${now.microsecondsSinceEpoch}_${_idCounter++}',
      action: action,
      durationSeconds: durationSeconds,
      createdAt: now,
      executeAt: now.add(Duration(seconds: durationSeconds)),
      status: ScheduleStatus.pending,
    );

    _insertNewestFirst(task);
    _pruneToCapacity();
    await _persist();
    if (!_disposed) {
      _syncTicker();
      _emitChange();
    }
    return task;
  }

  /// Deletes the schedule with matching [id] (cancelling a pending task or removing history).
  Future<void> deleteSchedule(String id) async {
    await init();
    final beforeLen = _tasks.length;
    _tasks.removeWhere((t) => t.id == id);
    if (_tasks.length == beforeLen) return;

    await _persist();
    if (!_disposed) {
      _syncTicker();
      _emitChange();
    }
  }

  /// Removes all finished (`completed` and `failed`) tasks while keeping `pending` tasks intact.
  Future<void> clearFinishedHistory() async {
    await init();
    final beforeLen = _tasks.length;
    _tasks.removeWhere((t) => t.status != ScheduleStatus.pending);
    if (_tasks.length == beforeLen) return;

    await _persist();
    if (!_disposed) {
      _emitChange();
    }
  }

  void _syncTicker() {
    if (_disposed) {
      _stopTicker();
      return;
    }
    final hasPending = _tasks.any((t) => t.status == ScheduleStatus.pending);
    if (hasPending) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    } else {
      _stopTicker();
    }
  }

  void _onTick() {
    if (_disposed) return;

    final now = _clock();
    final dueTasks = _tasks
        .where(
          (t) =>
              t.status == ScheduleStatus.pending &&
              !_dispatchingTaskIds.contains(t.id) &&
              !t.executeAt.isAfter(now),
        )
        .toList();

    if (dueTasks.isEmpty) {
      notifyListeners();
      return;
    }

    final notifier = _notifier;
    if (notifier == null || !notifier.state.canControl) {
      for (final due in dueTasks) {
        final idx = _tasks.indexWhere((t) => t.id == due.id);
        if (idx != -1) {
          _tasks[idx] = _tasks[idx].copyWith(
            status: ScheduleStatus.failed,
            failureReason: 'Bluetooth disconnected',
          );
        }
      }
      _syncTicker();
      unawaited(_persist());
      _emitChange();
      return;
    }

    for (final due in dueTasks.reversed) {
      _dispatchingTaskIds.add(due.id);
      unawaited(_executeTask(due, notifier));
    }
    notifyListeners();
  }

  Future<void> _executeTask(
    ScheduledTask task,
    ApplianceStateNotifier notifier,
  ) async {
    var success = false;
    String? failureReason;
    try {
      success = await _dispatchAction(notifier, task.action);
      if (!success) {
        failureReason = notifier.state.errorMessage ?? 'Command failed';
      }
    } catch (e) {
      success = false;
      failureReason = e.toString();
    } finally {
      _dispatchingTaskIds.remove(task.id);
    }

    if (_disposed) return;

    final idx = _tasks.indexWhere((t) => t.id == task.id);
    if (idx == -1) {
      // Task was deleted while command was in flight awaiting ACK.
      return;
    }

    final current = _tasks[idx];
    if (current.status != ScheduleStatus.pending) {
      return;
    }

    _tasks[idx] = current.copyWith(
      status: success ? ScheduleStatus.completed : ScheduleStatus.failed,
      failureReason: success ? null : (failureReason ?? 'Command failed'),
      clearFailureReason: success,
    );

    _syncTicker();
    await _persist();
    if (!_disposed) {
      _emitChange();
    }
  }

  Future<bool> _dispatchAction(
    ApplianceStateNotifier notifier,
    ScheduleAction action,
  ) {
    switch (action) {
      case ScheduleAction.lampOn:
        return notifier.setLamp(true);
      case ScheduleAction.lampOff:
        return notifier.setLamp(false);
      case ScheduleAction.plugOn:
        return notifier.setPlug(true);
      case ScheduleAction.plugOff:
        return notifier.setPlug(false);
      case ScheduleAction.closeAll:
        return notifier.closeAll();
    }
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Enforces [maxCapacity] by removing oldest finished tasks by `createdAt`
  /// first, then oldest pending tasks by `createdAt`.
  bool _pruneToCapacity() {
    var pruned = false;
    while (_tasks.length > maxCapacity) {
      final oldestFinishedIndex = _tasks.lastIndexWhere(
        (t) => t.status != ScheduleStatus.pending,
      );
      if (oldestFinishedIndex != -1) {
        _tasks.removeAt(oldestFinishedIndex);
      } else {
        _tasks.removeLast();
      }
      pruned = true;
    }
    return pruned;
  }

  void _insertNewestFirst(ScheduledTask task) {
    final index = _tasks.indexWhere(
      (existing) => !existing.createdAt.isAfter(task.createdAt),
    );
    if (index == -1) {
      _tasks.add(task);
    } else {
      _tasks.insert(index, task);
    }
  }

  void _sortNewestFirst() {
    final indexed = _tasks.asMap().entries.toList();
    indexed.sort((a, b) {
      final cmp = b.value.createdAt.compareTo(a.value.createdAt);
      if (cmp != 0) return cmp;
      return a.key.compareTo(b.key);
    });
    _tasks
      ..clear()
      ..addAll(indexed.map((e) => e.value));
  }

  Future<void> _persist() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final stringList = _tasks.map((t) => jsonEncode(t.toJson())).toList();
    await prefs.setStringList(storageKey, stringList);
  }

  void _emitChange() {
    if (_disposed) return;
    _tasksController.add(getTasks());
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _notifier = null;
    _dispatchingTaskIds.clear();
    _stopTicker();
    _tasksController.close();
    super.dispose();
  }
}
