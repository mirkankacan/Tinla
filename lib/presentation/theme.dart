import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

/// Time the live <-> stale fade and the other short state changes take.
const tunerFadeDuration = Duration(milliseconds: 120);

/// Bundled variable font family (Archivo, SIL OFL 1.1), see `assets/fonts`.
const tunerFontFamily = 'Archivo';

/// Palette of the "Esnaf Tabelasi" direction that has no slot in [ColorScheme].
///
/// Widgets and painters read every colour from here or from the
/// [ColorScheme]; literals live only in this file.
@immutable
class TunerColors extends ThemeExtension<TunerColors> {
  const TunerColors({
    required this.inTune,
    required this.warning,
    required this.copper,
    required this.copperLight,
    required this.copperDeep,
    required this.copperGlow,
    required this.enamelWhite,
    required this.doneLetter,
    required this.muted,
    required this.stringLine,
    required this.rulerMinor,
    required this.border,
    required this.surfaceRaised,
    this.staleOpacity = 0.5,
  });

  /// Patina green: used only for the in-tune and done states.
  final Color inTune;

  /// Vermilion: used only for out-of-tune.
  final Color warning;

  /// Copper leaf, brand accent and idle plate outline.
  final Color copper;

  /// Lit copper, the active note and lit plate fill.
  final Color copperLight;

  /// Flat drop-shadow copper behind the note and the plates.
  final Color copperDeep;

  /// Pale copper outline of a lit plate.
  final Color copperGlow;

  /// Enamel white: the inverted plate of a finished string.
  final Color enamelWhite;

  /// Dark green letter on an inverted plate.
  final Color doneLetter;

  /// Secondary labels.
  final Color muted;

  /// Steel string and fret lines.
  final Color stringLine;

  /// Minor ruler ticks.
  final Color rulerMinor;

  /// Chip and touch-band outline.
  final Color border;

  /// Chip and head fill, one step above the ground.
  final Color surfaceRaised;

  /// Opacity of a held reading (note, cents, needle, verdict) after the pitch
  /// was lost; the colours keep their meaning.
  final double staleOpacity;

  /// The one palette of the app.
  static const standard = TunerColors(
    inTune: Color(0xFF3FA37F),
    warning: Color(0xFFD2492A),
    copper: Color(0xFFC8803F),
    copperLight: Color(0xFFE7A765),
    copperDeep: Color(0xFF7A4A1F),
    copperGlow: Color(0xFFF6CFA3),
    enamelWhite: Color(0xFFE4EBEE),
    doneLetter: Color(0xFF2E8B68),
    muted: Color(0xFF8A9AA5),
    stringLine: Color(0xFF7C8E9A),
    rulerMinor: Color(0xFF3B4C58),
    border: Color(0xFF2E3E4A),
    surfaceRaised: Color(0xFF18242E),
  );

  /// Reads the palette from [context].
  static TunerColors of(BuildContext context) =>
      Theme.of(context).extension<TunerColors>() ?? standard;

  @override
  TunerColors copyWith({
    Color? inTune,
    Color? warning,
    Color? copper,
    Color? copperLight,
    Color? copperDeep,
    Color? copperGlow,
    Color? enamelWhite,
    Color? doneLetter,
    Color? muted,
    Color? stringLine,
    Color? rulerMinor,
    Color? border,
    Color? surfaceRaised,
    double? staleOpacity,
  }) => TunerColors(
    inTune: inTune ?? this.inTune,
    warning: warning ?? this.warning,
    copper: copper ?? this.copper,
    copperLight: copperLight ?? this.copperLight,
    copperDeep: copperDeep ?? this.copperDeep,
    copperGlow: copperGlow ?? this.copperGlow,
    enamelWhite: enamelWhite ?? this.enamelWhite,
    doneLetter: doneLetter ?? this.doneLetter,
    muted: muted ?? this.muted,
    stringLine: stringLine ?? this.stringLine,
    rulerMinor: rulerMinor ?? this.rulerMinor,
    border: border ?? this.border,
    surfaceRaised: surfaceRaised ?? this.surfaceRaised,
    staleOpacity: staleOpacity ?? this.staleOpacity,
  );

  @override
  TunerColors lerp(ThemeExtension<TunerColors>? other, double t) {
    if (other is! TunerColors) return this;
    return TunerColors(
      inTune: Color.lerp(inTune, other.inTune, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      copper: Color.lerp(copper, other.copper, t)!,
      copperLight: Color.lerp(copperLight, other.copperLight, t)!,
      copperDeep: Color.lerp(copperDeep, other.copperDeep, t)!,
      copperGlow: Color.lerp(copperGlow, other.copperGlow, t)!,
      enamelWhite: Color.lerp(enamelWhite, other.enamelWhite, t)!,
      doneLetter: Color.lerp(doneLetter, other.doneLetter, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      stringLine: Color.lerp(stringLine, other.stringLine, t)!,
      rulerMinor: Color.lerp(rulerMinor, other.rulerMinor, t)!,
      border: Color.lerp(border, other.border, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      staleOpacity: lerpDouble(staleOpacity, other.staleOpacity, t)!,
    );
  }
}

/// Archivo text style on the variable `wght` and `wdth` axes.
///
/// [width] is the CSS `font-stretch` percentage (62 to 125), [spacingEm] the
/// letter spacing in em.
TextStyle tunerText({
  required double size,
  required double weight,
  double width = 100,
  double spacingEm = 0,
  double? height,
  Color? color,
  bool tabularFigures = false,
}) => TextStyle(
  fontFamily: tunerFontFamily,
  fontSize: size,
  fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
  fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
  fontFeatures: tabularFigures ? const [FontFeature.tabularFigures()] : null,
  letterSpacing: size * spacingEm,
  height: height,
  color: color,
);

/// The strings of the logo, the same as in `assets/brand/tinla-foreground.svg`.
const logoStringColor = Color(0xFFF4D9B8);

/// The one dark [ThemeData] of the app (no light theme).
ThemeData buildTunerTheme() {
  const colors = TunerColors.standard;
  const ink = Color(0xFF101820);
  final scheme = const ColorScheme.dark().copyWith(
    primary: colors.copper,
    onPrimary: ink,
    secondary: colors.copperLight,
    onSecondary: ink,
    tertiary: colors.inTune,
    onTertiary: ink,
    error: colors.warning,
    onError: colors.enamelWhite,
    surface: ink,
    onSurface: colors.enamelWhite,
    onSurfaceVariant: colors.muted,
    surfaceContainer: colors.surfaceRaised,
    surfaceContainerHigh: colors.surfaceRaised,
    outline: colors.border,
    outlineVariant: colors.border,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: tunerFontFamily,
    splashFactory: NoSplash.splashFactory,
    extensions: const [TunerColors.standard],
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      modalBackgroundColor: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        side: BorderSide(color: colors.border, width: 2),
      ),
    ),
  );
}
