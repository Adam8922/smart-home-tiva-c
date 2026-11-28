import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import '../protocol/events.dart';
import 'door_event.dart';

/// Persistent repository for door contact state transition logs with edge
/// deduplication and a strict 20-item FIFO capacity cap.
class DoorLogRepository {
  /// The key used to persist the serialized door log list in [SharedPreferences].
  static const String storageKey = 'door_event_logs';

  /// Strict maximum number of events retained in memory and persistent storage.
  static const int maxCapacity = 20;

  SharedPreferences? _prefs;
  final List<DoorEvent> _events = [];
  final StreamController<List<DoorEvent>> _eventsController =
      StreamController<List<DoorEvent>>.broadcast();

  /// Constructs a [DoorLogRepository], optionally injecting a [SharedPreferences] instance.
  DoorLogRepository({SharedPreferences? preferences}) : _prefs = preferences;

  /// Initializes the repository by hydrating previously stored events from [SharedPreferences].
  ///
  /// Can optionally accept an injected [preferences] instance.
  Future<void> init([SharedPreferences? preferences]) async {
    if (preferences != null) {
      _prefs = preferences;
    }
    _prefs ??= await SharedPreferences.getInstance();

    _events.clear();
    final rawList = _prefs?.getStringList(storageKey);
    if (rawList != null) {
      for (final raw in rawList) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            _events.add(DoorEvent.fromJson(decoded));
          }
        } catch (_) {
          // Skip corrupted or unparseable entries safely.
        }
      }
      // Guarantee newest first ordering
      _events.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      // Enforce 20-capacity cap on hydrated items
      while (_events.length > maxCapacity) {
        _events.removeLast();
      }
    }
  }

  /// Returns the current list of door transition events, sorted newest first.
  List<DoorEvent> getEvents() => List.unmodifiable(_events);

  /// Broadcast stream emitting updated event lists whenever a new transition
  /// is recorded or history is cleared.
  Stream<List<DoorEvent>> get eventsStream => _eventsController.stream;

  /// Records a door state transition if [newState] differs from the most recent event.
  ///
  /// Returns `true` if the transition was genuine and recorded, or `false` if it
  /// was deduplicated (identical to the previous recorded state).
  ///
  /// Enforces a strict 20-item FIFO cap by discarding the oldest records when
  /// capacity is exceeded.
  Future<bool> recordTransition(DoorState newState, {DateTime? timestamp}) async {
    // Edge deduplication: if the latest event has the same state, ignore.
    if (_events.isNotEmpty && _events.first.state == newState) {
      return false;
    }

    final event = DoorEvent(
      state: newState,
      timestamp: timestamp ?? DateTime.now(),
    );

    // Insert at index 0 (newest first)
    _events.insert(0, event);

    // Enforce strict 20-item FIFO capacity cap (drops oldest beyond 20 items)
    while (_events.length > maxCapacity) {
      _events.removeLast();
    }

    // Persist to SharedPreferences
    await _persist();

    // Emit updated list onto eventsStream
    _eventsController.add(getEvents());

    return true;
  }

  /// Clears all recorded events from memory and persistent storage,
  /// and emits an empty list onto [eventsStream].
  Future<void> clearHistory() async {
    _events.clear();
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
    _eventsController.add(getEvents());
  }

  /// Serializes the current events list and writes it to [SharedPreferences].
  Future<void> _persist() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    final stringList = _events.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(storageKey, stringList);
  }

  /// Closes the internal [eventsStream] controller.
  void dispose() {
    _eventsController.close();
  }
}
