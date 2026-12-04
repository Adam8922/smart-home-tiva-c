import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/storage/schedule_repository.dart';
import 'package:mobile_app/storage/scheduled_task.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ScheduledTask Model', () {
    test('serializes and deserializes all ScheduleAction and ScheduleStatus values', () {
      final createdAt = DateTime.utc(2026, 12, 4, 10, 0, 0);
      final executeAt = DateTime.utc(2026, 12, 4, 10, 1, 30);

      for (final action in ScheduleAction.values) {
        for (final status in ScheduleStatus.values) {
          final task = ScheduledTask(
            id: 'task_${action.name}_${status.name}',
            action: action,
            durationSeconds: 90,
            createdAt: createdAt,
            executeAt: executeAt,
            status: status,
            failureReason:
                status == ScheduleStatus.failed ? 'Bluetooth disconnected' : null,
          );

          final json = task.toJson();
          final restored = ScheduledTask.fromJson(json);

          expect(restored, equals(task));
          expect(restored.hashCode, equals(task.hashCode));
          expect(restored.action, action);
          expect(restored.status, status);
          expect(restored.durationSeconds, 90);
          expect(restored.createdAt, createdAt);
          expect(restored.executeAt, executeAt);
          expect(
            restored.failureReason,
            status == ScheduleStatus.failed ? 'Bluetooth disconnected' : null,
          );
        }
      }
    });

    test('throws FormatException on invalid action or status in JSON', () {
      expect(
        () => ScheduledTask.fromJson({
          'id': '1',
          'action': 'invalidAction',
          'durationSeconds': 10,
          'createdAt': '2026-12-04T10:00:00.000Z',
          'executeAt': '2026-12-04T10:00:10.000Z',
          'status': 'pending',
        }),
        throwsFormatException,
      );

      expect(
        () => ScheduledTask.fromJson({
          'id': '1',
          'action': 'lampOn',
          'durationSeconds': 10,
          'createdAt': '2026-12-04T10:00:00.000Z',
          'executeAt': '2026-12-04T10:00:10.000Z',
          'status': 'unknownStatus',
        }),
        throwsFormatException,
      );
    });

    test('copyWith updates status and failureReason immutably', () {
      final createdAt = DateTime.utc(2026, 12, 4, 10, 0, 0);
      final executeAt = DateTime.utc(2026, 12, 4, 10, 0, 30);
      final original = ScheduledTask(
        id: 'task_1',
        action: ScheduleAction.closeAll,
        durationSeconds: 30,
        createdAt: createdAt,
        executeAt: executeAt,
        status: ScheduleStatus.pending,
      );

      final failed = original.copyWith(
        status: ScheduleStatus.failed,
        failureReason: 'Missed while app was closed',
      );

      expect(original.status, ScheduleStatus.pending);
      expect(original.failureReason, isNull);
      expect(failed.status, ScheduleStatus.failed);
      expect(failed.failureReason, 'Missed while app was closed');
      expect(failed.id, original.id);
      expect(failed.action, ScheduleAction.closeAll);
    });
  });

  group('ScheduleRepository - Creation, Memoized Init & Persistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('createSchedule awaits memoized init, assigns unique IDs under same clock, sorts newest-first, and persists', () async {
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final repo = ScheduleRepository(clock: () => now);

      // Call createSchedule directly without calling init() first (offline)
      final first = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 30,
      );
      // Same timestamp -> counter ensures unique ID
      final second = await repo.createSchedule(
        action: ScheduleAction.plugOff,
        durationSeconds: 60,
      );

      now = now.add(const Duration(seconds: 5));
      final third = await repo.createSchedule(
        action: ScheduleAction.closeAll,
        durationSeconds: 120,
      );

      expect(first.id, isNot(equals(second.id)));
      expect(first.status, ScheduleStatus.pending);
      expect(first.executeAt, DateTime.utc(2026, 12, 4, 12, 0, 30));

      final tasks = repo.getTasks();
      expect(tasks.length, 3);
      // Newest-first by createdAt (and newer creation first on ties)
      expect(tasks[0].id, third.id);
      expect(tasks[1].id, second.id);
      expect(tasks[2].id, first.id);

      repo.dispose();

      // Re-hydrate in a fresh repository instance at same time
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(ScheduleRepository.storageKey);
      expect(raw, isNotNull);
      expect(raw!.length, 3);

      final repo2 = ScheduleRepository(
        preferences: prefs,
        clock: () => now,
      );
      await repo2.init();
      // Calling init() multiple times is memoized
      await repo2.init();

      final hydrated = repo2.getTasks();
      expect(hydrated.length, 3);
      expect(hydrated.map((t) => t.id).toList(), [third.id, second.id, first.id]);

      repo2.dispose();
    });

    test('createSchedule rejects non-positive durationSeconds', () async {
      final repo = ScheduleRepository(
        clock: () => DateTime.utc(2026, 12, 4, 12, 0, 0),
      );
      await repo.init();

      expect(
        () => repo.createSchedule(action: ScheduleAction.lampOn, durationSeconds: 0),
        throwsArgumentError,
      );
      expect(
        () => repo.createSchedule(action: ScheduleAction.lampOn, durationSeconds: -5),
        throwsArgumentError,
      );
      expect(repo.getTasks(), isEmpty);

      repo.dispose();
    });

    test('init ignores corrupted JSON entries safely', () async {
      final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final valid = ScheduledTask(
        id: 'valid_1',
        action: ScheduleAction.lampOff,
        durationSeconds: 45,
        createdAt: now,
        executeAt: now.add(const Duration(seconds: 45)),
        status: ScheduleStatus.pending,
      );
      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: [
          jsonEncode(valid.toJson()),
          'not-json',
          '{"id": "bad", "action": "bogus"}',
        ],
      });

      final repo = ScheduleRepository(clock: () => now);
      await repo.init();

      expect(repo.getTasks(), [valid]);
      repo.dispose();
    });
  });

  group('ScheduleRepository - Startup Missed Failure & Pruning', () {
    test('init marks persisted pending tasks with executeAt <= clock() as failed ("Missed while app was closed")', () async {
      final t0 = DateTime.utc(2026, 12, 4, 10, 0, 0);
      final duePast = ScheduledTask(
        id: 'past_due',
        action: ScheduleAction.lampOn,
        durationSeconds: 30,
        createdAt: t0,
        executeAt: t0.add(const Duration(seconds: 30)),
        status: ScheduleStatus.pending,
      );
      final dueExact = ScheduledTask(
        id: 'exact_due',
        action: ScheduleAction.plugOff,
        durationSeconds: 60,
        createdAt: t0.add(const Duration(seconds: 1)),
        executeAt: t0.add(const Duration(seconds: 61)),
        status: ScheduleStatus.pending,
      );
      final futurePending = ScheduledTask(
        id: 'future_pending',
        action: ScheduleAction.closeAll,
        durationSeconds: 120,
        createdAt: t0.add(const Duration(seconds: 2)),
        executeAt: t0.add(const Duration(seconds: 122)),
        status: ScheduleStatus.pending,
      );
      final alreadyCompleted = ScheduledTask(
        id: 'done',
        action: ScheduleAction.lampOff,
        durationSeconds: 10,
        createdAt: t0.subtract(const Duration(minutes: 5)),
        executeAt: t0.subtract(const Duration(minutes: 4, seconds: 50)),
        status: ScheduleStatus.completed,
      );

      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: [
          jsonEncode(duePast.toJson()),
          jsonEncode(dueExact.toJson()),
          jsonEncode(futurePending.toJson()),
          jsonEncode(alreadyCompleted.toJson()),
        ],
      });

      final startupClock = t0.add(const Duration(seconds: 61)); // duePast < now, dueExact == now, futurePending > now
      final repo = ScheduleRepository(clock: () => startupClock);
      await repo.init();

      final tasks = repo.getTasks();
      expect(tasks.length, 4);

      final byId = {for (final t in tasks) t.id: t};
      expect(byId['past_due']!.status, ScheduleStatus.failed);
      expect(byId['past_due']!.failureReason, 'Missed while app was closed');
      expect(byId['exact_due']!.status, ScheduleStatus.failed);
      expect(byId['exact_due']!.failureReason, 'Missed while app was closed');
      expect(byId['future_pending']!.status, ScheduleStatus.pending);
      expect(byId['future_pending']!.failureReason, isNull);
      expect(byId['done']!.status, ScheduleStatus.completed);

      // Verify updated statuses were persisted back to SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final repo2 = ScheduleRepository(
        preferences: prefs,
        clock: () => startupClock,
      );
      await repo2.init();
      final byId2 = {for (final t in repo2.getTasks()) t.id: t};
      expect(byId2['past_due']!.status, ScheduleStatus.failed);
      expect(byId2['exact_due']!.status, ScheduleStatus.failed);

      repo.dispose();
      repo2.dispose();
    });

    test('init prunes to 50 items removing oldest finished by createdAt first, then oldest pending', () async {
      final base = DateTime.utc(2026, 12, 4, 10, 0, 0);
      final rawTasks = <String>[];

      // Create 20 pending tasks (older createdAt: minutes 1..20, future executeAt)
      // and 35 finished tasks (newer createdAt: minutes 21..55).
      // Total = 55 -> must prune 5 oldest finished (minutes 21..25), keeping all 20 pending!
      for (var i = 1; i <= 20; i++) {
        final createdAt = base.add(Duration(minutes: i));
        rawTasks.add(jsonEncode(ScheduledTask(
          id: 'pending_$i',
          action: ScheduleAction.lampOn,
          durationSeconds: 3600,
          createdAt: createdAt,
          executeAt: createdAt.add(const Duration(hours: 2)),
          status: ScheduleStatus.pending,
        ).toJson()));
      }
      for (var i = 21; i <= 55; i++) {
        final createdAt = base.add(Duration(minutes: i));
        rawTasks.add(jsonEncode(ScheduledTask(
          id: 'finished_$i',
          action: ScheduleAction.plugOff,
          durationSeconds: 30,
          createdAt: createdAt,
          executeAt: createdAt.add(const Duration(seconds: 30)),
          status: i.isEven ? ScheduleStatus.completed : ScheduleStatus.failed,
          failureReason: i.isOdd ? 'Timeout' : null,
        ).toJson()));
      }

      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: rawTasks,
      });

      final repo = ScheduleRepository(
        clock: () => base.add(const Duration(minutes: 60)),
      );
      await repo.init();

      final tasks = repo.getTasks();
      expect(tasks.length, 50);
      final ids = tasks.map((t) => t.id).toSet();
      // All 20 pending tasks preserved even though they are older than finished_21..25
      for (var i = 1; i <= 20; i++) {
        expect(ids.contains('pending_$i'), isTrue);
      }
      // Oldest 5 finished (21..25) pruned; 26..55 kept
      for (var i = 21; i <= 25; i++) {
        expect(ids.contains('finished_$i'), isFalse);
      }
      for (var i = 26; i <= 55; i++) {
        expect(ids.contains('finished_$i'), isTrue);
      }

      repo.dispose();
    });

    test('createSchedule prunes oldest finished first, then oldest pending when all 50 are pending', () async {
      final base = DateTime.utc(2026, 12, 4, 10, 0, 0);
      final rawTasks = <String>[];
      // 49 pending (minutes 2..50) + 1 finished (minute 1)
      rawTasks.add(jsonEncode(ScheduledTask(
        id: 'finished_oldest',
        action: ScheduleAction.lampOff,
        durationSeconds: 10,
        createdAt: base.add(const Duration(minutes: 1)),
        executeAt: base.add(const Duration(minutes: 1, seconds: 10)),
        status: ScheduleStatus.completed,
      ).toJson()));
      for (var i = 2; i <= 50; i++) {
        final createdAt = base.add(Duration(minutes: i));
        rawTasks.add(jsonEncode(ScheduledTask(
          id: 'pending_$i',
          action: ScheduleAction.lampOn,
          durationSeconds: 3600,
          createdAt: createdAt,
          executeAt: createdAt.add(const Duration(hours: 2)),
          status: ScheduleStatus.pending,
        ).toJson()));
      }

      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: rawTasks,
      });

      var now = base.add(const Duration(minutes: 51));
      final repo = ScheduleRepository(clock: () => now);
      await repo.init();
      expect(repo.getTasks().length, 50);

      // 51st task -> drops finished_oldest
      final created51 = await repo.createSchedule(
        action: ScheduleAction.closeAll,
        durationSeconds: 120,
      );
      expect(repo.getTasks().length, 50);
      expect(repo.getTasks().any((t) => t.id == 'finished_oldest'), isFalse);
      expect(repo.getTasks().first.id, created51.id);

      // 52nd task (now all 50 are pending) -> drops pending_2 (oldest pending)
      now = now.add(const Duration(minutes: 1));
      final created52 = await repo.createSchedule(
        action: ScheduleAction.plugOn,
        durationSeconds: 90,
      );
      expect(repo.getTasks().length, 50);
      expect(repo.getTasks().any((t) => t.id == 'pending_2'), isFalse);
      expect(repo.getTasks().any((t) => t.id == 'pending_3'), isTrue);
      expect(repo.getTasks().first.id, created52.id);

      repo.dispose();
    });
  });

  group('ScheduleRepository - Deletion, Clear History, Countdown & Ticker', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('deleteSchedule removes pending or finished task and persists', () async {
      final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final repo = ScheduleRepository(clock: () => now);
      final t1 = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 30,
      );
      final t2 = await repo.createSchedule(
        action: ScheduleAction.plugOn,
        durationSeconds: 60,
      );

      await repo.deleteSchedule(t1.id);
      expect(repo.getTasks().map((t) => t.id).toList(), [t2.id]);

      // Verify persistence
      final prefs = await SharedPreferences.getInstance();
      final repo2 = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo2.init();
      expect(repo2.getTasks().map((t) => t.id).toList(), [t2.id]);

      repo.dispose();
      repo2.dispose();
    });

    test('clearFinishedHistory removes completed and failed tasks while keeping pending tasks', () async {
      final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final completed = ScheduledTask(
        id: 'completed_1',
        action: ScheduleAction.lampOff,
        durationSeconds: 10,
        createdAt: now.subtract(const Duration(minutes: 2)),
        executeAt: now.subtract(const Duration(minutes: 1, seconds: 50)),
        status: ScheduleStatus.completed,
      );
      final failed = ScheduledTask(
        id: 'failed_1',
        action: ScheduleAction.plugOff,
        durationSeconds: 15,
        createdAt: now.subtract(const Duration(minutes: 1)),
        executeAt: now.subtract(const Duration(seconds: 45)),
        status: ScheduleStatus.failed,
        failureReason: 'Bluetooth disconnected',
      );
      final pending = ScheduledTask(
        id: 'pending_1',
        action: ScheduleAction.closeAll,
        durationSeconds: 120,
        createdAt: now,
        executeAt: now.add(const Duration(seconds: 120)),
        status: ScheduleStatus.pending,
      );

      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: [
          jsonEncode(pending.toJson()),
          jsonEncode(failed.toJson()),
          jsonEncode(completed.toJson()),
        ],
      });

      final repo = ScheduleRepository(clock: () => now);
      await repo.init();
      expect(repo.getTasks().length, 3);
      expect(repo.hasFinishedTasks, isTrue);

      await repo.clearFinishedHistory();

      expect(repo.getTasks(), [pending]);
      expect(repo.hasFinishedTasks, isFalse);

      // Verify persisted
      final prefs = await SharedPreferences.getInstance();
      final repo2 = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo2.init();
      expect(repo2.getTasks(), [pending]);

      repo.dispose();
      repo2.dispose();
    });

    test('remainingDuration computes countdown against injected clock and formats HH:MM:SS', () async {
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final repo = ScheduleRepository(clock: () => now);
      final task = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 3665, // 01:01:05
      );

      expect(repo.remainingDuration(task), const Duration(seconds: 3665));
      expect(
        ScheduleRepository.formatDuration(repo.remainingDuration(task)),
        '01:01:05',
      );
      expect(repo.pendingCount, 1);
      expect(repo.shortestRemainingDuration, const Duration(seconds: 3665));

      now = now.add(const Duration(seconds: 65));
      expect(repo.remainingDuration(task), const Duration(hours: 1));
      expect(
        ScheduleRepository.formatDuration(repo.remainingDuration(task)),
        '01:00:00',
      );

      // Clamps to zero past executeAt
      now = now.add(const Duration(hours: 2));
      expect(repo.remainingDuration(task), Duration.zero);
      expect(
        ScheduleRepository.formatDuration(repo.remainingDuration(task)),
        '00:00:00',
      );

      repo.dispose();
    });

    testWidgets('1-second periodic ticker notifies only while pending tasks exist and stops on delete/dispose', (tester) async {
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();

      var notifications = 0;
      repo.addListener(() => notifications++);

      // No pending tasks -> pumping seconds does not tick
      await tester.pump(const Duration(seconds: 3));
      expect(notifications, 0);

      // Create pending task -> starts 1-second ticker
      final created = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 10,
      );
      await tester.pump();
      notifications = 0;

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(notifications, 1);

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(notifications, 2);

      // Delete the only pending task -> ticker stops
      await repo.deleteSchedule(created.id);
      await tester.pump();
      notifications = 0;

      await tester.pump(const Duration(seconds: 3));
      expect(notifications, 0);

      // Re-create and dispose -> ticker cancels cleanly without firing
      await repo.createSchedule(
        action: ScheduleAction.plugOn,
        durationSeconds: 10,
      );
      await tester.pump();
      notifications = 0;
      repo.dispose();

      await tester.pump(const Duration(seconds: 3));
      expect(notifications, 0);
    });
  });

  group('ScheduleRepository - Live Execution', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
        'marks due task Failed ("Bluetooth disconnected") when no notifier is attached or !canControl',
        (tester) async {
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();

      // 1. No notifier attached
      final t1 = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 2,
      );
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();

      expect(repo.getTasks().first.id, t1.id);
      expect(repo.getTasks().first.status, ScheduleStatus.failed);
      expect(repo.getTasks().first.failureReason, 'Bluetooth disconnected');

      // 2. Notifier attached, but disconnected (!canControl)
      final transport = MockBluetoothTransport(autoAck: true);
      final notifier = ApplianceStateNotifier(transport: transport);
      repo.attachNotifier(notifier);

      final t2 = await repo.createSchedule(
        action: ScheduleAction.plugOn,
        durationSeconds: 2,
      );
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();

      final updatedT2 = repo.getTasks().firstWhere((t) => t.id == t2.id);
      expect(updatedT2.status, ScheduleStatus.failed);
      expect(updatedT2.failureReason, 'Bluetooth disconnected');
      expect(transport.sentLines, isEmpty);

      repo.dispose();
      notifier.dispose();
      await transport.dispose();
    });

    testWidgets(
        'connected due tasks dispatch setLamp, setPlug, and closeAll (including already-off) and transition to Completed',
        (tester) async {
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final transport = MockBluetoothTransport(autoAck: true);
      final notifier = ApplianceStateNotifier(transport: transport);
      await notifier.connect('00:14:03:05:5A:B1');
      transport.clearSentLines();

      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();
      repo.attachNotifier(notifier);

      // Lamp ON
      final lampOnTask = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        repo.getTasks().firstWhere((t) => t.id == lampOnTask.id).status,
        ScheduleStatus.completed,
      );
      expect(notifier.state.isLampOn, isTrue);
      expect(transport.sentLines, ['LAMP:1']);

      // Plug ON
      transport.clearSentLines();
      final plugOnTask = await repo.createSchedule(
        action: ScheduleAction.plugOn,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        repo.getTasks().firstWhere((t) => t.id == plugOnTask.id).status,
        ScheduleStatus.completed,
      );
      expect(notifier.state.isPlugOn, isTrue);
      expect(transport.sentLines, ['PLUG:1']);

      // Close All while both Lamp and Plug are ON
      transport.clearSentLines();
      final closeAllActiveTask = await repo.createSchedule(
        action: ScheduleAction.closeAll,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        repo.getTasks().firstWhere((t) => t.id == closeAllActiveTask.id).status,
        ScheduleStatus.completed,
      );
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(transport.sentLines, ['LAMP:0', 'PLUG:0']);

      // Close All when both Lamp and Plug are ALREADY OFF -> succeeds without wire commands
      transport.clearSentLines();
      final closeAllAlreadyOffTask = await repo.createSchedule(
        action: ScheduleAction.closeAll,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      final finishedCloseAll =
          repo.getTasks().firstWhere((t) => t.id == closeAllAlreadyOffTask.id);
      expect(finishedCloseAll.status, ScheduleStatus.completed);
      expect(finishedCloseAll.failureReason, isNull);
      expect(transport.sentLines, isEmpty);

      // Lamp OFF & Plug OFF explicitly
      await notifier.setLamp(true);
      await notifier.setPlug(true);
      transport.clearSentLines();

      final lampOffTask = await repo.createSchedule(
        action: ScheduleAction.lampOff,
        durationSeconds: 1,
      );
      final plugOffTask = await repo.createSchedule(
        action: ScheduleAction.plugOff,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        repo.getTasks().firstWhere((t) => t.id == lampOffTask.id).status,
        ScheduleStatus.completed,
      );
      expect(
        repo.getTasks().firstWhere((t) => t.id == plugOffTask.id).status,
        ScheduleStatus.completed,
      );
      expect(notifier.state.isLampOn, isFalse);
      expect(notifier.state.isPlugOn, isFalse);
      expect(transport.sentLines, containsAll(['LAMP:0', 'PLUG:0']));

      // Verify persisted completion
      final repo2 = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo2.init();
      expect(
        repo2.getTasks().every((t) => t.status == ScheduleStatus.completed),
        isTrue,
      );

      repo.dispose();
      repo2.dispose();
      notifier.dispose();
      await transport.dispose();
    });

    testWidgets(
        'active-dispatch guard prevents duplicate execution across ticks and ACK timeout transitions task to Failed',
        (tester) async {
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final transport = MockBluetoothTransport(autoAck: false);
      final notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(milliseconds: 2500),
      );
      final connectFuture = notifier.connect('00:14:03:05:5A:B1');
      await tester.pump();
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:25.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();

      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();
      repo.attachNotifier(notifier);

      final task = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 2,
      );

      // Tick 1: t = 1s (not due yet)
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(transport.sentLines, isEmpty);
      expect(repo.getTasks().single.status, ScheduleStatus.pending);

      // Tick 2: t = 2s (due -> dispatches LAMP:1 once, awaits ACK)
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(transport.sentLines, ['LAMP:1']);
      expect(repo.getTasks().single.status, ScheduleStatus.pending);

      // Tick 3: t = 3s (still awaiting 2.5s ACK -> guard prevents duplicate send)
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(transport.sentLines, ['LAMP:1']);
      expect(repo.getTasks().single.status, ScheduleStatus.pending);

      // Advance past 2.5s command timeout -> task transitions to Failed
      now = now.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();

      final failedTask = repo.getTasks().firstWhere((t) => t.id == task.id);
      expect(failedTask.status, ScheduleStatus.failed);
      expect(failedTask.failureReason, 'Command timed out: LAMP:1');
      expect(transport.sentLines, ['LAMP:1']);

      repo.dispose();
      notifier.dispose();
      await transport.dispose();
    });

    testWidgets(
        'deleting a pending task mid-flight while awaiting ACK skips re-adding or updating on completion',
        (tester) async {
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final transport = MockBluetoothTransport(autoAck: false);
      final notifier = ApplianceStateNotifier(
        transport: transport,
        commandTimeout: const Duration(seconds: 5),
      );
      final connectFuture = notifier.connect('00:14:03:05:5A:B1');
      await tester.pump();
      transport.emitIncomingLines([
        'LAMP:0',
        'PLUG:0',
        'DOOR:CLOSED',
        'TEMP:25.0',
        'LIMIT:30',
        'ALARM:0',
      ]);
      await connectFuture;
      transport.clearSentLines();

      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();
      repo.attachNotifier(notifier);

      // Case A: deleted mid-flight, then ACK arrives
      final t1 = await repo.createSchedule(
        action: ScheduleAction.plugOn,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(transport.sentLines, ['PLUG:1']);
      expect(repo.getTasks().length, 1);

      await repo.deleteSchedule(t1.id);
      expect(repo.getTasks(), isEmpty);

      transport.emitIncomingLine('ACK:PLUG:1');
      await tester.pump();
      expect(repo.getTasks(), isEmpty);

      // Case B: deleted mid-flight, then ACK times out
      transport.clearSentLines();
      final t2 = await repo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 1,
      );
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(transport.sentLines, ['LAMP:1']);

      await repo.deleteSchedule(t2.id);
      expect(repo.getTasks(), isEmpty);

      // Advance past commandTimeout
      now = now.add(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      expect(repo.getTasks(), isEmpty);

      // Verify SharedPreferences remains empty too
      final repo2 = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo2.init();
      expect(repo2.getTasks(), isEmpty);

      repo.dispose();
      repo2.dispose();
      notifier.dispose();
      await transport.dispose();
    });
  });
}
