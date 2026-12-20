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
    required this.shadow,
    required this.heroTop,
    required this.heroBottom,
    required this.ambient,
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

  bool get isDark => ground.computeLuminance() < 0.5;

  /// Base colour of drop shadows (tinted, never pure black).
  final Color shadow;

  /// Gradient of the hero card, top-left to bottom-right.
  final Color heroTop;
  final Color heroBottom;

  /// Soft glow painted behind every page.
  final Color ambient;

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
    shadow: Color(0xFF1B3A32),
    heroTop: Color(0xFF16A08A),
    heroBottom: Color(0xFF07503F),
    ambient: Color(0xFF3DBFA5),
  );

  static const dark = AppPalette(
    ground: Color(0xFF080F0D),
    surface: Color(0xFF16231F),
    line: Color(0xFF2B3F38),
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
    shadow: Color(0xFF000000),
    heroTop: Color(0xFF22B59A),
    heroBottom: Color(0xFF0A5C4E),
    ambient: Color(0xFF2EC4A5),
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
    Color? shadow,
    Color? heroTop,
    Color? heroBottom,
    Color? ambient,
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
      shadow: shadow ?? this.shadow,
      heroTop: heroTop ?? this.heroTop,
      heroBottom: heroBottom ?? this.heroBottom,
      ambient: ambient ?? this.ambient,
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
      shadow: l(shadow, other.shadow),
      heroTop: l(heroTop, other.heroTop),
      heroBottom: l(heroBottom, other.heroBottom),
      ambient: l(ambient, other.ambient),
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

/// Soft layered depth: a tight contact shadow plus a wide, faint ambient one.
/// Colours come from the palette so they work in light and dark.
abstract final class Depth {
  /// Cards resting on the page.
  static List<BoxShadow> card(AppPalette p) => [
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.55 : 0.07),
      blurRadius: 3,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.55 : 0.10),
      blurRadius: 28,
      spreadRadius: -4,
      offset: const Offset(0, 12),
    ),
    if (p.isDark)
      BoxShadow(
        color: p.accent.withValues(alpha: 0.10),
        blurRadius: 36,
        spreadRadius: -10,
        offset: const Offset(0, 14),
      ),
  ];

  /// A card under the mouse: it lifts, so the shadow grows and picks up colour.
  static List<BoxShadow> lifted(AppPalette p) => [
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.6 : 0.10),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.6 : 0.16),
      blurRadius: 40,
      spreadRadius: -4,
      offset: const Offset(0, 22),
    ),
    BoxShadow(
      color: p.accent.withValues(alpha: p.isDark ? 0.22 : 0.12),
      blurRadius: 40,
      spreadRadius: -8,
      offset: const Offset(0, 18),
    ),
  ];

  /// A card being pressed: it sinks, so the shadow shrinks.
  static List<BoxShadow> pressed(AppPalette p) => [
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.30 : 0.07),
      blurRadius: 1,
      offset: const Offset(0, 1),
    ),
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.2 : 0.05),
      blurRadius: 10,
      spreadRadius: -3,
      offset: const Offset(0, 4),
    ),
  ];

  /// Floating things: the tab bar, sheets, the + button.
  static List<BoxShadow> floating(AppPalette p) => [
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.45 : 0.10),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
    BoxShadow(
      color: p.shadow.withValues(alpha: p.isDark ? 0.50 : 0.16),
      blurRadius: 36,
      spreadRadius: -6,
      offset: const Offset(0, 16),
    ),
  ];

  /// A coloured glow under an accent surface (hero card, + button).
  static List<BoxShadow> glow(Color color, {double strength = 1}) => [
    BoxShadow(
      color: color.withValues(alpha: 0.30 * strength),
      blurRadius: 28,
      spreadRadius: -6,
      offset: const Offset(0, 14),
    ),
    BoxShadow(
      color: color.withValues(alpha: 0.18 * strength),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
  ];
}

/// The darker shade a raised thing stands on: the visible thickness under a
/// button, chip or key.
Color edgeOf(Color c, {double amount = 0.38}) =>
    Color.lerp(c, const Color(0xFF000000), amount)!;

/// How thick raised buttons, chips and tabs are, in logical pixels.
const double raisedDepth = 4;

/// Colours of the glass ring on Home ("Where it went"): each category draws a
/// segment from a light tint to a deep tone, with a glowing dot beside its
/// name. Indexed by the category's colour index (cycling through four).
abstract final class RingColors {
  static const light = [
    Color(0xFFC9FFF2),
    Color(0xFFFFE4B8),
    Color(0xFFD4E1FF),
    Color(0xFFFFD3F3),
  ];
  static const deep = [
    Color(0xFF1DB89C),
    Color(0xFFE48A1F),
    Color(0xFF4A74D6),
    Color(0xFFB24FA4),
  ];
  static const dot = [
    Color(0xFF7CF2D6),
    Color(0xFFFFC27A),
    Color(0xFF9DBDFF),
    Color(0xFFF3A0E0),
  ];
}
