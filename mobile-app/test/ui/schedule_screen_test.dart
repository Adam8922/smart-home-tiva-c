import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_app/main.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/storage/storage.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';
import 'package:mobile_app/voice/speech_to_text_service.dart';

class _NoOpSpeechService implements SpeechToTextService {
  @override
  bool get isListening => false;

  @override
  Future<SpeechInitStatus> initialize({
    SpeechServiceErrorCallback? onError,
    SpeechServiceStatusCallback? onStatus,
  }) async =>
      SpeechInitStatus.ready;

  @override
  Future<void> startListening({
    required SpeechTranscriptCallback onFinalResult,
  }) async {}

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancelListening() async {}
}

void main() {
  group('AppScope & HomeAppliancesApp ScheduleRepository Injection', () {
    testWidgets(
        'HomeAppliancesApp injects initialScheduleRepository into AppScope',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await tester.runAsync(() => SharedPreferences.getInstance());
      final transport = MockBluetoothTransport(autoAck: true);
      final notifier = ApplianceStateNotifier(transport: transport);
      final scheduleRepo = ScheduleRepository(
        preferences: prefs,
        clock: () => DateTime.utc(2026, 12, 4, 12, 0, 0),
      );
      await tester.runAsync(() => scheduleRepo.init());

      await tester.pumpWidget(
        HomeAppliancesApp(
          initialTransport: transport,
          initialNotifier: notifier,
          initialScheduleRepository: scheduleRepo,
          initialSpeechService: _NoOpSpeechService(),
        ),
      );
      await tester.pumpAndSettle();

      final scope = AppScope.of(tester.element(find.byKey(const Key('home_screen'))));
      expect(scope.scheduleRepository, same(scheduleRepo));

      notifier.dispose();
      await transport.dispose();
      scheduleRepo.dispose();
    });
  });

  group('ControlsSensorsScreen - Scheduling Dashboard Card', () {
    late MockBluetoothTransport transport;
    late ApplianceStateNotifier notifier;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      transport = MockBluetoothTransport(autoAck: true);
      notifier = ApplianceStateNotifier(transport: transport);
    });

    tearDown(() async {
      notifier.dispose();
      await transport.dispose();
    });

    testWidgets(
        'displays "No active schedules" when empty, updates live countdown, and opens ScheduleScreen on tap',
        (tester) async {
      final prefs = await SharedPreferences.getInstance();
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final scheduleRepo = ScheduleRepository(
        preferences: prefs,
        clock: () => now,
      );
      await scheduleRepo.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AppScope(
            notifier: notifier,
            transport: transport,
            scheduleRepository: scheduleRepo,
            isMockTransport: true,
            child: const ControlsSensorsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cardFinder = find.byKey(const Key('scheduling_card'));
      expect(cardFinder, findsOneWidget);
      expect(find.text('Scheduling'), findsOneWidget);
      expect(find.text('No active schedules'), findsOneWidget);

      // Full-width below Lamp/Plug row
      final cardRect = tester.getRect(cardFinder);
      final lampRect = tester.getRect(find.byKey(const Key('lamp_relay_card')));
      final plugRect = tester.getRect(find.byKey(const Key('plug_relay_card')));
      expect(cardRect.top, greaterThan(lampRect.bottom));
      expect(cardRect.left, closeTo(lampRect.left, 0.5));
      expect(cardRect.right, closeTo(plugRect.right, 0.5));

      // Create two pending schedules -> shows count and shortest countdown
      await scheduleRepo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 120,
      );
      await scheduleRepo.createSchedule(
        action: ScheduleAction.closeAll,
        durationSeconds: 45,
      );
      await tester.pumpAndSettle();

      expect(find.text('2 active • Next in 00:00:45'), findsOneWidget);

      // Advance clock & pump 1 second -> live countdown updates
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('2 active • Next in 00:00:44'), findsOneWidget);

      // Tap card -> opens ScheduleScreen
      await tester.ensureVisible(cardFinder);
      await tester.pumpAndSettle();
      await tester.tap(cardFinder);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('schedule_screen')), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Schedules'), findsOneWidget);

      scheduleRepo.dispose();
    });

    testWidgets('renders Scheduling card without overflow on 320x568 narrow screen',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final scheduleRepo = ScheduleRepository(
        preferences: prefs,
        clock: () => now,
      );
      await scheduleRepo.init();
      await scheduleRepo.createSchedule(
        action: ScheduleAction.lampOn,
        durationSeconds: 45,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AppScope(
            notifier: notifier,
            transport: transport,
            scheduleRepository: scheduleRepo,
            isMockTransport: true,
            child: const ControlsSensorsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('scheduling_card')), findsOneWidget);
      expect(find.text('1 active • Next in 00:00:45'), findsOneWidget);
      expect(tester.takeException(), isNull);

      scheduleRepo.dispose();
    });
  });

  group('ScheduleScreen - Make a New Schedule Form', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
        'validates Hours 0-23, Minutes 0-59, Seconds 0-59, total > 0, creates schedule, and resets form',
        (tester) async {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ScheduleScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Make a New Schedule'), findsOneWidget);

      ElevatedButton createButton() => tester.widget<ElevatedButton>(
            find.byKey(const Key('create_schedule_button')),
          );

      // Initially 0h 0m 0s -> disabled
      expect(createButton().onPressed, isNull);

      // Out-of-range hours (24) -> disabled
      await tester.enterText(
          find.byKey(const Key('schedule_hours_input')), '24');
      await tester.pump();
      expect(createButton().onPressed, isNull);

      // Valid hours (1), out-of-range minutes (60) -> disabled
      await tester.enterText(
          find.byKey(const Key('schedule_hours_input')), '1');
      await tester.enterText(
          find.byKey(const Key('schedule_minutes_input')), '60');
      await tester.pump();
      expect(createButton().onPressed, isNull);

      // Valid minutes (2), out-of-range seconds (60) -> disabled
      await tester.enterText(
          find.byKey(const Key('schedule_minutes_input')), '2');
      await tester.enterText(
          find.byKey(const Key('schedule_seconds_input')), '60');
      await tester.pump();
      expect(createButton().onPressed, isNull);

      // Valid seconds (5) -> enabled (1h 2m 5s = 3725s)
      await tester.enterText(
          find.byKey(const Key('schedule_seconds_input')), '5');
      await tester.pump();
      expect(createButton().onPressed, isNotNull);

      // Select Close All action
      await tester.tap(find.byKey(const Key('action_chip_closeAll')));
      await tester.pumpAndSettle();

      // Submit
      await tester.tap(find.byKey(const Key('create_schedule_button')));
      await tester.pumpAndSettle();

      final tasks = repo.getTasks();
      expect(tasks.length, 1);
      expect(tasks.first.action, ScheduleAction.closeAll);
      expect(tasks.first.durationSeconds, 3725);
      expect(tasks.first.status, ScheduleStatus.pending);

      // Fields reset to 0 and Create Schedule disabled again
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('schedule_hours_input')))
            .controller
            ?.text,
        '0',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('schedule_minutes_input')))
            .controller
            ?.text,
        '0',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('schedule_seconds_input')))
            .controller
            ?.text,
        '0',
      );
      expect(createButton().onPressed, isNull);

      repo.dispose();
    });
  });

  group('ScheduleScreen - Task List, Live Countdown, Deletion & Clear History', () {
    testWidgets(
        'renders PENDING (live HH:MM:SS), COMPLETED, and FAILED (failureReason) cards, deletes items, and clears finished-only history',
        (tester) async {
      var now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      final pendingTask = ScheduledTask(
        id: 'pending_1',
        action: ScheduleAction.lampOn,
        durationSeconds: 45,
        createdAt: now,
        executeAt: now.add(const Duration(seconds: 45)),
        status: ScheduleStatus.pending,
      );
      final completedTask = ScheduledTask(
        id: 'completed_1',
        action: ScheduleAction.plugOff,
        durationSeconds: 30,
        createdAt: now.subtract(const Duration(minutes: 2)),
        executeAt: now.subtract(const Duration(minutes: 1, seconds: 30)),
        status: ScheduleStatus.completed,
      );
      final failedTask = ScheduledTask(
        id: 'failed_1',
        action: ScheduleAction.closeAll,
        durationSeconds: 60,
        createdAt: now.subtract(const Duration(minutes: 5)),
        executeAt: now.subtract(const Duration(minutes: 4)),
        status: ScheduleStatus.failed,
        failureReason: 'Bluetooth disconnected',
      );

      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: [
          jsonEncode(pendingTask.toJson()),
          jsonEncode(completedTask.toJson()),
          jsonEncode(failedTask.toJson()),
        ],
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ScheduleScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      // Status badges, action badges, failure reason, and live countdown
      expect(find.text('PENDING'), findsOneWidget);
      expect(find.text('00:00:45'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);
      expect(find.text('FAILED'), findsOneWidget);
      expect(find.text('Bluetooth disconnected'), findsOneWidget);

      // Live countdown updates every 1 second
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:00:44'), findsOneWidget);

      // Clear History opens dialog; Cancel keeps everything
      final clearButtonFinder =
          find.byKey(const Key('clear_schedule_history_button'));
      expect(
        tester.widget<IconButton>(clearButtonFinder).onPressed,
        isNotNull,
      );
      await tester.tap(clearButtonFinder);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Pending schedules will remain'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.getTasks().length, 3);

      // Confirm Clear History -> removes COMPLETED & FAILED, keeps PENDING
      await tester.tap(clearButtonFinder);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_clear_schedule_history_button')),
      );
      await tester.pumpAndSettle();

      expect(repo.getTasks().length, 1);
      expect(repo.getTasks().first.id, 'pending_1');
      expect(find.text('PENDING'), findsOneWidget);
      expect(find.text('COMPLETED'), findsNothing);
      expect(find.text('FAILED'), findsNothing);

      // Clear History button is now disabled because no finished tasks remain
      expect(
        tester.widget<IconButton>(clearButtonFinder).onPressed,
        isNull,
      );

      // Delete remaining pending task via per-item delete button
      final deleteBtnFinder = find.byKey(const Key('delete_schedule_pending_1'));
      await tester.ensureVisible(deleteBtnFinder);
      await tester.pumpAndSettle();
      await tester.tap(deleteBtnFinder);
      await tester.pumpAndSettle();

      expect(repo.getTasks(), isEmpty);
      expect(find.byKey(const Key('schedules_empty_state')), findsOneWidget);

      repo.dispose();
    });

    testWidgets('renders ScheduleScreen without overflow on 320x568 narrow screen',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.utc(2026, 12, 4, 12, 0, 0);
      SharedPreferences.setMockInitialValues({
        ScheduleRepository.storageKey: [
          jsonEncode(ScheduledTask(
            id: 'failed_1',
            action: ScheduleAction.closeAll,
            durationSeconds: 30,
            createdAt: now,
            executeAt: now.add(const Duration(seconds: 30)),
            status: ScheduleStatus.failed,
            failureReason: 'Missed while app was closed',
          ).toJson()),
        ],
      });
      final prefs = await SharedPreferences.getInstance();
      final repo = ScheduleRepository(preferences: prefs, clock: () => now);
      await repo.init();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ScheduleScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('create_schedule_form')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const Key('schedules_list_view')),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(find.text('Missed while app was closed'), findsOneWidget);
      expect(tester.takeException(), isNull);

      repo.dispose();
    });
  });
}
