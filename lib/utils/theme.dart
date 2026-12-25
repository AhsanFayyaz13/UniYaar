// Material 3 theme for the whole app (SPEC §11): indigo seed, status colours,
// light background and 12 px rounded corners. Also a matching dark theme that
// follows the phone's dark mode setting.

import 'package:material_ui/material_ui.dart';

class AppColors {
  static const Color seed = Color(0xFF4F46E5); // indigo
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
  static const Color background = Color(0xFFF8FAFC);

  // Lighter versions of the status colours, so they keep at least 4.5:1
  // contrast on the dark background (SPEC §11 accessibility).
  static const Color successDark = Color(0xFF4ADE80);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color dangerDark = Color(0xFFF87171);
  static const Color backgroundDark = Color(0xFF0F1117);
}

/// The status colours to use on the current screen. In dark mode it returns
/// the lighter versions, so green, amber and red stay easy to read.
class StatusColors {
  final Color success;
  final Color warning;
  final Color danger;

  const StatusColors({
    required this.success,
    required this.warning,
    required this.danger,
  });

  static StatusColors of(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const StatusColors(
        success: AppColors.successDark,
        warning: AppColors.warningDark,
        danger: AppColors.dangerDark,
      );
    }
    // Shade the palette for text against white and pale surfaces.
    const shade = Color(0x40000000);
    return StatusColors(
      success: Color.alphaBlend(shade, AppColors.success),
      warning: Color.alphaBlend(shade, AppColors.warning),
      danger: Color.alphaBlend(shade, AppColors.danger),
    );
  }
}

const double appCornerRadius = 12;

/// The light theme (the default in SPEC §11).
ThemeData buildAppTheme() {
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: AppColors.seed,
    primary: AppColors.seed,
    surface: Colors.white,
  );
  return _buildTheme(
    scheme: scheme,
    background: AppColors.background,
    cardColor: Colors.white,
  );
}

/// The dark theme, used when the phone is in dark mode.
ThemeData buildDarkAppTheme() {
  final ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: AppColors.seed,
    brightness: Brightness.dark,
    primary: const Color(0xFFBDBAFF),
    surface: const Color(0xFF181B27),
  );
  return _buildTheme(
    scheme: scheme,
    background: AppColors.backgroundDark,
    cardColor: scheme.surface,
  );
}

/// Shared settings for both themes, so light and dark look the same apart
/// from their colours.
ThemeData _buildTheme({
  required ColorScheme scheme,
  required Color background,
  required Color cardColor,
}) {
  final RoundedRectangleBorder rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(appCornerRadius),
  );
  // Cards are flat with a thin outline instead of a shadow.
  final RoundedRectangleBorder outlined = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(appCornerRadius),
    side: BorderSide(
      color: Color.alphaBlend(
        scheme.outlineVariant.withValues(alpha: 0.55),
        cardColor,
      ),
    ),
  );
  // ThemeData's own text theme only has colours; Flutter adds the font sizes
  // later. The app bar and list styles below are built from it, so merge
  // the Material 3 sizes in first (otherwise every app bar title is 14 px).
  final TextTheme baseText = Typography.englishLike2021.merge(
    ThemeData(useMaterial3: true, colorScheme: scheme).textTheme,
  );
  // Slightly bolder headings so each screen is easier to scan.
  final TextTheme textTheme = baseText.copyWith(
    headlineSmall: baseText.headlineSmall?.copyWith(
      fontWeight: FontWeight.w700,
    ),
    titleLarge: baseText.titleLarge?.copyWith(fontWeight: FontWeight.w600),
    titleMedium: baseText.titleMedium?.copyWith(fontWeight: FontWeight.w600),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      scrolledUnderElevation: 1,
      shadowColor: scheme.shadow.withValues(alpha: 0.12),
      titleTextStyle: textTheme.titleLarge?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: cardColor,
      elevation: 0,
      shape: outlined,
      margin: const EdgeInsets.symmetric(vertical: 4),
    ),
    // Every list row uses the same title and subtitle style as the cards on
    // Today, so all screens look alike.
    listTileTheme: ListTileThemeData(
      shape: rounded,
      iconColor: scheme.primary,
      titleTextStyle: textTheme.titleMedium?.copyWith(color: scheme.onSurface),
      subtitleTextStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cardColor,
      indicatorColor: scheme.primaryContainer,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll<TextStyle?>(
        textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(shape: rounded),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48), // touch target at least 48 dp
        shape: rounded,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: rounded,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      errorMaxLines: 4,
      filled: true,
      fillColor: Color.alphaBlend(
        scheme.primary.withValues(alpha: 0.035),
        cardColor,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(appCornerRadius),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(appCornerRadius),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      linearTrackColor: scheme.surfaceContainerHighest,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(backgroundColor: cardColor, shape: rounded),
    snackBarTheme: SnackBarThemeData(
      shape: rounded,
      behavior: SnackBarBehavior.floating,
    ),
  );
}
