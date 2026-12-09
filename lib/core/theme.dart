import 'package:flutter/material.dart';

/// Cores específicas do desenho (canvas, grade, traços), além do ColorScheme.
@immutable
class CadColors extends ThemeExtension<CadColors> {
  const CadColors({
    required this.bg,
    required this.panel,
    required this.line,
    required this.canvas,
    required this.grid,
    required this.gridMajor,
    required this.stroke,
    required this.strokeMuted,
    required this.accent,
    required this.accentTint,
    required this.onAccent,
    required this.muted,
  });

  final Color bg;
  final Color panel;
  final Color line;
  final Color canvas;
  final Color grid;
  final Color gridMajor;
  final Color stroke;
  final Color strokeMuted;
  final Color accent;
  final Color accentTint;
  final Color onAccent;
  final Color muted;

  static const light = CadColors(
    bg: Color(0xFFFAFAF9),
    panel: Color(0xFFFFFFFF),
    line: Color(0x17000000),
    canvas: Color(0xFFFFFFFF),
    grid: Color(0x12000000),
    gridMajor: Color(0x24000000),
    stroke: Color(0xFF1F1F1E),
    strokeMuted: Color(0xFF6B6B68),
    accent: Color(0xFF2F6FED),
    accentTint: Color(0x1F2F6FED),
    onAccent: Color(0xFFFFFFFF),
    muted: Color(0xFF6B6B68),
  );

  static const dark = CadColors(
    bg: Color(0xFF161616),
    panel: Color(0xFF1E1E1E),
    line: Color(0x1AFFFFFF),
    canvas: Color(0xFF121212),
    grid: Color(0x12FFFFFF),
    gridMajor: Color(0x26FFFFFF),
    stroke: Color(0xFFECECEA),
    strokeMuted: Color(0xFF9A9A96),
    accent: Color(0xFF6B9BFF),
    accentTint: Color(0x296B9BFF),
    onAccent: Color(0xFF0B1B3A),
    muted: Color(0xFF9A9A96),
  );

  static CadColors of(BuildContext context) =>
      Theme.of(context).extension<CadColors>() ?? light;

  @override
  CadColors copyWith({
    Color? bg,
    Color? panel,
    Color? line,
    Color? canvas,
    Color? grid,
    Color? gridMajor,
    Color? stroke,
    Color? strokeMuted,
    Color? accent,
    Color? accentTint,
    Color? onAccent,
    Color? muted,
  }) =>
      CadColors(
        bg: bg ?? this.bg,
        panel: panel ?? this.panel,
        line: line ?? this.line,
        canvas: canvas ?? this.canvas,
        grid: grid ?? this.grid,
        gridMajor: gridMajor ?? this.gridMajor,
        stroke: stroke ?? this.stroke,
        strokeMuted: strokeMuted ?? this.strokeMuted,
        accent: accent ?? this.accent,
        accentTint: accentTint ?? this.accentTint,
        onAccent: onAccent ?? this.onAccent,
        muted: muted ?? this.muted,
      );

  @override
  CadColors lerp(ThemeExtension<CadColors>? other, double t) {
    if (other is! CadColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return CadColors(
      bg: l(bg, other.bg),
      panel: l(panel, other.panel),
      line: l(line, other.line),
      canvas: l(canvas, other.canvas),
      grid: l(grid, other.grid),
      gridMajor: l(gridMajor, other.gridMajor),
      stroke: l(stroke, other.stroke),
      strokeMuted: l(strokeMuted, other.strokeMuted),
      accent: l(accent, other.accent),
      accentTint: l(accentTint, other.accentTint),
      onAccent: l(onAccent, other.onAccent),
      muted: l(muted, other.muted),
    );
  }
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final c = dark ? CadColors.dark : CadColors.light;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: dark ? const Color(0xFFFF8A80) : const Color(0xFFD64545),
    onError: dark ? const Color(0xFF1A0000) : const Color(0xFFFFFFFF),
    surface: c.panel,
    onSurface: c.stroke,
    surfaceContainerHigh: c.panel,
    outline: c.line,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    dividerColor: c.line,
    dividerTheme: DividerThemeData(color: c.line, thickness: 0.5, space: 0.5),
    visualDensity: VisualDensity.adaptivePlatformDensity,
    extensions: [c],
  );
}
