import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

/// A horizontal gesture confined to navigation controls, never class cards.
class SwipeSteps extends StatefulWidget {
  const SwipeSteps({super.key, required this.child, required this.onStep});
  final Widget child;
  final ValueChanged<int> onStep;
  @override
  State<SwipeSteps> createState() => _SwipeStepsState();
}

class _SwipeStepsState extends State<SwipeSteps> {
  double distance = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onHorizontalDragStart: (_) => distance = 0,
        onHorizontalDragUpdate: (event) => distance += event.delta.dx,
        onHorizontalDragEnd: (event) {
          final velocity = event.primaryVelocity ?? 0;
          if (distance.abs() < 42 &&
              (velocity.abs() < 450 ||
                  distance.abs() < 10 ||
                  velocity.sign != distance.sign)) {
            return;
          }
          widget.onStep((distance < 0 ? 1 : -1) *
              (Directionality.of(context) == TextDirection.ltr ? 1 : -1));
        },
        child: widget.child,
      );
}

/// Keep each navigator mounted, including its scroll position and route history.
class TabMotion extends StatefulWidget {
  const TabMotion({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;
  @override
  State<TabMotion> createState() => _TabMotionState();
}

class _TabMotionState extends State<TabMotion>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 230), value: 1);
  double sign = 1;
  @override
  void didUpdateWidget(TabMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      sign = widget.index > oldWidget.index ? 1 : -1;
      if (MediaQuery.disableAnimationsOf(context)) {
        controller.value = 1;
      } else {
        controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Stack(fit: StackFit.expand, children: [
      for (var i = 0; i < widget.children.length; i++)
        Offstage(
            offstage: i != widget.index,
            child: TickerMode(
                enabled: i == widget.index,
                child: AnimatedBuilder(
                    animation: controller,
                    child: widget.children[i],
                    builder: (context, child) {
                      final progress = reduced
                          ? 1.0
                          : Curves.easeOutCubic.transform(controller.value);
                      return FractionalTranslation(
                          translation: Offset(
                              sign *
                                  (1 - progress) *
                                  .085 *
                                  (Directionality.of(context) ==
                                          TextDirection.rtl
                                      ? -1
                                      : 1),
                              0),
                          child: Opacity(
                              opacity: .65 + .35 * progress, child: child));
                    }))),
    ]);
  }
}

class MarkCue extends StatelessWidget {
  const MarkCue(
      {super.key,
      required this.present,
      required this.progress,
      this.radius = 16});
  static const threshold = .4;
  final bool present;
  final double radius;
  final ValueListenable<double> progress;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
      valueListenable: progress,
      builder: (context, value, child) {
        final t = (value.abs() / threshold).clamp(0.0, 1.0);
        final reduced = MediaQuery.disableAnimationsOf(context);
        final color =
            present ? const Color(0xff087457) : const Color(0xffb32636);
        return Container(
            decoration: BoxDecoration(
                color: Color.lerp(
                    Color.alphaBlend(Colors.black26, color), color, t),
                borderRadius: BorderRadius.circular(radius)),
            alignment: present
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
                width: 76,
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Transform.scale(
                          scale: reduced ? 1 : .76 + .24 * t,
                          child: CustomPaint(
                              size: const Size.square(32),
                              painter: _MarkStroke(present, reduced ? 1 : t))),
                      const SizedBox(height: 4),
                      SizedBox(
                          height: 22,
                          child: t > .72
                              ? FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(present ? 'Present' : 'Absent',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: Colors.white)))
                              : null),
                    ]))));
      });
}

class _MarkStroke extends CustomPainter {
  const _MarkStroke(this.present, this.t);
  final bool present;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final pen = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6;
    canvas.drawCircle(center, 14, pen);
    if (t == 1) canvas.drawCircle(center, 14, Paint()..color = Colors.white);
    if (t == 1) {
      pen.color = present ? const Color(0xff087457) : const Color(0xffb32636);
    }
    final mid = present ? const Offset(14, 21) : const Offset(21, 21);
    final start = present ? const Offset(9, 16) : const Offset(11, 11);
    final a = (t * 2).clamp(0.0, 1.0);
    canvas.drawLine(start, Offset.lerp(start, mid, a)!, pen);
    if (t > .5) {
      final from = present ? mid : const Offset(21, 11);
      final to = present ? const Offset(23, 11) : const Offset(11, 21);
      canvas.drawLine(from, Offset.lerp(from, to, t * 2 - 1)!, pen);
    }
  }

  @override
  bool shouldRepaint(_MarkStroke old) => old.present != present || old.t != t;
}
