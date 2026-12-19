import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

ThemeData buildTheme(Brightness brightness) {
  final isLight = brightness == Brightness.light;
  final p = isLight ? AppPalette.light : AppPalette.dark;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.accent,
    onPrimary: isLight ? Colors.white : p.ground,
    secondary: p.amber,
    onSecondary: isLight ? Colors.white : p.ground,
    error: const Color(0xFFB3261E),
    onError: Colors.white,
    surface: p.surface,
    onSurface: p.ink,
    outline: p.line,
  );

  TextStyle s(double size, FontWeight w, {double? height, double? spacing}) =>
      TextStyle(
        fontFamily: 'Manrope',
        fontSize: size,
        fontWeight: w,
        height: height,
        letterSpacing: spacing,
        color: p.ink,
      );

  final textTheme = TextTheme(
    displaySmall: s(40, FontWeight.w800, height: 1.1, spacing: -1),
    headlineMedium: s(28, FontWeight.w800, height: 1.15, spacing: -0.5),
    headlineSmall: s(22, FontWeight.w800, height: 1.2, spacing: -0.3),
    titleLarge: s(20, FontWeight.w700, height: 1.25),
    titleMedium: s(16, FontWeight.w700, height: 1.3),
    titleSmall: s(14, FontWeight.w700, height: 1.3),
    bodyLarge: s(16, FontWeight.w500, height: 1.4),
    bodyMedium: s(14, FontWeight.w500, height: 1.4),
    bodySmall: s(12, FontWeight.w500, height: 1.35).copyWith(color: p.muted),
    labelLarge: s(14, FontWeight.w700),
    labelMedium: s(12, FontWeight.w700),
    labelSmall: s(11, FontWeight.w700, spacing: 0.4).copyWith(color: p.muted),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.ground,
    canvasColor: p.ground,
    fontFamily: 'Manrope',
    textTheme: textTheme,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    dividerColor: p.line,
    extensions: [p],
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
    filledButtonTheme: FilledButtonThemeData(
      style:
          FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: isLight ? Colors.white : p.ground,
            minimumSize: const Size.fromHeight(54),
            shadowColor: p.accent.withValues(alpha: 0.45),
            textStyle: textTheme.labelLarge!.copyWith(fontSize: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.input + 2),
            ),
          ).copyWith(
            // A raised button; a disabled one lies flat.
            elevation: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? 0 : 3,
            ),
          ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      labelStyle: textTheme.bodyMedium!.copyWith(color: p.muted),
      floatingLabelStyle: textTheme.labelMedium!.copyWith(color: p.accent),
      hintStyle: textTheme.bodyMedium!.copyWith(color: p.muted),
      helperStyle: textTheme.bodySmall,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.input),
        borderSide: BorderSide(color: p.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.input),
        borderSide: BorderSide(color: p.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.input),
        borderSide: BorderSide(color: p.accent, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      shadowColor: p.shadow.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card + 4),
        side: BorderSide(color: p.line),
      ),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      showDragHandle: true,
      dragHandleColor: p.line,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.card),
        ),
        side: BorderSide(color: p.line),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        textStyle: textTheme.labelLarge,
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.ink,
      contentTextStyle: textTheme.bodyMedium!.copyWith(color: p.ground),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.input),
      ),
    ),
  );
}
