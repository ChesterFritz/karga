import 'package:flutter/material.dart';

import '../data/prices.dart';
import 'meter.dart';

/// The app's one visual rule: the more drivers agree, the bolder the number,
/// and a number from before the last Tuesday loses its fill.
class PriceText extends StatelessWidget {
  const PriceText(
    this.price, {
    super.key,
    required this.size,
    required this.color,
    required this.fill,
    this.old,
    this.rollIn = false,
    this.wait = Duration.zero,
    this.align = Alignment.center,
  });

  final Price price;
  final double size;
  final Color color;

  /// What is behind the number, showing through a hollow one.
  final Color fill;
  final bool? old;

  /// Count up from zero the first time.
  final bool rollIn;
  final Duration wait;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    final hollow = old ?? price.isOld(DateTime.now()), weight = weightFor(price.drivers);
    return Meter(
      price.price.toStringAsFixed(2),
      size: size,
      weight: hollow ? weight.clamp(500, 800) : weight,
      color: color,
      fill: hollow ? fill : null,
      rollIn: rollIn,
      wait: wait,
      align: align,
    );
  }
}
