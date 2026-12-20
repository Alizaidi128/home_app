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
            // The look is painted by [backgroundBuilder]: a thick, top-lit key.
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            foregroundColor: isLight ? Colors.white : p.ground,
            disabledForegroundColor: p.muted,
            minimumSize: const Size.fromHeight(54),
            textStyle: textTheme.labelLarge!.copyWith(fontSize: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.input + 2),
            ),
          ).copyWith(
            backgroundBuilder: (context, states, child) {
              final off = states.contains(WidgetState.disabled);
              final down = states.contains(WidgetState.pressed);
              final base = off ? p.line : p.accent;
              final radius = BorderRadius.circular(Radii.input + 2);
              return Padding(
                padding: const EdgeInsets.only(bottom: raisedDepth),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 70),
                  transform: Matrix4.translationValues(
                    0,
                    down ? raisedDepth - 1 : 0,
                    0,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color.lerp(base, Colors.white, off ? 0.2 : 0.22)!,
                        base,
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: off ? 0.1 : 0.3),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: edgeOf(base, amount: off ? 0.15 : 0.42),
                        offset: Offset(0, down ? 1 : raisedDepth),
                      ),
                      if (!off)
                        BoxShadow(
                          color: p.accent.withValues(alpha: down ? 0.18 : 0.38),
                          blurRadius: 20,
                          spreadRadius: -4,
                          offset: const Offset(0, raisedDepth + 8),
                        ),
                    ],
                  ),
                  child: child,
                ),
              );
            },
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
