import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/widgets/motion.dart';

/// Distance, not release speed, determines whether a mark is requested.
class AttendanceSwipe extends StatefulWidget {
  const AttendanceSwipe(
      {super.key,
      required this.child,
      required this.onMark,
      this.enabled = true,
      this.radius = 20});
  final Widget child;
  final Future<void> Function(AttendanceStatus) onMark;
  final bool enabled;
  final double radius;

  @override
  State<AttendanceSwipe> createState() => _AttendanceSwipeState();
}

class _AttendanceSwipeState extends State<AttendanceSwipe>
    with SingleTickerProviderStateMixin {
  late final _offset = AnimationController.unbounded(vsync: this);
  final _progress = ValueNotifier<double>(0);
  double _distance = 0;
  bool _saving = false;
  bool _dragging = false;
  int _buzzed = 0;

  @override
  void didUpdateWidget(AttendanceSwipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _dragging) {
      _dragging = false;
      _offset.value = 0;
    }
  }

  @override
  void dispose() {
    _offset.dispose();
    _progress.dispose();
    super.dispose();
  }

  void _start(DragStartDetails details) {
    _offset.value = 0;
    _distance = 0;
    _dragging = true;
    _buzzed = 0;
  }

  void _update(DragUpdateDetails details) {
    if (!_dragging) return;
    _distance =
        (_distance + details.delta.dx / context.size!.width).clamp(-1.0, 1.0);
    final amount = _distance.abs();
    final sign = _distance.sign;
    if (amount >= MarkCue.threshold && _buzzed != sign) {
      _buzzed = sign.toInt();
      Haptics.selection();
    }
    _progress.value = amount;
    // Keep part of the class visible even on a long drag.
    _offset.value = sign *
        (amount <= MarkCue.threshold
            ? amount
            : MarkCue.threshold + (amount - MarkCue.threshold) * .28);
  }

  void _release({bool cancel = false}) {
    if (!_dragging) return;
    _dragging = false;
    if (MediaQuery.disableAnimationsOf(context) || _offset.value == 0) {
      _offset.value = 0;
    } else {
      _offset.animateWith(SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 580, damping: 49),
          _offset.value,
          0,
          0,
          snapToEnd: true));
    }
    if (cancel ||
        _saving ||
        !widget.enabled ||
        _distance.abs() < MarkCue.threshold) {
      return;
    }
    final present =
        (_distance > 0) == (Directionality.of(context) == TextDirection.ltr);
    _submit(present ? AttendanceStatus.present : AttendanceStatus.absent);
  }

  Future<void> _submit(AttendanceStatus status) async {
    setState(() => _saving = true);
    try {
      await widget.onMark(status);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled && !_saving;
    return IgnorePointer(
        ignoring: _saving,
        child: Listener(
            // A drag recognizer can deliver an end callback for a cancelled pointer.
            onPointerCancel: (_) => _release(cancel: true),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: enabled ? _start : null,
              onHorizontalDragUpdate: enabled ? _update : null,
              onHorizontalDragCancel:
                  enabled ? () => _release(cancel: true) : null,
              onHorizontalDragEnd: enabled ? (_) => _release() : null,
              child: AnimatedBuilder(
                  animation: _offset,
                  child: widget.child,
                  builder: (context, child) {
                    final x = _offset.value;
                    return Stack(
                        fit: StackFit.passthrough,
                        clipBehavior: Clip.none,
                        children: [
                          if (x != 0)
                            Positioned.fill(
                                child: ExcludeSemantics(
                                    child: MarkCue(
                                        present: (x > 0) ==
                                            (Directionality.of(context) ==
                                                TextDirection.ltr),
                                        progress: _progress,
                                        radius: widget.radius))),
                          ClipRect(
                              clipBehavior: x == 0 ? Clip.none : Clip.hardEdge,
                              child: FractionalTranslation(
                                  translation: Offset(x, 0), child: child)),
                        ]);
                  }),
            )));
  }
}
