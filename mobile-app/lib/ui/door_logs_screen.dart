import 'package:material_ui/material_ui.dart';

import '../protocol/events.dart';
import '../storage/door_event.dart';
import '../storage/door_log_repository.dart';
import 'app_scope.dart';

/// Tab 2: Historical event log of magnetic reed switch door transitions.
///
/// Displays up to 20 recorded door events in chronological order (newest first)
/// with visual status badges, sequence numbering, and formatted device timestamps.
class DoorLogsScreen extends StatefulWidget {
  final DoorLogRepository? repository;
  final bool showAppBar;

  const DoorLogsScreen({
    super.key,
    this.repository,
    this.showAppBar = true,
  });

  @override
  State<DoorLogsScreen> createState() => _DoorLogsScreenState();

  /// Formats a [DateTime] to `hh:mm:ss a, dd MMM yyyy` (e.g., `02:30:00 PM, 24 Nov 2026`).
  static String formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final hour24 = local.hour;
    final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    final hourStr = hour12.toString().padLeft(2, '0');
    final minuteStr = local.minute.toString().padLeft(2, '0');
    final secondStr = local.second.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final monthStr = months[local.month - 1];
    final dayStr = local.day.toString().padLeft(2, '0');
    final yearStr = local.year.toString();

    return '$hourStr:$minuteStr:$secondStr $period, $dayStr $monthStr $yearStr';
  }

  /// Displays the confirmation dialog and clears history if confirmed.
  static Future<void> showClearConfirmationDialog(
    BuildContext context,
    DoorLogRepository repo,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Clear Door History?'),
          content: const Text(
            'This will remove all 20 recent records.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_clear_button'),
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
      await repo.clearHistory();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Door history cleared'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }
}

class _DoorLogsScreenState extends State<DoorLogsScreen> {
  DoorLogRepository? _fallbackRepository;

  @override
  void dispose() {
    _fallbackRepository?.dispose();
    super.dispose();
  }

  DoorLogRepository _resolveRepository(BuildContext context) {
    if (widget.repository != null) return widget.repository!;
    final appScope = AppScope.maybeOf(context);
    final repo = appScope?.doorLogRepository;
    if (repo != null) return repo;
    _fallbackRepository ??= DoorLogRepository();
    return _fallbackRepository!;
  }

  @override
  Widget build(BuildContext context) {
    final repo = _resolveRepository(context);

    return StreamBuilder<List<DoorEvent>>(
      stream: repo.eventsStream,
      initialData: repo.getEvents(),
      builder: (context, snapshot) {
        final events = snapshot.data ?? repo.getEvents();
        final body = events.isEmpty
            ? _buildEmptyState(context)
            : _buildEventsList(context, events);

        return Scaffold(
          key: const Key('door_logs_screen'),
          appBar: widget.showAppBar
              ? AppBar(
                  title: const Text('Door Event Logs'),
                  actions: [
                    IconButton(
                      key: const Key('clear_history_button'),
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Clear History',
                      onPressed: () =>
                          DoorLogsScreen.showClearConfirmationDialog(context, repo),
                    ),
                  ],
                )
              : null,
          body: body,
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      key: const Key('door_logs_empty_state'),
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withAlpha((0.4 * 255).round()),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.door_front_door_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.outline,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No door activity recorded yet',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Magnetic reed switch state transitions (OPEN and CLOSED) will appear here automatically.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventsList(BuildContext context, List<DoorEvent> events) {
    return ListView.builder(
      key: const Key('door_logs_list_view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: events.length,
      itemBuilder: (context, index) {
        final event = events[index];
        final isNewest = index == 0;
        final isOpen = event.state == DoorState.open;

        final isDark = Theme.of(context).brightness == Brightness.dark;
        final badgeColor = isOpen
            ? (isDark ? const Color(0xFFFF7043) : const Color(0xFFE65100))
            : (isDark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32));
        final badgeBg = isDark
            ? badgeColor.withValues(alpha: 0.18)
            : (isOpen
                ? const Color(0xFFFFE0B2).withAlpha((0.4 * 255).round())
                : const Color(0xFFC8E6C9).withAlpha((0.4 * 255).round()));
        final badgeIcon = isOpen
            ? Icons.meeting_room_outlined
            : Icons.no_meeting_room_outlined;

        final sequenceNumber = '#${index + 1}${isNewest ? ' (Newest)' : ''}';
        final formattedTime = DoorLogsScreen.formatTimestamp(event.timestamp);

        return Card(
          key: Key('door_log_item_$index'),
          elevation: 1,
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // Badge Icon
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(badgeIcon, color: badgeColor, size: 26),
                ),
                const SizedBox(width: 14),
                // Event Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                              color: badgeColor.withAlpha((0.5 * 255).round()),
                            ),
                            ),
                            child: Text(
                              isOpen ? 'DOOR:OPEN' : 'DOOR:CLOSED',
                              style: TextStyle(
                                color: badgeColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                          Text(
                            sequenceNumber,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  isNewest ? FontWeight.bold : FontWeight.normal,
                              color: isNewest
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.access_time,
                            size: 14,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            formattedTime,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
