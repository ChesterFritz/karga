import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'motion.dart';

/// A row of a scrolling list that slides to its new place when the order
/// changes, so the eye can follow a station going up or down.
///
/// The list needs addRepaintBoundaries: false; each row brings its own.
class Glide extends StatefulWidget {
  const Glide({super.key, required this.turn, required this.order, required this.arriving, required this.child});

  /// Goes up each time the list is put in a new order. Scrolling does not count.
  final int turn;
  final int order;

  /// Part of a list that has just appeared, rather than scrolled into view.
  final bool arriving;
  final Widget child;

  @override
  State<Glide> createState() => _GlideState();
}

class _GlideState extends State<Glide> with TickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  AnimationController? _enter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_enter != null) return;
    final late = widget.order.clamp(0, 9) * 38, total = late + Move.change.inMilliseconds;
    _enter = AnimationController(vsync: this, duration: Duration(milliseconds: total), value: 1);
    _fade = CurvedAnimation(parent: _enter!, curve: Interval(late / total, 1, curve: Move.settle));
    if (widget.arriving && !Move.still(context)) _enter!.forward(from: 0);
  }

  late CurvedAnimation _fade;

  @override
  void dispose() {
    _fade.dispose();
    _enter?.dispose();
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _GlideBox(
    turn: widget.turn,
    move: _move,
    still: Move.still(context),
    child: FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _fade.drive(Tween(begin: const Offset(0, .35), end: Offset.zero)),
        child: RepaintBoundary(child: widget.child),
      ),
    ),
  );
}

class _GlideBox extends SingleChildRenderObjectWidget {
  const _GlideBox({required this.turn, required this.move, required this.still, super.child});
  final int turn;
  final AnimationController move;
  final bool still;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGlide(turn, move, still);

  @override
  void updateRenderObject(BuildContext context, _RenderGlide r) => r
    ..turn = turn
    ..still = still;
}

class _RenderGlide extends RenderProxyBox {
  _RenderGlide(this._turn, this.move, this.still);

  final AnimationController move;
  bool still;
  int _turn, _seen = -1;
  double? _last;
  double _from = 0;
  bool _waiting = false;

  set turn(int v) {
    if (v == _turn) return;
    _turn = v;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    move.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    move.removeListener(markNeedsPaint);
    super.detach();
  }

  double get _shift => _waiting ? _from : _from * (1 - Move.settle.transform(move.value));

  /// Where the list has put this row, from the top of all its content.
  double? get _place {
    RenderObject? r = this;
    while (r != null && r is! RenderSliver) {
      if (r.parentData case final SliverMultiBoxAdaptorParentData d) return d.layoutOffset;
      r = r.parent;
    }
    return null;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final y = _place;
    if (y != null) {
      if (_last case final last? when _seen != _turn && !still && (y - last).abs() > .5) {
        _from = (last + _shift - y).clamp(-900, 900);
        if (!_waiting) {
          _waiting = true;
          SchedulerBinding.instance.addPostFrameCallback((_) {
            _waiting = false;
            if (attached) move.forward(from: 0);
          });
        }
      }
      _seen = _turn;
      _last = y;
    }
    super.paint(context, offset.translate(0, _shift));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.translateByDouble(0, _shift, 0, 1);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
    offset: Offset(0, _shift),
    position: position,
    hitTest: (result, at) => super.hitTestChildren(result, position: at),
  );
}
