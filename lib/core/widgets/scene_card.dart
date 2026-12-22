import 'dart:math' as math;
import 'package:flutter/material.dart';

enum CardScene { alpine, coast, flight, campus, orbit }

enum SkyPlacement { standard, besideProgress, belowGoal, week }

/// Keeps the artwork outside the layout, hit-testing and semantics trees.
class SceneCard extends StatelessWidget {
  const SceneCard(
      {super.key,
      required this.scene,
      this.placement = SkyPlacement.standard,
      required this.decoration,
      required this.child,
      this.padding = EdgeInsets.zero,
      this.margin,
      this.width});
  final CardScene scene;
  final SkyPlacement placement;
  final BoxDecoration decoration;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double? width;

  @override
  Widget build(BuildContext context) => Container(
      margin: margin,
      width: width,
      clipBehavior: Clip.antiAlias,
      decoration: decoration,
      child: Stack(children: [
        Positioned.fill(child: CardSky(scene: scene, placement: placement)),
        Padding(
            padding: padding,
            child: child is InkWell
                ? Material(type: MaterialType.transparency, child: child)
                : child),
      ]));
}

class CardSky extends StatefulWidget {
  const CardSky(
      {super.key, required this.scene, this.placement = SkyPlacement.standard});
  final CardScene scene;
  final SkyPlacement placement;
  @override
  State<CardSky> createState() => _CardSkyState();
}

