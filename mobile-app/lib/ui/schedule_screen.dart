import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/schedule_repository.dart';
import '../storage/scheduled_task.dart';
import 'app_scope.dart';
import 'app_theme.dart';
import 'door_logs_screen.dart';

/// Dedicated screen for creating one-shot countdown schedules and reviewing or
/// removing active and historical scheduled tasks.
class ScheduleScreen extends StatefulWidget {
  final ScheduleRepository? repository;

  const ScheduleScreen({super.key, this.repository});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  ScheduleRepository? _fallbackRepository;

  ScheduleAction _selectedAction = ScheduleAction.lampOn;
  final TextEditingController _hoursController = TextEditingController(text: '0');
  final TextEditingController _minutesController = TextEditingController(text: '0');
  final TextEditingController _secondsController = TextEditingController(text: '0');
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _hoursController.addListener(_onFormChanged);
    _minutesController.addListener(_onFormChanged);
    _secondsController.addListener(_onFormChanged);
  }

  void _onFormChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    _secondsController.dispose();
    _fallbackRepository?.dispose();
    super.dispose();
  }

  ScheduleRepository _resolveRepository(BuildContext context) {
    if (widget.repository != null) return widget.repository!;
    final repo = AppScope.maybeOf(context)?.scheduleRepository;
    if (repo != null) return repo;
    if (_fallbackRepository == null) {
      _fallbackRepository = ScheduleRepository();
      _fallbackRepository!.init().catchError((_) {});
    }
    return _fallbackRepository!;
  }

  int? _parseBounded(String raw, int max) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 0;
    final value = int.tryParse(trimmed);
    if (value == null || value < 0 || value > max) return null;
    return value;
  }

  int? get _validatedTotalSeconds {
    final hours = _parseBounded(_hoursController.text, 23);
    final minutes = _parseBounded(_minutesController.text, 59);
    final seconds = _parseBounded(_secondsController.text, 59);
    if (hours == null || minutes == null || seconds == null) return null;
    final total = hours * 3600 + minutes * 60 + seconds;
    return total > 0 ? total : null;
  }

  String? _fieldError(String raw, int max) {
    final parsed = _parseBounded(raw, max);
    if (parsed == null) return '0–$max';
    return null;
  }

  Future<void> _handleCreate(ScheduleRepository repo) async {
    final totalSeconds = _validatedTotalSeconds;
    if (totalSeconds == null || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      await repo.createSchedule(
        action: _selectedAction,
        durationSeconds: totalSeconds,
      );
      if (mounted) {
        _hoursController.text = '0';
        _minutesController.text = '0';
        _secondsController.text = '0';
        FocusScope.of(context).unfocus();
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = _resolveRepository(context);
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final tasks = repo.getTasks();
        final hasFinished = repo.hasFinishedTasks;

        return Scaffold(
          key: const Key('schedule_screen'),
          appBar: AppBar(
            title: const Text('Schedules'),
            actions: [
              IconButton(
                key: const Key('clear_schedule_history_button'),
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Clear History',
                onPressed: hasFinished
                    ? () => _showClearHistoryDialog(context, repo)
                    : null,
              ),
            ],
          ),
          body: ListView(
            key: const Key('schedules_list_view'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _buildCreateFormCard(context, repo),
              const SizedBox(height: 16),
              if (tasks.isEmpty)
                _buildEmptyState(context)
              else
                for (var i = 0; i < tasks.length; i++)
                  _buildTaskCard(context, repo, tasks[i], i),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showClearHistoryDialog(
    BuildContext context,
    ScheduleRepository repo,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Clear Schedule History?'),
          content: const Text(
            'This will remove all completed and failed schedules. Pending schedules will remain.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_clear_schedule_history_button'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await repo.clearFinishedHistory();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Schedule history cleared'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('schedules_empty_state'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.4),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.schedule_outlined,
              size: 44,
              color: theme.colorScheme.outline,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No schedules yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Create a countdown above to automate a device action.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildTaskCard(
    BuildContext context,
    ScheduleRepository repo,
    ScheduledTask task,
    int index,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final Color statusColor;
    final IconData statusIcon;
    switch (task.status) {
      case ScheduleStatus.pending:
        statusColor = isDark ? const Color(0xFF64B5F6) : AppTheme.primarySeed;
        statusIcon = Icons.hourglass_bottom;
      case ScheduleStatus.completed:
        statusColor = isDark ? const Color(0xFF66BB6A) : AppTheme.connectedColor;
        statusIcon = Icons.check_circle_outline;
      case ScheduleStatus.failed:
        statusColor = isDark ? const Color(0xFFEF5350) : AppTheme.alarmActiveColor;
        statusIcon = Icons.error_outline;
    }

    final statusBg = statusColor.withValues(alpha: isDark ? 0.18 : 0.12);
    final formattedTime = DoorLogsScreen.formatTimestamp(task.createdAt);
    final remaining = task.status == ScheduleStatus.pending
        ? ScheduleRepository.formatDuration(repo.remainingDuration(task))
        : null;

    return Card(
      key: Key('schedule_item_$index'),
      elevation: 1,
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(statusIcon, color: statusColor, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          task.status.badgeLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 11.5,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      Text(
                        task.action.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (remaining != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      remaining,
                      key: Key('schedule_countdown_${task.id}'),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  if (task.status == ScheduleStatus.failed &&
                      task.failureReason != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      task.failureReason!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: statusColor,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.access_time,
                        size: 13,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          formattedTime,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              key: Key('delete_schedule_${task.id}'),
              icon: Icon(
                Icons.close,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              tooltip: 'Delete Schedule',
              onPressed: () => repo.deleteSchedule(task.id),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateFormCard(BuildContext context, ScheduleRepository repo) {
    final theme = Theme.of(context);
    final totalSeconds = _validatedTotalSeconds;
    final canSubmit = totalSeconds != null && !_isSubmitting;

    return Container(
      key: const Key('create_schedule_form'),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Make a New Schedule',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            key: const Key('schedule_action_selector'),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final action in ScheduleAction.values)
                ChoiceChip(
                  key: Key('action_chip_${action.name}'),
                  label: Text(action.label),
                  selected: _selectedAction == action,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() => _selectedAction = action);
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildNumberField(
                  fieldKey: const Key('schedule_hours_input'),
                  controller: _hoursController,
                  label: 'Hours',
                  errorText: _fieldError(_hoursController.text, 23),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildNumberField(
                  fieldKey: const Key('schedule_minutes_input'),
                  controller: _minutesController,
                  label: 'Minutes',
                  errorText: _fieldError(_minutesController.text, 59),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildNumberField(
                  fieldKey: const Key('schedule_seconds_input'),
                  controller: _secondsController,
                  label: 'Seconds',
                  errorText: _fieldError(_secondsController.text, 59),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              key: const Key('create_schedule_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                disabledBackgroundColor:
                    theme.colorScheme.onSurface.withValues(alpha: 0.12),
              ),
              onPressed: canSubmit ? () => _handleCreate(repo) : null,
              child: const Text(
                'Create Schedule',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNumberField({
    required Key fieldKey,
    required TextEditingController controller,
    required String label,
    required String? errorText,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textAlign: TextAlign.center,
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 12,
        ),
      ),
    );
  }
}
