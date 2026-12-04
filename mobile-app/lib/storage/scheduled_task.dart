/// Supported target actions for a one-shot countdown [ScheduledTask].
enum ScheduleAction {
  lampOn,
  lampOff,
  plugOn,
  plugOff,
  closeAll;

  /// Human-readable label shown in forms and task cards.
  String get label {
    switch (this) {
      case ScheduleAction.lampOn:
        return 'Lamp ON';
      case ScheduleAction.lampOff:
        return 'Lamp OFF';
      case ScheduleAction.plugOn:
        return 'Plug ON';
      case ScheduleAction.plugOff:
        return 'Plug OFF';
      case ScheduleAction.closeAll:
        return 'Close All';
    }
  }
}

/// Lifecycle status of a [ScheduledTask].
enum ScheduleStatus {
  pending,
  completed,
  failed;

  /// Uppercase status badge label.
  String get badgeLabel {
    switch (this) {
      case ScheduleStatus.pending:
        return 'PENDING';
      case ScheduleStatus.completed:
        return 'COMPLETED';
      case ScheduleStatus.failed:
        return 'FAILED';
    }
  }
}

/// Immutable domain model representing a persisted one-shot countdown schedule.
class ScheduledTask {
  final String id;
  final ScheduleAction action;
  final int durationSeconds;
  final DateTime createdAt;
  final DateTime executeAt;
  final ScheduleStatus status;
  final String? failureReason;

  const ScheduledTask({
    required this.id,
    required this.action,
    required this.durationSeconds,
    required this.createdAt,
    required this.executeAt,
    required this.status,
    this.failureReason,
  });

  /// Returns a copy of this task with updated fields.
  ScheduledTask copyWith({
    String? id,
    ScheduleAction? action,
    int? durationSeconds,
    DateTime? createdAt,
    DateTime? executeAt,
    ScheduleStatus? status,
    String? failureReason,
    bool clearFailureReason = false,
  }) {
    return ScheduledTask(
      id: id ?? this.id,
      action: action ?? this.action,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      createdAt: createdAt ?? this.createdAt,
      executeAt: executeAt ?? this.executeAt,
      status: status ?? this.status,
      failureReason:
          clearFailureReason ? null : (failureReason ?? this.failureReason),
    );
  }

  /// Deserializes a [ScheduledTask] from a JSON-compatible map.
  factory ScheduledTask.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    if (rawId is! String || rawId.isEmpty) {
      throw FormatException('Expected non-empty String for id, got: $rawId');
    }

    final rawAction = json['action'];
    final ScheduleAction parsedAction;
    if (rawAction is String) {
      parsedAction = ScheduleAction.values.firstWhere(
        (a) => a.name == rawAction,
        orElse: () =>
            throw FormatException('Invalid ScheduleAction in JSON: $rawAction'),
      );
    } else {
      throw FormatException(
          'Expected String for action in JSON, got: $rawAction');
    }

    final rawDuration = json['durationSeconds'];
    if (rawDuration is! int || rawDuration <= 0) {
      throw FormatException(
          'Expected positive int for durationSeconds, got: $rawDuration');
    }

    final rawCreatedAt = json['createdAt'];
    if (rawCreatedAt is! String) {
      throw FormatException(
          'Expected String for createdAt in JSON, got: $rawCreatedAt');
    }

    final rawExecuteAt = json['executeAt'];
    if (rawExecuteAt is! String) {
      throw FormatException(
          'Expected String for executeAt in JSON, got: $rawExecuteAt');
    }

    final rawStatus = json['status'];
    final ScheduleStatus parsedStatus;
    if (rawStatus is String) {
      parsedStatus = ScheduleStatus.values.firstWhere(
        (s) => s.name == rawStatus,
        orElse: () =>
            throw FormatException('Invalid ScheduleStatus in JSON: $rawStatus'),
      );
    } else {
      throw FormatException(
          'Expected String for status in JSON, got: $rawStatus');
    }

    final rawFailureReason = json['failureReason'];
    if (rawFailureReason != null && rawFailureReason is! String) {
      throw FormatException(
          'Expected String or null for failureReason, got: $rawFailureReason');
    }

    return ScheduledTask(
      id: rawId,
      action: parsedAction,
      durationSeconds: rawDuration,
      createdAt: DateTime.parse(rawCreatedAt),
      executeAt: DateTime.parse(rawExecuteAt),
      status: parsedStatus,
      failureReason: rawFailureReason as String?,
    );
  }

  /// Serializes this [ScheduledTask] to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
        'id': id,
        'action': action.name,
        'durationSeconds': durationSeconds,
        'createdAt': createdAt.toIso8601String(),
        'executeAt': executeAt.toIso8601String(),
        'status': status.name,
        if (failureReason != null) 'failureReason': failureReason,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledTask &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          action == other.action &&
          durationSeconds == other.durationSeconds &&
          (createdAt == other.createdAt ||
              createdAt.isAtSameMomentAs(other.createdAt)) &&
          (executeAt == other.executeAt ||
              executeAt.isAtSameMomentAs(other.executeAt)) &&
          status == other.status &&
          failureReason == other.failureReason;

  @override
  int get hashCode => Object.hash(
        id,
        action,
        durationSeconds,
        createdAt.millisecondsSinceEpoch,
        executeAt.millisecondsSinceEpoch,
        status,
        failureReason,
      );

  @override
  String toString() =>
      'ScheduledTask(id: $id, action: ${action.name}, status: ${status.name}, durationSeconds: $durationSeconds)';
}
