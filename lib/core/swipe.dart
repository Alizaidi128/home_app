import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../app/motion.dart';
import '../app/tokens.dart';

/// What a swipe to the right does (and how it looks while dragging).
class SwipeAction {
  const SwipeAction({
    required this.label,
    required this.icon,
    required this.onTriggered,
  });
  final String label;
  final IconData icon;

  /// Runs when the swipe is completed. The row then snaps back.
  final Future<void> Function() onTriggered;
}

/// How far across the row a swipe must be dragged, as a share of its width,
/// before letting go counts. Deliberately far, so scrolling past a row with a
/// slightly sideways thumb never does anything.
const swipeCommitShare = 0.55;

/// A row you can swipe: right runs [right] (and snaps back), left removes it
/// through [onDelete], which should show an Undo. Works with touch and mouse.
///
/// Built to be hard to set off by accident: the drag only starts when the
/// finger has moved clearly sideways (and much more sideways than up or
/// down), the row follows the finger, and it only counts when released past
/// [swipeCommitShare] of the width. A quick flick does nothing on its own.
class SwipeRow extends StatefulWidget {
  const SwipeRow({
    super.key,
    required this.id,
    required this.child,
    this.right,
    this.onDelete,
    this.radius = 14,
  });
  final Object id;
  final Widget child;
  final SwipeAction? right;
  final Future<void> Function()? onDelete;
  final double radius;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> with TickerProviderStateMixin {
  double _dx = 0;
  double _width = 1;
  bool _gone = false;

  late final AnimationController _slide = AnimationController(vsync: this)
    ..addListener(_onSlide);
  late final AnimationController _fold = AnimationController(
    vsync: this,
    value: 1,
  );
  double _from = 0, _to = 0;
  Curve _curve = Curves.easeOutCubic;

  @override
  void dispose() {
    _slide.dispose();
    _fold.dispose();
    super.dispose();
  }

  void _onSlide() {
    setState(
      () => _dx = _from + (_to - _from) * _curve.transform(_slide.value),
    );
  }

  Future<void> _animateTo(double target, {int ms = 200}) {
    _from = _dx;
    _to = target;
    _curve = Curves.easeOutCubic;
    _slide.duration = reduceMotion(context)
        ? Duration.zero
        : Duration(milliseconds: ms);
    return _slide.forward(from: 0).orCancel.catchError((_) {});
  }

  bool get _canRight => widget.right != null;
  bool get _canLeft => widget.onDelete != null;

  void _update(double delta) {
    if (_gone) return;
    var next = _dx + delta;
    if (!_canRight && next > 0) next = 0;
    if (!_canLeft && next < 0) next = 0;
    // The row can be pulled most of the way across, no further.
    next = next.clamp(-_width * 0.9, _width * 0.9);
    setState(() => _dx = next);
  }

  Future<void> _end() async {
    if (_gone) return;
    final reached = _dx.abs() >= _width * swipeCommitShare;
    if (_dx > 0 && reached && _canRight) {
      await _animateTo(0);
      await widget.right!.onTriggered();
    } else if (_dx < 0 && reached && _canLeft) {
      _gone = true;
      await _animateTo(-_width);
      if (!mounted) return;
      _fold.duration = reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 180);
      await _fold.reverse().orCancel.catchError((_) {});
      await widget.onDelete!();
      // The data change normally removes this row. If it is still here (a
      // failed delete), bring it back.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (mounted) {
        _fold.value = 1;
        setState(() {
          _gone = false;
          _dx = 0;
        });
      }
    } else {
      await _animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (!_canRight && !_canLeft) return widget.child;

    Widget back(Color bg, Color fg, IconData icon, String label, bool left) {
      final strength = (_dx.abs() / (_width * swipeCommitShare)).clamp(
        0.0,
        1.0,
      );
      return Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: left ? Alignment.centerLeft : Alignment.centerRight,
        child: Opacity(
          opacity: 0.35 + 0.65 * strength,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!left)
                Text(
                  label,
                  style: context.text.labelLarge!.copyWith(color: fg),
                ),
              if (!left) const SizedBox(width: 8),
              Icon(icon, size: 18, color: fg),
              if (left) const SizedBox(width: 8),
              if (left)
                Text(
                  label,
                  style: context.text.labelLarge!.copyWith(color: fg),
                ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth.isFinite && box.maxWidth > 0 ? box.maxWidth : 1;
        return RawGestureDetector(
          gestures: {
            _SwipeRecognizer:
                GestureRecognizerFactoryWithHandlers<_SwipeRecognizer>(
                  _SwipeRecognizer.new,
                  (r) => r
                    ..dragStartBehavior = DragStartBehavior.down
                    ..onUpdate = ((d) => _update(d.delta.dx))
                    ..onEnd = ((_) => _end())
                    ..onCancel = (() => _end()),
                ),
          },
          child: SizeTransition(
            sizeFactor: _fold,
            alignment: Alignment.topCenter,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: Stack(
                children: [
                  if (_dx > 0 && _canRight)
                    Positioned.fill(
                      child: back(
                        p.accentSoft,
                        p.accent,
                        widget.right!.icon,
                        widget.right!.label,
                        true,
                      ),
                    ),
                  if (_dx < 0 && _canLeft)
                    Positioned.fill(
                      child: back(
                        p.warnBg,
                        p.warnInk,
                        LucideIcons.trash2,
                        'Delete',
                        false,
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(_dx, 0),
                    child: widget.child,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A horizontal drag that only starts after a clear sideways move: at least
/// 28 px, and more than two and a half times the up-and-down movement. A
/// vertical scroll therefore always wins the gesture contest over a thumb that
/// drifts a little sideways.
class _SwipeRecognizer extends HorizontalDragGestureRecognizer {
  double _x = 0, _y = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _x = 0;
    _y = 0;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _x += event.delta.dx;
      _y += event.delta.dy;
    }
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) => _x.abs() > 28 && _x.abs() > _y.abs() * 2.5;
}
