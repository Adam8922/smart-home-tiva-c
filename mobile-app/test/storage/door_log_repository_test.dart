import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobile_app/protocol/events.dart';
import 'package:mobile_app/storage/door_event.dart';
import 'package:mobile_app/storage/door_log_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DoorEvent Model', () {
    test('serializes state and ISO-8601 timestamp to JSON', () {
      final timestamp = DateTime.utc(2026, 11, 24, 13, 0, 0);
      final event = DoorEvent(state: DoorState.open, timestamp: timestamp);

      final json = event.toJson();

      expect(json['state'], 'OPEN');
      expect(json['timestamp'], '2026-11-24T13:00:00.000Z');
    });

    test('serializes CLOSED state to JSON correctly', () {
      final timestamp = DateTime.utc(2026, 11, 24, 13, 5, 0);
      final event = DoorEvent(state: DoorState.closed, timestamp: timestamp);

      final json = event.toJson();

      expect(json['state'], 'CLOSED');
      expect(json['timestamp'], '2026-11-24T13:05:00.000Z');
    });

    test('deserializes from JSON correctly with uppercase state', () {
      final json = {
        'state': 'OPEN',
        'timestamp': '2026-11-24T13:10:00.000Z',
      };

      final event = DoorEvent.fromJson(json);

      expect(event.state, DoorState.open);
      expect(event.timestamp, DateTime.utc(2026, 11, 24, 13, 10, 0));
    });

    test('deserializes from JSON correctly with lowercase state', () {
      final json = {
        'state': 'closed',
        'timestamp': '2026-11-24T13:15:00.000Z',
      };

      final event = DoorEvent.fromJson(json);

      expect(event.state, DoorState.closed);
      expect(event.timestamp, DateTime.utc(2026, 11, 24, 13, 15, 0));
    });

    test('throws FormatException on invalid state in JSON', () {
      final json = {
        'state': 'INVALID_STATE',
        'timestamp': '2026-11-24T13:15:00.000Z',
      };

      expect(() => DoorEvent.fromJson(json), throwsFormatException);
    });

    test('implements value equality and hashCode', () {
      final t1 = DateTime.utc(2026, 11, 24, 12, 0, 0);
      final t2 = DateTime.utc(2026, 11, 24, 12, 0, 0);
      final tDiff = DateTime.utc(2026, 11, 24, 12, 1, 0);

      final event1 = DoorEvent(state: DoorState.open, timestamp: t1);
      final event2 = DoorEvent(state: DoorState.open, timestamp: t2);
      final eventDiffState = DoorEvent(state: DoorState.closed, timestamp: t1);
      final eventDiffTime = DoorEvent(state: DoorState.open, timestamp: tDiff);

      expect(event1, equals(event2));
      expect(event1.hashCode, equals(event2.hashCode));
      expect(event1, isNot(equals(eventDiffState)));
      expect(event1, isNot(equals(eventDiffTime)));
    });

    test('toString includes state and timestamp', () {
      final timestamp = DateTime.utc(2026, 11, 24, 10, 0, 0);
      final event = DoorEvent(state: DoorState.open, timestamp: timestamp);

      expect(event.toString(), contains('OPEN'));
      expect(event.toString(), contains('2026-11-24T10:00:00.000Z'));
    });
  });

  group('DoorLogRepository - State Deduplication & Edge Detection', () {
    late DoorLogRepository repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repository = DoorLogRepository();
      await repository.init();
    });

    tearDown(() {
      repository.dispose();
    });

    test('initially has empty event list', () {
      expect(repository.getEvents(), isEmpty);
    });

    test('records first transition and returns true', () async {
      final time = DateTime.utc(2026, 11, 24, 10, 0, 0);
      final recorded = await repository.recordTransition(DoorState.open, timestamp: time);

      expect(recorded, isTrue);
      expect(repository.getEvents().length, 1);
      expect(repository.getEvents().first.state, DoorState.open);
      expect(repository.getEvents().first.timestamp, time);
    });

    test('deduplicates identical consecutive states (repeated OPEN)', () async {
      final t1 = DateTime.utc(2026, 11, 24, 10, 0, 0);
      final t2 = DateTime.utc(2026, 11, 24, 10, 1, 0);

      final first = await repository.recordTransition(DoorState.open, timestamp: t1);
      expect(first, isTrue);
      expect(repository.getEvents().length, 1);

      // Snapshot sync or duplicate frame emitting identical state
      final second = await repository.recordTransition(DoorState.open, timestamp: t2);
      expect(second, isFalse);
      expect(repository.getEvents().length, 1);
      expect(repository.getEvents().first.timestamp, t1);
    });

    test('deduplicates identical consecutive states (repeated CLOSED)', () async {
      final t1 = DateTime.utc(2026, 11, 24, 10, 0, 0);
      final t2 = DateTime.utc(2026, 11, 24, 10, 1, 0);

      final first = await repository.recordTransition(DoorState.closed, timestamp: t1);
      expect(first, isTrue);

      final second = await repository.recordTransition(DoorState.closed, timestamp: t2);
      expect(second, isFalse);
      expect(repository.getEvents().length, 1);
    });

    test('records genuine alternating state transitions (CLOSED -> OPEN -> CLOSED)', () async {
      final t1 = DateTime.utc(2026, 11, 24, 10, 0, 0);
      final t2 = DateTime.utc(2026, 11, 24, 10, 1, 0);
      final t3 = DateTime.utc(2026, 11, 24, 10, 2, 0);

      final r1 = await repository.recordTransition(DoorState.closed, timestamp: t1);
      final r2 = await repository.recordTransition(DoorState.open, timestamp: t2);
      final r3 = await repository.recordTransition(DoorState.closed, timestamp: t3);

      expect(r1, isTrue);
      expect(r2, isTrue);
      expect(r3, isTrue);

      final events = repository.getEvents();
      expect(events.length, 3);
      // Newest first order
      expect(events[0].state, DoorState.closed);
      expect(events[0].timestamp, t3);
      expect(events[1].state, DoorState.open);
      expect(events[1].timestamp, t2);
      expect(events[2].state, DoorState.closed);
      expect(events[2].timestamp, t1);
    });

    test('uses DateTime.now() when timestamp is omitted', () async {
      final before = DateTime.now().subtract(const Duration(milliseconds: 10));
      await repository.recordTransition(DoorState.open);
      final after = DateTime.now().add(const Duration(milliseconds: 10));

      final event = repository.getEvents().first;
      expect(event.timestamp.isAfter(before), isTrue);
      expect(event.timestamp.isBefore(after), isTrue);
    });
  });

  group('DoorLogRepository - 20-item FIFO Retention Cap', () {
    late DoorLogRepository repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repository = DoorLogRepository();
      await repository.init();
    });

    tearDown(() {
      repository.dispose();
    });

    test('strictly caps history at 20 most recent entries when 25 transitions occur', () async {
      final baseTime = DateTime.utc(2026, 11, 24, 12, 0, 0);

      // Add 25 alternating transitions
      for (var i = 1; i <= 25; i++) {
        final state = (i % 2 == 1) ? DoorState.open : DoorState.closed;
        final timestamp = baseTime.add(Duration(minutes: i));
        final recorded = await repository.recordTransition(state, timestamp: timestamp);
        expect(recorded, isTrue);
      }

      final events = repository.getEvents();
      expect(events.length, 20);

      // Newest event should be transition 25 (i = 25 -> open, 12:25)
      expect(events.first.state, DoorState.open);
      expect(events.first.timestamp, baseTime.add(const Duration(minutes: 25)));

      // 20th event (oldest retained) should be transition 6 (i = 6 -> closed, 12:06)
      expect(events.last.state, DoorState.closed);
      expect(events.last.timestamp, baseTime.add(const Duration(minutes: 6)));

      // Transitions 1 through 5 should have been dropped
      final timestamps = events.map((e) => e.timestamp).toSet();
      for (var i = 1; i <= 5; i++) {
        expect(timestamps.contains(baseTime.add(Duration(minutes: i))), isFalse);
      }
    });
  });

  group('DoorLogRepository - Persistence with SharedPreferences', () {
    test('persists events to SharedPreferences as JSON strings and hydrates on init', () async {
      SharedPreferences.setMockInitialValues({});
      final repo1 = DoorLogRepository();
      await repo1.init();

      final t1 = DateTime.utc(2026, 11, 24, 8, 0, 0);
      final t2 = DateTime.utc(2026, 11, 24, 8, 30, 0);

      await repo1.recordTransition(DoorState.open, timestamp: t1);
      await repo1.recordTransition(DoorState.closed, timestamp: t2);
      repo1.dispose();

      // Verify raw storage in SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final storedList = prefs.getStringList(DoorLogRepository.storageKey);
      expect(storedList, isNotNull);
      expect(storedList!.length, 2);

      final firstJson = jsonDecode(storedList[0]) as Map<String, dynamic>;
      expect(firstJson['state'], 'CLOSED');
      expect(firstJson['timestamp'], '2026-11-24T08:30:00.000Z');

      // Hydrate into a fresh repository instance
      final repo2 = DoorLogRepository(preferences: prefs);
      await repo2.init();

      final events = repo2.getEvents();
      expect(events.length, 2);
      expect(events[0].state, DoorState.closed);
      expect(events[0].timestamp, t2);
      expect(events[1].state, DoorState.open);
      expect(events[1].timestamp, t1);

      repo2.dispose();
    });

    test('hydrates existing SharedPreferences entries on init capped at 20 newest', () async {
      // Simulate existing SharedPreferences containing 25 items
      final baseTime = DateTime.utc(2026, 11, 24, 6, 0, 0);
      final initialRawList = <String>[];
      for (var i = 1; i <= 25; i++) {
        final state = (i % 2 == 1) ? 'OPEN' : 'CLOSED';
        final timestamp = baseTime.add(Duration(minutes: i)).toIso8601String();
        initialRawList.add(jsonEncode({'state': state, 'timestamp': timestamp}));
      }

      SharedPreferences.setMockInitialValues({
        DoorLogRepository.storageKey: initialRawList,
      });

      final repo = DoorLogRepository();
      await repo.init();

      final events = repo.getEvents();
      expect(events.length, 20);
      expect(events.first.timestamp, baseTime.add(const Duration(minutes: 25)));
      expect(events.last.timestamp, baseTime.add(const Duration(minutes: 6)));

      repo.dispose();
    });

    test('safely ignores corrupted JSON entries during init', () async {
      SharedPreferences.setMockInitialValues({
        DoorLogRepository.storageKey: [
          '{"state": "OPEN", "timestamp": "2026-11-24T10:00:00.000Z"}',
          'corrupted-non-json-string',
          '{"state": "INVALID", "timestamp": "2026-11-24T10:05:00.000Z"}',
          '{"state": "CLOSED", "timestamp": "2026-11-24T10:10:00.000Z"}',
        ],
      });

      final repo = DoorLogRepository();
      await repo.init();

      final events = repo.getEvents();
      expect(events.length, 2);
      expect(events[0].state, DoorState.closed);
      expect(events[1].state, DoorState.open);

      repo.dispose();
    });
  });

  group('DoorLogRepository - Clear History', () {
    late DoorLogRepository repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repository = DoorLogRepository();
      await repository.init();
    });

    tearDown(() {
      repository.dispose();
    });

    test('clearHistory wipes memory list and persisted SharedPreferences records', () async {
      await repository.recordTransition(DoorState.open);
      await repository.recordTransition(DoorState.closed);
      expect(repository.getEvents().length, 2);

      await repository.clearHistory();

      expect(repository.getEvents(), isEmpty);

      // Verify SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final storedList = prefs.getStringList(DoorLogRepository.storageKey);
      expect(storedList, isNull);
    });

    test('allows recording new transitions cleanly after clearHistory', () async {
      await repository.recordTransition(DoorState.open);
      await repository.clearHistory();
      expect(repository.getEvents(), isEmpty);

      // After clearing, open transition can be recorded again
      final recorded = await repository.recordTransition(DoorState.open);
      expect(recorded, isTrue);
      expect(repository.getEvents().length, 1);
      expect(repository.getEvents().first.state, DoorState.open);
    });
  });

  group('DoorLogRepository - Stream Updates', () {
    late DoorLogRepository repository;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repository = DoorLogRepository();
      await repository.init();
    });

    tearDown(() {
      repository.dispose();
    });

    test('eventsStream emits updated list on new transitions', () async {
      final emissions = <List<DoorEvent>>[];
      final sub = repository.eventsStream.listen(emissions.add);

      await repository.recordTransition(DoorState.open);
      await repository.recordTransition(DoorState.closed);

      await Future<void>.delayed(Duration.zero);

      expect(emissions.length, 2);
      expect(emissions[0].length, 1);
      expect(emissions[0].first.state, DoorState.open);
      expect(emissions[1].length, 2);
      expect(emissions[1].first.state, DoorState.closed);

      await sub.cancel();
    });

    test('eventsStream does NOT emit when transition is deduplicated', () async {
      final emissions = <List<DoorEvent>>[];
      final sub = repository.eventsStream.listen(emissions.add);

      await repository.recordTransition(DoorState.open);
      // Duplicate call
      await repository.recordTransition(DoorState.open);

      await Future<void>.delayed(Duration.zero);

      expect(emissions.length, 1);

      await sub.cancel();
    });

    test('eventsStream emits empty list on clearHistory', () async {
      final emissions = <List<DoorEvent>>[];
      final sub = repository.eventsStream.listen(emissions.add);

      await repository.recordTransition(DoorState.open);
      await repository.clearHistory();

      await Future<void>.delayed(Duration.zero);

      expect(emissions.length, 2);
      expect(emissions[0].length, 1);
      expect(emissions[1], isEmpty);

      await sub.cancel();
    });
  });
}
