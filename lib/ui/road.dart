import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion.dart';
import 'tint.dart';

/// A road seen from the saddle, with the cheapest station's sign standing
/// beside it as far away as the real one.
///
/// It moves only by the meters given in [travel], so it stands still when the
/// rider does.
class RoadScene extends StatelessWidget {
  const RoadScene({super.key, required this.travel, this.meters, this.price, this.look = RoadLook.petrol, this.ringing = 0, this.fade});
  final Animation<double> travel;
  final double? meters;
  final String? price;
  final RoadLook look;

  /// From 0 to 1 while the phone sounds.
  final double ringing;

  /// The page's colour, for a road that ends here. Without it the road runs on
  /// below, under whatever the page draws next.
  final Color? fade;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: meters ?? 6000),
      duration: Move.of(context, const Duration(milliseconds: 1400)),
      curve: Move.settle,
      builder: (context, m, _) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _RoadPainter(travel, price == null ? null : m, price, look, ringing, fade)),
      ),
    ),
  );
}

class RoadLook {
  const RoadLook({required this.road, required this.line, required this.kerb, required this.board, required this.onBoard, required this.post});
  final Color road, line, kerb, board, onBoard, post;

  static const petrol = RoadLook(
    road: Color(0xFF064E5B),
    line: Color(0xFFC8DFE1),
    kerb: Color(0xFF2B7380),
    board: Tint.cheap,
    onBoard: Tint.petrol,
    post: Color(0xFFC8DFE1),
  );

  /// Once the screen has turned yellow.
  static const yellow = RoadLook(
    road: Color(0xFFF2BC00),
    line: Tint.petrol,
    kerb: Color(0xFFB98F00),
    board: Tint.petrol,
    onBoard: Tint.cheap,
    post: Tint.petrol,
  );
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.travel, this.meters, this.price, this.look, this.ringing, this.fade) : super(repaint: travel);
  final Animation<double> travel;
  final double? meters;
  final String? price;
  final RoadLook look;
  final double ringing;
  final Color? fade;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, sky = h * (fade == null ? .2 : .36);
    // Nearness: 1 at the wheel, 0 at the horizon. A road point is a place
    // across the road (-1 to 1 between the kerbs) at a nearness.
    const eye = 7.0;
    double near(double z) => eye / (eye + z);
    Offset at(double side, double n) => Offset(w * (.64 - .06 * n) + side * w * .56 * n, sky + (h * 1.02 - sky) * n);
    Path strip(double l, double r, double n0, double n1) {
      final a = at(l, n0), b = at(r, n0), c = at(r, n1), d = at(l, n1);
      return Path()..addPolygon([a, b, c, d], true);
    }

    final end = fade == null ? 2.4 : 1.2;
    canvas.save();
    if (fade != null) canvas.clipRect(Offset.zero & size);
    canvas
      ..drawPath(strip(-1, 1, 0, end), Paint()..color = look.road)
      ..drawPath(strip(-1.05, -1, 0, end), Paint()..color = look.kerb)
      ..drawPath(strip(1, 1.05, 0, end), Paint()..color = look.kerb);

    const gap = 13.0, long = 5.0;
    final moved = travel.value % gap;
    for (var i = 26; i >= -1; i--) {
      final z = i * gap - moved, n1 = near(math.max(z, -4)), n0 = near(z + long);
      if (z + long < -3.8) continue;
      // Far lines fade in rather than flicker. Near ones pass under the buttons.
      canvas.drawPath(strip(-.045, .045, n0, n1), Paint()..color = look.line.withValues(alpha: math.min(n1 * 5, (.85 - (n1 - .75) * 1.5).clamp(.1, .85))));
    }

    // Reflector posts pass by on both sides.
    const each = 26.0;
    final posts = travel.value % each;
    for (var i = 9; i >= -1; i--) {
      final z = i * each - posts;
      if (z < -4) continue;
      final n = near(z), paint = Paint()..color = look.kerb.withValues(alpha: (n * 7).clamp(0, 1));
      for (final side in const [-1.16, 1.16]) {
        final p = at(side, n);
        canvas.drawRect(Rect.fromLTWH(p.dx - 5 * n, p.dy - 62 * n, 10 * n, 62 * n), paint);
        canvas.drawRect(Rect.fromLTWH(p.dx - 5 * n, p.dy - 56 * n, 10 * n, 12 * n), Paint()..color = look.line.withValues(alpha: (n * 7).clamp(0, 1)));
      }
    }

    if (fade case final fade?) {
      final low = Rect.fromLTRB(0, h * .62, w, h);
      canvas.drawRect(low, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fade.withValues(alpha: 0), fade]).createShader(low));
    }
    canvas.restore();

    if (meters case final m? when price != null) {
      // Not to scale, or it would be a dot until the last corner.
      final n = .13 + .47 * math.exp(-m / 420), foot = at(1.12, n), s = .3 + 1.15 * math.exp(-m / 420);
      final wide = 104 * s, tall = 58 * s, x = math.min(foot.dx, w - wide / 2 - 20), top = math.max(foot.dy - 124 * s, 0.0);
      final board = RRect.fromRectAndRadius(Rect.fromLTWH(x - wide / 2, top, wide, tall), Radius.circular(7 * s));
      if (ringing > 0 && ringing < 1) {
        for (final late in const [0.0, .22, .44]) {
          final r = ((ringing - late) / .56).clamp(0.0, 1.0);
          if (r == 0 || r == 1) continue;
          canvas.drawRRect(
            board.inflate(34 * r),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 4 * (1 - r) + 1
              ..color = look.board.withValues(alpha: 1 - r),
          );
        }
      }
      canvas
        ..drawRect(Rect.fromLTRB(x - 4 * s, top + tall - 1, x + 4 * s, foot.dy), Paint()..color = look.post)
        ..drawRRect(board, Paint()..color = look.board);
      final text = TextPainter(
        text: TextSpan(text: price, style: figures(52 * s, weight: 760, color: look.onBoard)),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, board.center - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_RoadPainter o) => o.meters != meters || o.price != price || o.look != look || o.ringing != ringing || o.fade != fade;
}
