import 'package:flutter/material.dart';

import 'meter.dart';

/// Colours. Petrol is the ink; yellow means one thing only: the cheapest.
class Tint {
  const Tint._({
    required this.dark,
    required this.canvas,
    required this.text,
    required this.soft,
    required this.mist,
    required this.rule,
    required this.button,
    required this.onButton,
    required this.off,
    required this.onOff,
    required this.warn,
    required this.land,
    required this.park,
    required this.water,
    required this.road,
    required this.roadEdge,
    required this.sign,
  });

  final bool dark;
  final Color canvas, text, soft, mist, rule, button, onButton, off, onOff, warn;
  final Color land, park, water, road, roadEdge, sign;

  static const petrol = Color(0xFF00414C), petrolUp = Color(0xFF0B5865), petrolSoft = Color(0xFFC8DFE1);
  static const cheap = Color(0xFFFFCF24);

  static const day = Tint._(
    dark: false,
    canvas: Color(0xFFFFFFFF),
    text: petrol,
    soft: Color(0xFF3D6A72),
    mist: Color(0xFFEEF4F3),
    rule: Color(0xFFCFDEDC),
    button: petrol,
    onButton: Color(0xFFFFFFFF),
    off: Color(0xFFD5E0DF),
    onOff: Color(0xFF45646B),
    warn: Color(0xFF9C2F00),
    land: Color(0xFFDBE7E5),
    park: Color(0xFFC3DCC6),
    water: Color(0xFFA6CBD6),
    road: Color(0xFFFFFFFF),
    roadEdge: Color(0xFFA9C1BE),
    sign: Color(0xFFFFFFFF),
  );

  /// Follows the phone's dark mode, so it does not glare on a night shift.
  static const night = Tint._(
    dark: true,
    canvas: Color(0xFF05262D),
    text: Color(0xFFEAF4F4),
    soft: Color(0xFF9FBFC3),
    mist: Color(0xFF0B353E),
    rule: Color(0xFF1A4851),
    button: Color(0xFFEAF4F4),
    onButton: petrol,
    off: Color(0xFF16414A),
    onOff: Color(0xFFA3C1C5),
    warn: Color(0xFFFFB27A),
    land: Color(0xFF0A2F37),
    park: Color(0xFF0F3D38),
    water: Color(0xFF06212A),
    road: Color(0xFF29565F),
    roadEdge: Color(0xFF123B44),
    sign: Color(0xFF0B4350),
  );

  static Tint of(BuildContext context) => MediaQuery.platformBrightnessOf(context) == Brightness.dark ? night : day;

  ThemeData theme() => ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: 'Sofia',
    scaffoldBackgroundColor: canvas,
    colorScheme: ColorScheme.fromSeed(seedColor: petrol, brightness: dark ? Brightness.dark : Brightness.light).copyWith(
      primary: button,
      onPrimary: onButton,
      surface: canvas,
      onSurface: text,
    ),
    splashFactory: InkSparkle.splashFactory,
    textSelectionTheme: TextSelectionThemeData(cursorColor: text),
  );
}

/// Words come in five sizes and two weights. The weights stay quiet on purpose:
/// on a price, a bolder number means more drivers agree.
abstract final class Txt {
  static const double small = 16, body = 18, lead = 22, title = 32, huge = 44;
  static const double plain = 500, strong = 650;
}

/// Body text. The font is variable, so weight is set as a variation too.
TextStyle type(double size, {double weight = Txt.plain, Color? color, double height = 1.3, TextDecoration? decoration}) => TextStyle(
  fontFamily: 'Sofia',
  fontSize: size,
  fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
  fontVariations: [FontVariation('wght', weight)],
  height: height,
  color: color,
  decoration: decoration,
  decorationColor: color,
  leadingDistribution: TextLeadingDistribution.even,
);

/// Tall figures, like a roadside price board.
TextStyle figures(double size, {required double weight, Color? color, Paint? foreground}) => TextStyle(
  fontFamily: 'SofiaXC',
  fontSize: size,
  fontWeight: FontWeight.values[((weight / 100).round() - 1).clamp(0, 8)],
  fontVariations: [FontVariation('wght', weight)],
  fontFeatures: const [FontFeature.tabularFigures()],
  height: .86,
  letterSpacing: -.01 * size,
  leadingDistribution: TextLeadingDistribution.even,
  color: foreground == null ? color : null,
  foreground: foreground,
);

/// Pesos in figures: a smaller peso sign, raised to the top of the digits.
class Pesos extends StatelessWidget {
  const Pesos(this.amount, {super.key, required this.size, this.color, this.weight = 720, this.rollIn = false});
  final String amount;
  final double size, weight;
  final Color? color;
  final bool rollIn;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '₱$amount',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: size * .045, right: size * .05),
          child: Text('₱', style: figures(size * .56, weight: weight, color: color)),
        ),
        Meter(amount, size: size, weight: weight, color: color ?? Tint.of(context).text, align: Alignment.centerLeft, rollIn: rollIn),
      ],
    ),
  );
}
