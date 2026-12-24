import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Colours come from the gym floor: black rubber, bare steel, and competition plates, whose code gives each one a job.
/// Yellow (15 kg) = go heavier. Blue (20 kg) = in progress, and actions. Green (10 kg) = achieved. Red (25 kg) = stop and look.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.floor, required this.panel, required this.inset, required this.line,
    required this.ink, required this.ink2, required this.ink3,
    required this.blue, required this.onBlue, required this.green, required this.red, required this.heavierInk, required this.heavierWash,
  });

  final Color floor, panel, inset, line, ink, ink2, ink3, blue, onBlue, green, red;
  /// Text and wash for "go heavier" on a normal surface. The solid yellow is [yellow].
  final Color heavierInk, heavierWash;

  static const yellow = Color(0xFFFFC21A);
  static const onYellow = Color(0xFF1B1F22);

  /// The rubber tile, the same day and night.
  static const rubber = Color(0xFF1C2125);
  static const onRubber = Color(0xFFF1F4F5);
  static const onRubber2 = Color(0xFFB3BEC5);

  static const light = Palette(
    floor: Color(0xFFE6EAEC), panel: Color(0xFFF6F8F9), inset: Color(0xFFDAE0E3), line: Color(0xFFCBD3D7),
    ink: Color(0xFF161B1F), ink2: Color(0xFF465159), ink3: Color(0xFF5F6B73),
    blue: Color(0xFF1C54D4), onBlue: Colors.white, green: Color(0xFF0F7A45), red: Color(0xFFC2262B),
    heavierInk: Color(0xFF7A5600), heavierWash: Color(0xFFFFEFC2),
  );

  static const dark = Palette(
    floor: Color(0xFF14181B), panel: Color(0xFF1E2428), inset: Color(0xFF2A3237), line: Color(0xFF343E44),
    ink: Color(0xFFEEF2F4), ink2: Color(0xFFB1BCC3), ink3: Color(0xFF8F9BA3),
    blue: Color(0xFF8AB0FF), onBlue: Color(0xFF0B1A3A), green: Color(0xFF4CC98A), red: Color(0xFFFF8A85),
    heavierInk: Color(0xFFFFCB45), heavierWash: Color(0xFF3A3014),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) => other == null || t < 0.5 ? this : other;
}

extension PaletteOf on BuildContext {
  Palette get c => Theme.of(this).extension<Palette>()!;
  bool get still => MediaQuery.disableAnimationsOf(this);
}

/// One family, Archivo, whose width axis does the work: wide like the numbers cast into a plate for loads,
/// normal for reading, slightly narrow for small labels.
abstract final class Type {
  static TextStyle _style(double size, double weight, double width, double height) => TextStyle(
        fontFamily: 'Archivo',
        fontSize: size,
        height: height,
        fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
        fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle load(double size) => _style(size, 800, 125, 1);
  static final title = _style(28, 750, 112, 1.12);
  static final heading = _style(19, 700, 108, 1.25);
  static final strong = _style(16, 650, 100, 1.35);
  static final body = _style(16, 430, 100, 1.45);
  static final small = _style(14, 450, 98, 1.4);
  static final smallStrong = _style(14, 650, 98, 1.4);
  static final tiny = _style(12, 550, 96, 1.3);
}

const curve = Cubic(0.2, 0.8, 0.2, 1);

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.light ? Palette.light : Palette.dark;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF1C54D4), brightness: brightness).copyWith(
    primary: p.blue, onPrimary: p.onBlue, surface: p.panel, onSurface: p.ink, onSurfaceVariant: p.ink2,
    outline: p.line, outlineVariant: p.line, error: p.red, surfaceContainerHighest: p.inset,
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: color, width: width));
  final buttonShape = WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)));
  const buttonPadding = WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18, vertical: 14));

  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.floor,
    canvasColor: p.floor,
    extensions: [p],
    fontFamily: 'Archivo',
    splashFactory: InkSparkle.splashFactory,
    textTheme: TextTheme(bodyLarge: Type.body, bodyMedium: Type.body, bodySmall: Type.small, titleMedium: Type.strong, titleLarge: Type.heading, labelLarge: Type.strong)
        .apply(bodyColor: p.ink, displayColor: p.ink),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.panel,
      hintStyle: Type.body.copyWith(color: p.ink3),
      labelStyle: Type.body.copyWith(color: p.ink2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(p.line),
      enabledBorder: border(p.line),
      focusedBorder: border(p.blue, 2),
      errorBorder: border(p.red),
      focusedErrorBorder: border(p.red, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(shape: buttonShape, padding: buttonPadding, textStyle: WidgetStatePropertyAll(Type.strong), minimumSize: const WidgetStatePropertyAll(Size(48, 48))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: buttonShape, padding: buttonPadding, textStyle: WidgetStatePropertyAll(Type.strong), minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
        foregroundColor: WidgetStatePropertyAll(p.ink), side: WidgetStatePropertyAll(BorderSide(color: p.line, width: 1.5)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(shape: buttonShape, textStyle: WidgetStatePropertyAll(Type.strong), foregroundColor: WidgetStatePropertyAll(p.blue), minimumSize: const WidgetStatePropertyAll(Size(48, 44))),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.panel, surfaceTintColor: Colors.transparent, showDragHandle: true, dragHandleColor: p.line,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.panel, surfaceTintColor: Colors.transparent, titleTextStyle: Type.heading.copyWith(color: p.ink), contentTextStyle: Type.body.copyWith(color: p.ink2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating, backgroundColor: p.ink, contentTextStyle: Type.small.copyWith(color: p.floor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.floor, foregroundColor: p.ink, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0, centerTitle: false,
      titleTextStyle: Type.heading.copyWith(color: p.ink),
      systemOverlayStyle: brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.blue : p.inset),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onBlue : p.ink3),
      trackOutlineColor: WidgetStatePropertyAll(p.line),
    ),
  );
}
