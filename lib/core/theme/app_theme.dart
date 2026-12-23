import 'package:material_ui/material_ui.dart';

/// Colours borrowed from competition weight plates, where each one means
/// something at a glance across a room. Here they mean workout phases.
abstract final class Plate {
  static const ink = Color(0xFF14181F);
  static const chalk = Color(0xFFF2F4F7);

  /// Work.
  static const yellow = Color(0xFFFFC629);
  static const yellowSpent = Color(0xFFE3A600);

  /// Rest.
  static const blue = Color(0xFF1F56D8);
  static const blueSpent = Color(0xFF153C9C);

  /// Finished.
  static const green = Color(0xFF17784A);

  /// Stop and delete, nothing else.
  static const red = Color(0xFFC4283A);
}

abstract final class AppTheme {
  static const _body = 'Barlow';
  static const _display = 'BarlowCondensed';

  static ThemeData get light => _build(
        ColorScheme.fromSeed(seedColor: Plate.blue).copyWith(
          primary: Plate.ink,
          onPrimary: Plate.yellow,
          primaryContainer: Plate.yellow,
          onPrimaryContainer: Plate.ink,
          secondaryContainer: const Color(0xFFE1E6ED),
          onSecondaryContainer: Plate.ink,
          error: Plate.red,
          surface: Plate.chalk,
          onSurface: Plate.ink,
          onSurfaceVariant: const Color(0xFF515B6B),
          surfaceContainerLow: Colors.white,
          surfaceContainerHighest: const Color(0xFFE1E6ED),
          outlineVariant: const Color(0xFFCBD2DC),
        ),
      );

  static ThemeData get dark => _build(
        ColorScheme.fromSeed(
          seedColor: Plate.blue,
          brightness: Brightness.dark,
        ).copyWith(
          primary: Plate.yellow,
          onPrimary: Plate.ink,
          primaryContainer: Plate.yellow,
          onPrimaryContainer: Plate.ink,
          secondaryContainer: const Color(0xFF2B3442),
          onSecondaryContainer: Plate.chalk,
          surface: Plate.ink,
          onSurface: Plate.chalk,
          onSurfaceVariant: const Color(0xFFA9B4C4),
          surfaceContainerLow: const Color(0xFF1E252F),
          surfaceContainerHighest: const Color(0xFF2B3442),
          outlineVariant: const Color(0xFF3B4657),
        ),
      );

  static ThemeData _build(ColorScheme scheme) {
    final base = ThemeData(colorScheme: scheme, fontFamily: _body);
    final text = _text(base.textTheme);
    final button = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return base.copyWith(
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall?.copyWith(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          shape: button,
          textStyle: text.titleMedium,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: button,
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outlineVariant, width: 1.5),
          textStyle: text.titleMedium,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: scheme.onSurface,
          textStyle: text.titleMedium,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: scheme.onSurfaceVariant),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          shape: button,
          selectedBackgroundColor: Plate.yellow,
          selectedForegroundColor: Plate.ink,
          side: BorderSide(color: scheme.outlineVariant, width: 1.5),
          textStyle: text.titleSmall,
        ),
      ),
      chipTheme: ChipThemeData(
        selectedColor: Plate.yellow,
        checkmarkColor: Plate.ink,
        labelStyle: text.titleSmall?.copyWith(color: scheme.onSurface),
        secondaryLabelStyle: text.titleSmall?.copyWith(color: Plate.ink),
        shape: button,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: Plate.yellow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? Plate.ink
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      snackBarTheme:
          const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }

  static TextTheme _text(TextTheme base) {
    TextStyle? display(TextStyle? style, double size) => style?.copyWith(
          fontFamily: _display,
          fontWeight: FontWeight.w700,
          fontSize: size,
          height: 1,
          letterSpacing: 0,
        );
    TextStyle? strong(TextStyle? style, double size) =>
        style?.copyWith(fontWeight: FontWeight.w600, fontSize: size);

    return base.copyWith(
      displayLarge: display(base.displayLarge, 96),
      displayMedium: display(base.displayMedium, 64),
      displaySmall: display(base.displaySmall, 48),
      headlineLarge: display(base.headlineLarge, 40),
      headlineMedium: display(base.headlineMedium, 34),
      headlineSmall: display(base.headlineSmall, 28),
      titleLarge: strong(base.titleLarge, 22),
      titleMedium: strong(base.titleMedium, 17),
      titleSmall: strong(base.titleSmall, 16)?.copyWith(letterSpacing: 0),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: 17, letterSpacing: 0),
      bodyMedium: base.bodyMedium?.copyWith(fontSize: 16, letterSpacing: 0),
    );
  }

  /// Digits that all take the same width, so a running clock doesn't jitter.
  static const clock = [FontFeature.tabularFigures()];
}
