import 'package:material_ui/material_ui.dart';

/// Design tokens: "Warm paper, deep teal".
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.ground,
    required this.surface,
    required this.line,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.accentSoft,
    required this.amber,
    required this.warnBg,
    required this.warnInk,
    required this.categories,
  });

  final Color ground;
  final Color surface;
  final Color line;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color accentSoft;
  final Color amber;
  final Color warnBg;
  final Color warnInk;
  final List<Color> categories;

  static const light = AppPalette(
    ground: Color(0xFFF5F3EE),
    surface: Color(0xFFFFFFFF),
    line: Color(0xFFE7E3DA),
    ink: Color(0xFF16211D),
    muted: Color(0xFF5E6B65),
    accent: Color(0xFF0E6B5E),
    accentSoft: Color(0xFFDCEFE9),
    amber: Color(0xFFB45309),
    warnBg: Color(0xFFFDF0DC),
    warnInk: Color(0xFF8A4B08),
    categories: [
      Color(0xFF0E6B5E),
      Color(0xFFB45309),
      Color(0xFF3E63A8),
      Color(0xFF8A4F7D),
    ],
  );

  static const dark = AppPalette(
    ground: Color(0xFF0F1714),
    surface: Color(0xFF17211D),
    line: Color(0xFF26332D),
    ink: Color(0xFFEAF1ED),
    muted: Color(0xFF9DB0A7),
    accent: Color(0xFF4CD0B3),
    accentSoft: Color(0xFF1D3A33),
    amber: Color(0xFFE8A24A),
    warnBg: Color(0xFF3A2A12),
    warnInk: Color(0xFFE8A24A),
    categories: [
      Color(0xFF4CD0B3),
      Color(0xFFE8A24A),
      Color(0xFF7FA2E8),
      Color(0xFFC98BBB),
    ],
  );

  @override
  AppPalette copyWith({
    Color? ground,
    Color? surface,
    Color? line,
    Color? ink,
    Color? muted,
    Color? accent,
    Color? accentSoft,
    Color? amber,
    Color? warnBg,
    Color? warnInk,
    List<Color>? categories,
  }) {
    return AppPalette(
      ground: ground ?? this.ground,
      surface: surface ?? this.surface,
      line: line ?? this.line,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      amber: amber ?? this.amber,
      warnBg: warnBg ?? this.warnBg,
      warnInk: warnInk ?? this.warnInk,
      categories: categories ?? this.categories,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      ground: l(ground, other.ground),
      surface: l(surface, other.surface),
      line: l(line, other.line),
      ink: l(ink, other.ink),
      muted: l(muted, other.muted),
      accent: l(accent, other.accent),
      accentSoft: l(accentSoft, other.accentSoft),
      amber: l(amber, other.amber),
      warnBg: l(warnBg, other.warnBg),
      warnInk: l(warnInk, other.warnInk),
      categories: [
        for (var i = 0; i < categories.length; i++)
          l(categories[i], other.categories[i]),
      ],
    );
  }
}

extension ThemeX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Spacing scale.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

abstract final class Radii {
  static const double card = 22;
  static const double input = 14;
  static const double pill = 999;
}

/// Motion: 180-240 ms, ease-out.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 160);
  static const Duration base = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 240);
  static const Curve curve = Curves.easeOutCubic;
}
