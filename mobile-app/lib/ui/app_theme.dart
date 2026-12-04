import 'package:material_ui/material_ui.dart';
import '../state/connection_state.dart';

/// Central theme definitions and domain-specific color palettes
/// for the Home Appliances Control application.
class AppTheme {
  AppTheme._();

  // Domain state colors
  static const Color connectedColor = Color(0xFF2E7D32); // Green 800
  static const Color connectingColor = Color(0xFFE65100); // Orange 900
  static const Color syncingColor = Color(0xFF0288D1); // Light Blue 700
  static const Color disconnectedColor = Color(0xFF757575); // Grey 600
  static const Color alarmActiveColor = Color(0xFFD32F2F); // Red 700
  static const Color doorOpenColor = Color(0xFFE65100); // Orange 900
  static const Color doorClosedColor = Color(0xFF2E7D32); // Green 800

  // Brand primary palette
  static const Color primarySeed = Color(0xFF1A73E8); // Vibrant Blue
  static const Color secondarySeed = Color(0xFF4285F4);

  // Light theme surface & ink tokens (scoped to Brightness.light)
  static const Color lightScaffoldBackground = Color(0xFFF7F8FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightPrimaryInk = Color(0xFF1A1D1F);
  static const Color lightSecondaryInk = Color(0xFF8E929B);

  static const Color darkScaffoldBackground = Color(0xFF0E1116);
  static const Color darkSurface = Color(0xFF1C2128);

  /// Soft diffused shadow for light-mode elevated cards.
  static List<BoxShadow> get softCardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];

  /// Subtle elevation shadow for dark-mode cards.
  static List<BoxShadow> get darkCardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.35),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];

  /// Reusable soft-shadowed white card decoration for light-mode surfaces,
  /// and elevated dark surface with a subtle border in dark mode.
  static BoxDecoration cardDecoration(
    BuildContext context, {
    Border? border,
    double borderRadius = 16,
  }) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    return BoxDecoration(
      color: isLight ? lightSurface : darkSurface,
      borderRadius: BorderRadius.circular(borderRadius),
      border:
          border ??
          (isLight
              ? null
              : Border.all(color: Colors.white.withValues(alpha: 0.10))),
      boxShadow: isLight ? softCardShadow : darkCardShadow,
    );
  }

  /// Resolves the theme color corresponding to a [ConnectionStatus].
  static Color connectionStatusColor(ConnectionStatus status) {
    switch (status) {
      case ConnectionStatus.connected:
        return connectedColor;
      case ConnectionStatus.syncing:
        return syncingColor;
      case ConnectionStatus.connecting:
        return connectingColor;
      case ConnectionStatus.disconnected:
        return disconnectedColor;
    }
  }

  /// Resolves a user-friendly display label for a [ConnectionStatus].
  static String connectionStatusLabel(ConnectionStatus status) {
    switch (status) {
      case ConnectionStatus.connected:
        return 'Connected';
      case ConnectionStatus.syncing:
        return 'Syncing Snapshot...';
      case ConnectionStatus.connecting:
        return 'Connecting...';
      case ConnectionStatus.disconnected:
        return 'Disconnected';
    }
  }

  /// Resolves an appropriate status icon for a [ConnectionStatus].
  static IconData connectionStatusIcon(ConnectionStatus status) {
    switch (status) {
      case ConnectionStatus.connected:
        return Icons.bluetooth_connected;
      case ConnectionStatus.syncing:
        return Icons.sync;
      case ConnectionStatus.connecting:
        return Icons.bluetooth_searching;
      case ConnectionStatus.disconnected:
        return Icons.bluetooth_disabled;
    }
  }

  /// Light theme definition.
  static ThemeData get lightTheme {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: primarySeed,
      brightness: Brightness.light,
    );
    final colorScheme = baseScheme.copyWith(
      primary: primarySeed,
      surface: lightSurface,
      onSurface: lightPrimaryInk,
      onSurfaceVariant: lightSecondaryInk,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: lightScaffoldBackground,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: lightScaffoldBackground,
        foregroundColor: lightPrimaryInk,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          color: lightPrimaryInk,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: lightSurface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.black.withValues(alpha: 0.05),
        elevation: 3,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: lightSurface,
        selectedItemColor: primarySeed,
        unselectedItemColor: lightSecondaryInk,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
    );
  }

  /// Dark theme definition.
  static ThemeData get darkTheme {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: primarySeed,
      brightness: Brightness.dark,
    );
    final colorScheme = baseScheme.copyWith(
      surface: darkSurface,
      surfaceContainerHighest: const Color(0xFF262C36),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: darkScaffoldBackground,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: darkScaffoldBackground,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: colorScheme.surface,
        selectedItemColor: colorScheme.primary,
        unselectedItemColor: Colors.grey[400],
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        ),
      ),
    );
  }
}
