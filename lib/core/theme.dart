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

/// Fonte da interface (arquivos em `assets/fonts/`).
const uiFont = 'Inter';

/// Cantos: controles (botões, campos) e superfícies (menus, janelas).
const controlRadius = 6.0;
const surfaceRadius = 8.0;

/// Sombra dos menus, janelas e cartões flutuantes.
const surfaceShadow = [BoxShadow(color: Color(0x29000000), offset: Offset(0, 4), blurRadius: 16)];

/// Textos da interface: tamanho e altura de linha em px.
abstract final class SkText {
  static const tab =
      TextStyle(fontSize: 13, height: 20 / 13, letterSpacing: 0, fontWeight: FontWeight.w500);
  static const body = TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0);
  static const strong =
      TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0, fontWeight: FontWeight.w500);
  static const label = TextStyle(fontSize: 11, height: 14 / 11, letterSpacing: 0);
  static const title =
      TextStyle(fontSize: 18, height: 26 / 18, letterSpacing: 0, fontWeight: FontWeight.w600);
}

/// Tema do app. Com [touch], botões, campos e menus ficam com pelo menos
/// 44 px de altura (tablet e celular).
ThemeData buildTheme(Brightness brightness, {bool touch = false}) {
  final dark = brightness == Brightness.dark;
  final c = dark ? CadColors.dark : CadColors.light;
  final controlHeight = touch ? 44.0 : 28.0;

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
    onSurfaceVariant: c.muted,
    surfaceContainerHigh: c.panel,
    outline: c.line,
    surfaceTint: Colors.transparent,
  );

  final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(controlRadius));
  final surfaceShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(surfaceRadius),
    side: BorderSide(color: c.line),
  );
  final disabled = c.muted.withValues(alpha: 0.5);

  ButtonStyle button({Color? background, Color? foreground, bool outlined = false}) => ButtonStyle(
        backgroundColor: background == null
            ? null
            : WidgetStateProperty.resolveWith(
                (s) => s.contains(WidgetState.disabled) ? c.grid : background,
              ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? disabled : foreground ?? c.stroke,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? disabled : foreground ?? c.stroke,
        ),
        elevation: const WidgetStatePropertyAll(0),
        minimumSize: WidgetStatePropertyAll(Size(0, controlHeight)),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: touch ? 16 : 12)),
        textStyle: WidgetStatePropertyAll(SkText.strong.copyWith(fontFamily: uiFont)),
        shape: WidgetStatePropertyAll(controlShape),
        side: outlined ? WidgetStatePropertyAll(BorderSide(color: c.line)) : null,
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );

  OutlineInputBorder fieldBorder(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(controlRadius),
        borderSide: BorderSide(color: color, width: width),
      );

  const text = TextTheme(
    titleLarge: SkText.title,
    titleMedium: SkText.tab,
    titleSmall: SkText.strong,
    bodyLarge: SkText.body,
    bodyMedium: SkText.body,
    bodySmall: SkText.label,
    labelLarge: SkText.strong,
    labelMedium: SkText.label,
    labelSmall: SkText.label,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: uiFont,
    textTheme: text.apply(bodyColor: c.stroke, displayColor: c.stroke),
    scaffoldBackgroundColor: c.bg,
    hoverColor: c.grid,
    splashFactory: NoSplash.splashFactory,
    iconTheme: IconThemeData(color: c.stroke, size: 24),
    dividerColor: c.line,
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    visualDensity: VisualDensity.standard,
    filledButtonTheme: FilledButtonThemeData(
      style: button(background: c.accent, foreground: c.onAccent),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button(background: c.panel, outlined: true),
    ),
    textButtonTheme: TextButtonThemeData(style: button()),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: c.bg,
      hoverColor: Colors.transparent,
      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: touch ? 14 : 6),
      hintStyle: SkText.body.copyWith(color: c.muted),
      labelStyle: SkText.body.copyWith(color: c.muted),
      errorStyle: SkText.label.copyWith(color: scheme.error),
      border: fieldBorder(c.line),
      enabledBorder: fieldBorder(c.line),
      focusedBorder: fieldBorder(c.accent, 2),
      errorBorder: fieldBorder(scheme.error),
      focusedErrorBorder: fieldBorder(scheme.error, 2),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.panel,
      elevation: 8,
      shadowColor: Colors.black38,
      shape: surfaceShape,
      menuPadding: const EdgeInsets.all(4),
      textStyle: SkText.body.copyWith(color: c.stroke, fontFamily: uiFont),
      labelTextStyle: WidgetStatePropertyAll(
        SkText.body.copyWith(color: c.stroke, fontFamily: uiFont),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.panel,
      elevation: 8,
      shadowColor: Colors.black38,
      shape: surfaceShape,
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: c.stroke,
        borderRadius: BorderRadius.circular(controlRadius),
      ),
      textStyle: SkText.label.copyWith(color: c.panel, fontFamily: uiFont),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.stroke,
      contentTextStyle: SkText.body.copyWith(color: c.panel, fontFamily: uiFont),
      shape: controlShape,
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      side: BorderSide(color: c.muted),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 2,
      activeTrackColor: c.accent,
      inactiveTrackColor: c.line,
      thumbColor: c.accent,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: touch ? 9 : 6),
      overlayShape: RoundSliderOverlayShape(overlayRadius: touch ? 20 : 12),
    ),
    extensions: [c],
  );
}
