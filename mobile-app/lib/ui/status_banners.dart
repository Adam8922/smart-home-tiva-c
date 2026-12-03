import 'package:material_ui/material_ui.dart';
import 'app_theme.dart';

/// High-visibility banner displayed when the safety temperature alarm is active.
class AlarmAlertBanner extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final double iconSize;
  final double titleFontSize;
  final double subtitleFontSize;
  final double iconSpacing;

  const AlarmAlertBanner({
    super.key,
    this.margin = const EdgeInsets.only(bottom: 12),
    this.padding = const EdgeInsets.all(14),
    this.iconSize = 24,
    this.titleFontSize = 13,
    this.subtitleFontSize = 12.5,
    this.iconSpacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('alarm_alert_banner'),
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.alarmActiveColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: AppTheme.alarmActiveColor.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.warning_amber_rounded,
              color: Colors.white,
              size: iconSize,
            ),
          ),
          SizedBox(width: iconSpacing),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SAFETY ALARM ACTIVE',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: titleFontSize,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'WARNING: Temperature exceeded safety limit!',
                  key: const Key('alarm_alert_text'),
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: subtitleFontSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dismissible error banner styled with the active theme's error container palette.
class AppErrorBanner extends StatelessWidget {
  final Key bannerKey;
  final String message;
  final VoidCallback onDismiss;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;

  const AppErrorBanner({
    super.key,
    required this.bannerKey,
    required this.message,
    required this.onDismiss,
    this.margin = const EdgeInsets.only(bottom: 12),
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      key: bannerKey,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colorScheme.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                color: colorScheme.onErrorContainer,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