class _CardSkyState extends State<CardSky> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 4200));
  bool? _play;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final play = !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (play == _play) return;
    _play = play;
    if (play) {
      _clock.forward(from: 0);
    } else {
      _clock.value = 1;
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(
          child: CustomPaint(
              painter: _SkyPainter(widget.scene, widget.placement, _clock))));
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.scene, this.placement, this.clock) : super(repaint: clock);
  final CardScene scene;
  final SkyPlacement placement;
  final Animation<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height, u = math.min(w / 340, h / 118);
    final t = Curves.easeOutSine.transform(clock.value);
    final ink = Paint();
    void shape(Path path, int color) =>
        canvas.drawPath(path, ink..color = Color(color));
    void dot(Offset c, double r, int color) =>
        canvas.drawCircle(c, r, ink..color = Color(color));
    void glow(Offset c, double r) {
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = const RadialGradient(colors: [
              Color(0x7744eadd),
              Color(0x3465bbff),
              Color(0x0065bbff)
            ]).createShader(Rect.fromCircle(center: c, radius: r)));
    }

    final orbit = scene == CardScene.orbit;
    final flight = scene == CardScene.flight;
    final coast = scene == CardScene.coast;

    final lower = placement == SkyPlacement.belowGoal;
    final beside = placement == SkyPlacement.besideProgress;
    final week = placement == SkyPlacement.week;
    final anchor = switch (placement) {
      SkyPlacement.belowGoal => Offset(w * .865, h - 40 * u),
      SkyPlacement.besideProgress => Offset(w * .596, h * .30),
      SkyPlacement.week => Offset(w * .66, h * .185),
      SkyPlacement.standard => Offset(w * (orbit ? .76 : .79), h * .29),
    };
    final center = anchor + Offset(0, 5 * u * (1 - t));
    final scale = lower || beside || week ? .71 : 1.0;
    final muted = w < 310 || h > w * .80;
    if (!muted) {
      glow(center, 46 * u);
      for (var i = 0; i < 17; i++) {
        final pos = Offset(
            w * (.49 + (i * 37 % 49) / 100), h * (.05 + (i * 29 % 62) / 100));
        final r = (.82 + .4 * math.sin(i + clock.value * math.pi * 4)) * u;
        dot(pos, r, 0x77ceeeff);
        if (i % 5 == 1) {
          canvas.drawLine(pos - Offset(0, r * 3), pos + Offset(0, r * 3), ink);
          canvas.drawLine(pos - Offset(r * 2, 0), pos + Offset(r * 2, 0), ink);
        }
      }
      if (scene == CardScene.alpine || coast) {
        for (var i = 0; i < 3; i++) {
          final x = w * (.52 + t * .15) + i * 11 * u,
              y = h * .28 + (i.isEven ? 5 : -2) * u;
          final wing = (2 + math.sin(clock.value * math.pi * 8 + i) * 1.9) * u;
          canvas.drawPath(
              Path()
                ..moveTo(x - 4 * u, y - wing)
                ..quadraticBezierTo(x - u, y - wing, x, y)
                ..quadraticBezierTo(x + u, y - wing, x + 4 * u, y - wing),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = u
                ..color = const Color(0xb3d2f9ff));
        }
      }
      if (orbit) {
        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.rotate(-.32);
        canvas.scale(scale);
        for (var i = 1; i <= 3; i++) {
          final a = (i * 14 + 12) * u, b = a * .42;
          canvas.drawOval(
              Rect.fromCenter(center: Offset.zero, width: a * 2, height: b * 2),
              Paint()
                ..style = PaintingStyle.stroke
                ..color = const Color(0x55b8dfff));
          final angle = i * 2.4 + t * 3 / i;
          dot(Offset(a * math.cos(angle), b * math.sin(angle)), (i + 1) * u,
              0xff85f6ec);
        }
        canvas.restore();
      }
      if (flight) {
        final path = Path()
          ..moveTo(
              center.dx -
                  (beside
                          ? 57
                          : lower
                              ? 45
                              : 87) *
                      u,
              center.dy + 24 * u)
          ..cubicTo(center.dx - 40 * u, center.dy - 8 * u, center.dx - 18 * u,
              center.dy + 43 * u, center.dx, center.dy);
        final metric = path.computeMetrics().first;
        final distance = metric.length * (.12 + .88 * t);
        for (double d = 0; d < distance; d += 9 * u) {
          canvas.drawPath(
              metric.extractPath(d, math.min(distance, d + 4 * u)),
              Paint()
                ..style = PaintingStyle.stroke
                ..color = const Color(0x99bdfaf5));
        }
        final tip = metric.getTangentForOffset(distance)!;
        canvas.save();
        canvas.translate(tip.position.dx, tip.position.dy);
        canvas.rotate(tip.angle);
        canvas.scale(u * scale);
        shape(
            Path()
              ..moveTo(12, 0)
              ..lineTo(-15, -11)
              ..lineTo(-9, 0)
              ..lineTo(-15, 11)
              ..close(),
            0xff99ebe4);
        shape(
            Path()
              ..moveTo(12, 0)
              ..lineTo(-15, -11)
              ..lineTo(-9, 0)
              ..close(),
            0xffecffff);
        canvas.restore();
      } else {
        dot(center, (orbit ? 9 : 12) * u * scale, 0xffc0f5ee);
        if (!orbit) {
          dot(center + const Offset(4, -4) * u * scale, 11 * u * scale,
              0xff435a98);
        }
      }
    }
    // Each ridge moves a different distance, fading into the text side.
    for (var i = 0; i < 2; i++) {
      final y = h - (i == 0 ? 22 : 11) * u;
      final shift = (1 - t) * (i == 0 ? 9 : 20) * u;
      final ridge = Path()..moveTo(0, h);
      for (var j = 0; j <= 12; j++) {
        final x = w * j / 11 - shift;
        ridge.lineTo(x, y - (j > 6 ? (j * 17 + i * 9) % 29 : 0) * u);
      }
      ridge.lineTo(w, h);
      canvas.drawPath(
          ridge,
          Paint()
            ..shader = LinearGradient(colors: [
              const Color(0x00172958),
              Color(i == 0 ? 0x607b8adf : 0xbb182f65)
            ], stops: const [
              .32,
              1
            ]).createShader(Offset.zero & size));
    }
    if (scene == CardScene.campus) {
      for (var i = 0; i < 9; i++) {
        final x = w - (i + 1) * 14 * u, y = h - (14 + (i * 13) % 25) * u;
        canvas.drawRect(Rect.fromLTRB(x, y, x + 15 * u, h),
            ink..color = const Color(0xaa142657));
        for (var j = 0; j < 3; j++) {
          dot(Offset(x + (3 + j * 4) * u, y + 5 * u), u,
              week ? 0x44ffe5a1 : 0x99ffe5a1);
        }
      }
    } else if (coast) {
      canvas.drawRect(Rect.fromLTWH(0, h - 14 * u, w, 14 * u),
          ink..color = const Color(0x333cbae4));
      for (var i = 0; i < 4; i++) {
        final x = center.dx + math.sin(t * 6 + i) * 4 * u;
        canvas.drawLine(
            Offset(x - (12 - i * 2) * u, h - (12 - i * 3) * u),
            Offset(x + (12 - i * 2) * u, h - (12 - i * 3) * u),
            ink..color = const Color(0x8866eee9));
      }
    } else if (scene == CardScene.alpine) {
      for (var i = 0; i < 8; i++) {
        final x = w - i * 10 * u;
        final top = h - (12 + (i * 19) % 24) * u;
        shape(
            Path()
              ..moveTo(x, top)
              ..lineTo(x - 8 * u, h)
              ..lineTo(x + 8 * u, h)
              ..close(),
            0xaa122959);
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.placement != placement || old.scene != scene || old.clock != clock;
}
