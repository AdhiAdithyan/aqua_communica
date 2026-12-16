import 'package:material_ui/material_ui.dart';

/// AQUA design system (Stitch "mobile app UI design" export).
/// Fonts: Saira for headlines, Be Vietnam Pro for text, Fragment Mono for
/// codes, serials and readings. All bundled in assets/fonts.
abstract final class Aqua {
  // Light palette.
  static const primary = Color(0xFF006673);
  static const primaryContainer = Color(0xFF008090);
  static const secondary = Color(0xFF1B4965);
  static const secondaryContainer = Color(0xFFD3E7F3);
  static const onSecondaryContainer = Color(0xFF12354A);
  static const tertiary = Color(0xFF8D4B0C);
  static const error = Color(0xFFBA1A1A);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);
  static const background = Color(0xFFF4F8FA);
  static const onSurface = Color(0xFF0F242D);
  static const onSurfaceVariant = Color(0xFF354B54);
  static const surfaceLowest = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFEBF3F7);
  static const surfaceContainer = Color(0xFFE1ECF2);
  static const surfaceHigh = Color(0xFFD6E5EC);
  static const surfaceHighest = Color(0xFFCADCE5);
  static const outline = Color(0xFF627A84);
  static const outlineVariant = Color(0xFFC2D4DC);
  static const inversePrimary = Color(0xFF69D5E9);

  static const success = Color(0xFF127A4E);
  static const successContainer = Color(0xFFD3F4E3);
  static const onSuccessContainer = Color(0xFF064027);
  static const warning = Color(0xFF9A5B00);
  static const warningContainer = Color(0xFFFFE8C2);
  static const onWarningContainer = Color(0xFF5C3500);

  /// Water colours for the tank drawing.
  static const water = Color(0xFF1E7A89);
  static const waterDeep = Color(0xFF006673);
  static const waterSurface = Color(0xFF7FC3CE);

  static const display = 'Saira';
  static const body = 'BeVietnamPro';
  static const mono = 'FragmentMono';

  static const rSm = 6.0, r = 12.0, rMd = 16.0, rLg = 20.0, rXl = 28.0;

  static const TextStyle monoSm = TextStyle(
    fontFamily: mono,
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.2,
  );
  static const TextStyle monoMd = TextStyle(
    fontFamily: mono,
    fontSize: 14,
    height: 20 / 14,
  );

  static ThemeData theme() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: primaryContainer,
      onPrimaryContainer: Color(0xFFF8FEFF),
      secondary: secondary,
      onSecondary: Colors.white,
      secondaryContainer: secondaryContainer,
      onSecondaryContainer: onSecondaryContainer,
      tertiary: tertiary,
      onTertiary: Colors.white,
      error: error,
      onError: Colors.white,
      errorContainer: errorContainer,
      onErrorContainer: onErrorContainer,
      surface: background,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      surfaceDim: Color(0xFFD8E5EB),
      surfaceBright: surfaceLowest,
      surfaceContainerLowest: surfaceLowest,
      surfaceContainerLow: surfaceLow,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHighest,
      outline: outline,
      outlineVariant: outlineVariant,
      inverseSurface: Color(0xFF162E38),
      onInverseSurface: Color(0xFFEAF4F8),
      inversePrimary: inversePrimary,
      shadow: Colors.black,
      scrim: Colors.black,
    );

    TextStyle d(double size, double lh, FontWeight w, [double ls = 0]) =>
        TextStyle(
          fontFamily: display,
          fontSize: size,
          height: lh / size,
          fontWeight: w,
          letterSpacing: ls,
        );
    TextStyle b(double size, double lh, FontWeight w, [double ls = 0]) =>
        TextStyle(
          fontFamily: body,
          fontSize: size,
          height: lh / size,
          fontWeight: w,
          letterSpacing: ls,
        );

    final text = TextTheme(
      displayLarge: d(40, 44, FontWeight.w700, -0.5),
      displayMedium: d(32, 36, FontWeight.w700, -0.25),
      displaySmall: d(28, 34, FontWeight.w700, -0.25),
      headlineLarge: d(34, 40, FontWeight.w600, -0.25),
      headlineMedium: d(24, 30, FontWeight.w600, -0.15),
      headlineSmall: d(20, 26, FontWeight.w600),
      titleLarge: b(18, 24, FontWeight.w600),
      titleMedium: b(16, 22, FontWeight.w600),
      titleSmall: b(14, 20, FontWeight.w600, 0.1),
      bodyLarge: b(16, 24, FontWeight.w400),
      bodyMedium: b(14, 20, FontWeight.w400),
      bodySmall: b(12, 16, FontWeight.w400, 0.1),
      labelLarge: b(14, 20, FontWeight.w600, 0.1),
      labelMedium: b(12, 16, FontWeight.w600, 0.2),
      labelSmall: b(11, 16, FontWeight.w600, 0.2),
    ).apply(bodyColor: onSurface, displayColor: onSurface);

    final pill = WidgetStatePropertyAll<OutlinedBorder>(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    );
    const minSize = WidgetStatePropertyAll(Size(64, 48));
    const buttonPadding = WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: 16),
    );
    final labelStyle = WidgetStatePropertyAll(text.titleMedium);

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(r),
      borderSide: BorderSide(color: c, width: w),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: body,
      textTheme: text,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        titleTextStyle: text.headlineSmall,
        shape: const Border(bottom: BorderSide(color: outlineVariant)),
      ),
      cardTheme: CardThemeData(
        color: surfaceLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rLg),
          side: const BorderSide(color: outlineVariant),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: outlineVariant,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: pill,
          minimumSize: minSize,
          padding: buttonPadding,
          textStyle: labelStyle,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: pill,
          minimumSize: minSize,
          padding: buttonPadding,
          textStyle: labelStyle,
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? outline : onSurface,
          ),
          backgroundColor: const WidgetStatePropertyAll(surfaceLowest),
          side: const WidgetStatePropertyAll(BorderSide(color: outlineVariant)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled)
                ? primary.withValues(alpha: 0.38)
                : primary,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 2,
        extendedTextStyle: text.titleMedium,
        shape: const StadiumBorder(),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: text.bodyLarge?.copyWith(color: outline),
        labelStyle: text.bodyMedium?.copyWith(color: onSurfaceVariant),
        helperStyle: text.bodySmall?.copyWith(color: onSurfaceVariant),
        prefixIconColor: onSurfaceVariant,
        suffixIconColor: onSurfaceVariant,
        border: border(outlineVariant),
        enabledBorder: border(outlineVariant),
        focusedBorder: border(primary, 2),
        errorBorder: border(error),
        focusedErrorBorder: border(error, 2),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceLowest,
        selectedColor: primary,
        labelStyle: text.labelLarge,
        secondaryLabelStyle: text.labelLarge?.copyWith(color: Colors.white),
        checkmarkColor: Colors.white,
        side: const BorderSide(color: outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.standard,
          textStyle: WidgetStatePropertyAll(text.labelLarge),
          // Selected segment is filled with the primary colour so the choice
          // reads at a glance; the others stay plain.
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? primary : surfaceLowest,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? Colors.white
                : onSurfaceVariant,
          ),
          iconColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? Colors.white
                : onSurfaceVariant,
          ),
          side: const WidgetStatePropertyAll(BorderSide(color: outlineVariant)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceLowest,
        surfaceTintColor: Colors.transparent,
        indicatorColor: secondaryContainer,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelMedium?.copyWith(
            color: s.contains(WidgetState.selected)
                ? primary
                : onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? primary
                : onSurfaceVariant,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(rXl)),
        titleTextStyle: text.headlineSmall,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF162E38),
        contentTextStyle: text.bodyMedium?.copyWith(
          color: const Color(0xFFEAF4F8),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(r)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: surfaceContainer,
      ),
      listTileTheme: const ListTileThemeData(iconColor: onSurfaceVariant),
    );
  }
}
