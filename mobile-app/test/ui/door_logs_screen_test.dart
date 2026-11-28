import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/protocol/events.dart';
import 'package:mobile_app/state/state.dart';
import 'package:mobile_app/storage/door_log_repository.dart';
import 'package:mobile_app/transport/mock_bluetooth_transport.dart';
import 'package:mobile_app/ui/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('DoorLogsScreen Widget Tests', () {
    late SharedPreferences prefs;
    late DoorLogRepository repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      repository = DoorLogRepository(preferences: prefs);
      await repository.init();
    });

    tearDown(() {
      repository.dispose();
    });

    Widget createTestScreen({DoorLogRepository? repo, bool showAppBar = true}) {
      final activeRepo = repo ?? repository;
      return MaterialApp(
        theme: AppTheme.lightTheme,
        home: DoorLogsScreen(
          repository: activeRepo,
          showAppBar: showAppBar,
        ),
      );
    }

    testWidgets('renders empty state placeholder when repository has 0 events',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_empty_state')), findsOneWidget);
      expect(find.text('No door activity recorded yet'), findsOneWidget);
      expect(find.byKey(const Key('door_logs_list_view')), findsNothing);
    });

    testWidgets('renders ListView with correct badges for OPEN and CLOSED events',
        (tester) async {
      final t1 = DateTime(2026, 11, 24, 10, 0, 0);
      final t2 = DateTime(2026, 11, 24, 10, 5, 0);

      // Record CLOSED then OPEN (OPEN will be newest, index 0)
      await repository.recordTransition(DoorState.closed, timestamp: t1);
      await repository.recordTransition(DoorState.open, timestamp: t2);

      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_empty_state')), findsNothing);
      expect(find.byKey(const Key('door_logs_list_view')), findsOneWidget);

      // Verify badges
      expect(find.text('DOOR:OPEN'), findsOneWidget);
      expect(find.text('DOOR:CLOSED'), findsOneWidget);

      // Verify numbering (#1 Newest and #2)
      expect(find.textContaining('#1'), findsOneWidget);
      expect(find.textContaining('Newest'), findsOneWidget);
      expect(find.textContaining('#2'), findsOneWidget);

      // Verify badges have corresponding icons
      expect(find.byIcon(Icons.meeting_room_outlined), findsOneWidget);
      expect(find.byIcon(Icons.no_meeting_room_outlined), findsOneWidget);
    });

    testWidgets('renders formatted local timestamp correctly', (tester) async {
      final testTime = DateTime(2026, 11, 24, 14, 30, 45); // 02:30:45 PM
      await repository.recordTransition(DoorState.open, timestamp: testTime);

      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      // Check formatted timestamp string
      expect(find.text('02:30:45 PM, 24 Nov 2026'), findsOneWidget);
    });

    testWidgets(
        'Clear History action dialog opens, cancelling preserves history',
        (tester) async {
      await repository.recordTransition(DoorState.open);
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.text('DOOR:OPEN'), findsOneWidget);

      // Tap trash icon
      await tester.tap(find.byKey(const Key('clear_history_button')));
      await tester.pumpAndSettle();

      // Verify confirmation dialog
      expect(find.text('Clear Door History?'), findsOneWidget);
      expect(
        find.text('Clear Door History? This will remove all 20 recent records.'),
        findsNothing, // Dialog content vs title
      );
      expect(
        find.textContaining('This will remove all 20 recent records.'),
        findsOneWidget,
      );

      // Tap Cancel
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Events remain intact
      expect(find.text('DOOR:OPEN'), findsOneWidget);
      expect(repository.getEvents().length, 1);
    });

    testWidgets(
        'Clear History action dialog confirms, clears repository, shows snackbar, and updates to empty state',
        (tester) async {
      await repository.recordTransition(DoorState.open);
      await repository.recordTransition(DoorState.closed);
      expect(repository.getEvents().length, 2);

      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_list_view')), findsOneWidget);

      // Tap trash icon
      await tester.tap(find.byKey(const Key('clear_history_button')));
      await tester.pumpAndSettle();

      // Confirm clear
      await tester.tap(find.byKey(const Key('confirm_clear_button')));
      await tester.pumpAndSettle();

      // Verify repository is wiped
      expect(repository.getEvents(), isEmpty);

      // Verify empty state is rendered immediately
      expect(find.byKey(const Key('door_logs_empty_state')), findsOneWidget);
      expect(find.text('No door activity recorded yet'), findsOneWidget);

      // Verify snackbar is displayed
      expect(find.text('Door history cleared'), findsOneWidget);
    });

    testWidgets('resolves DoorLogRepository from AppScope when not passed directly',
        (tester) async {
      final transport = MockBluetoothTransport(autoAck: true);
      final notifier = ApplianceStateNotifier(transport: transport);

      await repository.recordTransition(DoorState.open);

      await tester.pumpWidget(
        AppScope(
          notifier: notifier,
          transport: transport,
          doorLogRepository: repository,
          isMockTransport: true,
          child: const MaterialApp(
            home: DoorLogsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DOOR:OPEN'), findsOneWidget);

      notifier.dispose();
      await transport.dispose();
    });

    testWidgets('reactively updates view when new event arrives on stream',
        (tester) async {
      await tester.pumpWidget(createTestScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_empty_state')), findsOneWidget);

      // Dynamically record a transition
      await repository.recordTransition(DoorState.closed);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('door_logs_empty_state')), findsNothing);
      expect(find.text('DOOR:CLOSED'), findsOneWidget);
    });
  });
}
