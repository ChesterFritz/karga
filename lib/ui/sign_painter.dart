import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../data/prices.dart';
import 'tint.dart';

/// Draws the little roadside signs on the map as pictures the map can place.
class SignPainter {
  SignPainter(this.ink, this.scale);
  final Tint ink;
  final double scale;

  String name(String brand, Price p, {required bool old, required bool cheap}) =>
      '$brand|${p.price.toStringAsFixed(2)}|${weightFor(p.drivers).round()}|$old|$cheap|${ink.dark}';

  Future<Uint8List> draw(String brand, Price p, {required bool old, required bool cheap}) async {
    final face = cheap ? Tint.cheap : ink.sign, line = cheap ? Tint.petrol : ink.text;
    TextPainter lay(String s, TextStyle style) => TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout();

    final short = brand.length > 13 ? '${brand.substring(0, 12).trimRight()}…' : brand;
    final who = lay(short, type(13, weight: Txt.strong, color: line, height: 1.1));
    final weight = old ? 620.0 : weightFor(p.drivers), text = p.price.toStringAsFixed(2);
    final number = lay(text, figures(28, weight: weight, color: old ? face : line));

    const edge = 2.0, post = 10.0, padX = 7.0;
    final w = (who.width > number.width ? who.width : number.width) + 2 * (padX + edge), h = who.height + number.height + 10;
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder)..scale(scale);
    canvas.drawRect(Rect.fromLTWH(w / 2 - 2, h - 1, 4, post), Paint()..color = ink.text);
    final box = RRect.fromRectAndRadius(Rect.fromLTWH(edge / 2, edge / 2, w - edge, h - edge), const Radius.circular(4));
    canvas.drawRRect(box, Paint()..color = face);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = edge
      ..color = line;
    if (old) {
      for (final m in (Path()..addRRect(box)).computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 8) {
          canvas.drawPath(m.extractPath(d, d + 5), border);
        }
      }
    } else {
      canvas.drawRRect(box, border);
    }
    who.paint(canvas, Offset((w - who.width) / 2, 4));
    final at = Offset((w - number.width) / 2, 5 + who.height);
    if (old) {
      final outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = line;
      lay(text, figures(28, weight: weight, foreground: outline)).paint(canvas, at);
    }
    number.paint(canvas, at);
    final image = await recorder.endRecording().toImage((w * scale).ceil(), ((h + post - 1) * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }
}
