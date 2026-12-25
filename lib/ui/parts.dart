import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/prices.dart';
import 'motion.dart';
import 'tint.dart';

/// Main action. Tall enough for a gloved thumb.
class BigButton extends StatelessWidget {
  const BigButton(this.label, {super.key, required this.onTap, this.color, this.onColor, this.outline = false, this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final Color? color, onColor;
  final bool outline, busy;

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context), on = onTap != null && !busy;
    final back = outline ? Colors.transparent : on ? color ?? ink.button : ink.off;
    final front = on ? onColor ?? (outline ? ink.text : ink.onButton) : ink.onOff;
    return Semantics(
      button: true,
      enabled: on,
      child: Press(
        on: on,
        child: AnimatedContainer(
          duration: Move.of(context, const Duration(milliseconds: 240)),
          curve: Move.settle,
          decoration: BoxDecoration(
            color: back,
            borderRadius: BorderRadius.circular(12),
            border: outline ? Border.all(color: front.withValues(alpha: .6), width: 2) : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: on ? onTap : null,
              customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: outline ? 56 : 60, minWidth: 60),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: outline ? 14 : 16, vertical: outline ? 6 : 8),
                    child: busy
                        ? SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3, color: front))
                        : Text(label, textAlign: TextAlign.center, style: type(Txt.body, weight: Txt.strong, color: front, height: 1.15)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, required this.onTap, this.color, this.underline = false});
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final bool underline;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(label, style: type(Txt.body, weight: Txt.strong, color: color ?? Tint.of(context).text, decoration: underline ? TextDecoration.underline : null)),
          ),
        ),
      ),
    ),
  );
}

/// The five fuels in one scrolling bar, always showing the chosen one. The
/// highlight slides from one to the next.
class FuelBar extends StatefulWidget {
  const FuelBar({super.key, required this.fuel, required this.onPick});
  final Fuel fuel;
  final ValueChanged<Fuel> onPick;

  @override
  State<FuelBar> createState() => _FuelBarState();
}

class _FuelBarState extends State<FuelBar> {
  final _keys = {for (final f in Fuel.values) f: GlobalKey()}, _row = GlobalKey();
  Rect? _at;
  bool _slide = false;

  void _show({bool slide = true}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final c = _keys[widget.fuel]?.currentContext, box = c?.findRenderObject(), row = _row.currentContext?.findRenderObject();
    if (c == null || box is! RenderBox || row is! RenderBox) return;
    final at = box.localToGlobal(Offset.zero, ancestor: row) & box.size;
    if (at != _at) {
      setState(() {
        _slide = slide && _at != null;
        _at = at;
      });
    }
    final still = Move.still(context);
    Scrollable.ensureVisible(c, alignment: .5, duration: slide && !still ? Move.change : Duration.zero, curve: Move.settle);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.textScalerOf(context); // other text size, other widths
    _show(slide: false);
  }

  @override
  void didUpdateWidget(FuelBar old) {
    super.didUpdateWidget(old);
    if (old.fuel != widget.fuel) _show();
  }

  @override
  Widget build(BuildContext context) {
    final ink = Tint.of(context), at = _at;
    final time = _slide ? Move.of(context, Move.change) : Duration.zero;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Stack(
        key: _row,
        children: [
          if (at != null)
            AnimatedPositioned(
              duration: time,
              curve: Move.settle,
              left: at.left,
              width: at.width,
              top: 4,
              bottom: 4,
              child: DecoratedBox(decoration: BoxDecoration(color: ink.button, borderRadius: BorderRadius.circular(8))),
            ),
          Material(
            type: MaterialType.transparency,
            child: Row(
              children: [
                for (final f in Fuel.values)
                  Semantics(
                    key: _keys[f],
                    button: true,
                    selected: f == widget.fuel,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        if (f != widget.fuel) HapticFeedback.selectionClick();
                        widget.onPick(f);
                      },
                      child: Container(
                        height: 52,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 10), // so that the next fuel peeks out beside the gear
                        child: AnimatedDefaultTextStyle(
                          duration: Move.of(context, const Duration(milliseconds: 220)),
                          style: type(Txt.small, weight: Txt.strong, color: f == widget.fuel ? ink.onButton : ink.text),
                          child: Text(f.label),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Number keys for typing while standing at a pump.
class NumberPad extends StatelessWidget {
  const NumberPad({super.key, required this.onKey, this.point = false});

  /// Gets a digit, "." or "Delete".
  final ValueChanged<String> onKey;
  final bool point;

  @override
  Widget build(BuildContext context) {
    // On a small phone the keys give way, so the number being typed stays readable.
    final ink = Tint.of(context), tall = MediaQuery.sizeOf(context).height < 700 ? 48.0 : 60.0;
    Widget key(String k) => Expanded(
      child: k.isEmpty
          ? SizedBox(height: tall)
          : Semantics(
              button: true,
              label: k == '.' ? 'Decimal point' : null,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onKey(k);
                },
                child: Press(
                  depth: .8,
                  child: SizedBox(
                    height: tall,
                    child: Center(child: Text(k, style: type(k == 'Delete' ? Txt.body : Txt.title, weight: Txt.strong, color: ink.text))),
                  ),
                ),
              ),
            ),
    );
    return Material(
      color: ink.canvas,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            [point ? '.' : '', '0', 'Delete'],
          ])
            DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: ink.rule))),
              child: Row(children: [for (final k in row) key(k)]),
            ),
        ],
      ),
    );
  }
}

/// Takes a message away when a new page opens, so it never covers that page's button.
void clearToast(BuildContext context) => WidgetsBinding.instance.addPostFrameCallback((_) {
  if (context.mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
});

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: type(Txt.body, weight: Txt.strong, color: Tint.petrol)),
        backgroundColor: Colors.white,
        behavior: SnackBarBehavior.floating,
        elevation: 6,
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
}
