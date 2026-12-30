import 'dart:math' as math;
import 'package:flutter/material.dart';

enum CardScene {
  alpine,
  coast,
  flight,
  campus,
  orbit,
  beacon,
  cloudSync,
  summit,
}

enum SkyPlacement { standard, besideProgress, belowGoal, week }

/// Keeps the artwork outside the layout, hit-testing and semantics trees.
class SceneCard extends StatelessWidget {
  const SceneCard({
    super.key,
    required this.scene,
    this.placement = SkyPlacement.standard,
    required this.decoration,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.margin,
    this.width,
  });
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
    child: Stack(
      children: [
        Positioned.fill(
          child: CardSky(scene: scene, placement: placement),
        ),
        Padding(
          padding: padding,
          child: child is InkWell
              ? Material(type: MaterialType.transparency, child: child)
              : child,
        ),
      ],
    ),
  );
}

class CardSky extends StatefulWidget {
  const CardSky({
    super.key,
    required this.scene,
    this.placement = SkyPlacement.standard,
  });
  final CardScene scene;
  final SkyPlacement placement;
  @override
  State<CardSky> createState() => _CardSkyState();
}

class _CardSkyState extends State<CardSky> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  );
  bool? _play;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final play =
        !MediaQuery.disableAnimationsOf(context) &&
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
        painter: _SkyPainter(widget.scene, widget.placement, _clock),
      ),
    ),
  );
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
          ..shader = const RadialGradient(
            colors: [Color(0x7744eadd), Color(0x3465bbff), Color(0x0065bbff)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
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
          w * (.49 + (i * 37 % 49) / 100),
          h * (.05 + (i * 29 % 62) / 100),
        );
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
              ..color = const Color(0xb3d2f9ff),
          );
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
              ..color = const Color(0x55b8dfff),
          );
          final angle = i * 2.4 + t * 3 / i;
          dot(
            Offset(a * math.cos(angle), b * math.sin(angle)),
            (i + 1) * u,
            0xff85f6ec,
          );
        }
        canvas.restore();
      }
      if (flight) {
        final flightT = Curves.easeOutCubic.transform(clock.value);
        final span =
            (beside
                ? 58
                : lower
                ? 48
                : 88) *
            u;
        // Smooth, natural upward glide with a gentle dip (no steep nose-dive).
        final path = Path()
          ..moveTo(anchor.dx - span, anchor.dy + 22 * u)
          ..cubicTo(
            anchor.dx - span * 0.65,
            anchor.dy + 2 * u,
            anchor.dx - span * 0.28,
            anchor.dy + 16 * u,
            anchor.dx,
            anchor.dy,
          );
        final metric = path.computeMetrics().first;
        final totalLen = metric.length;
        final distance = totalLen * flightT;

        // Progressive dashed trail that fades out toward the tail.
        final dashPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.4 * u;
        final step = 8.5 * u;
        final dashLen = 4.2 * u;
        final trailStart = math.max(0.0, distance - totalLen * 0.82);
        for (double d = trailStart; d < distance - 6 * u; d += step) {
          final segProgress =
              ((d - trailStart) / math.max(1.0, distance - trailStart)).clamp(
                0.0,
                1.0,
              );
          dashPaint.color = const Color(
            0xffbdfaf5,
          ).withValues(alpha: 0.14 + 0.56 * segProgress);
          canvas.drawPath(
            metric.extractPath(d, math.min(distance - 5 * u, d + dashLen)),
            dashPaint,
          );
        }

        final tip = metric.getTangentForOffset(distance);
        if (tip != null) {
          // Subtle soft entrance scale while settling into full size.
          final planeScale = u * scale * (0.86 + 0.14 * flightT);
          canvas.save();
          canvas.translate(tip.position.dx, tip.position.dy);
          canvas.rotate(tip.angle);
          canvas.scale(planeScale);

          // Lower shadowed wing
          shape(
            Path()
              ..moveTo(13, 0)
              ..lineTo(-14, 10)
              ..lineTo(-8, 1.5)
              ..close(),
            0xff7edbd3,
          );
          // Center fold shadow
          shape(
            Path()
              ..moveTo(13, 0)
              ..lineTo(-8, 1.5)
              ..lineTo(-10, 0)
              ..close(),
            0xff5ebcb5,
          );
          // Upper lit wing
          shape(
            Path()
              ..moveTo(13, 0)
              ..lineTo(-14, -10)
              ..lineTo(-10, 0)
              ..close(),
            0xffecffff,
          );
          canvas.restore();
        }
      } else {
        final moonRadius = (orbit ? 9 : 12) * u * scale;
        if (orbit) {
          // Subtle 3D-shaded planet sphere inside the tilted orbit rings.
          final planetRect = Rect.fromCircle(
            center: center,
            radius: moonRadius,
          );
          canvas.drawCircle(
            center,
            moonRadius,
            Paint()
              ..shader = const RadialGradient(
                center: Alignment(-0.35, -0.35),
                radius: 0.95,
                colors: [
                  Color(0xffe6fffb),
                  Color(0xff9deee3),
                  Color(0xff3e7fa6),
                ],
                stops: [0.0, 0.55, 1.0],
              ).createShader(planetRect),
          );
        } else if (scene == CardScene.cloudSync) {
          // Soft layered clouds + upward floating sync dots.
          void puff(Offset o, double s, int color) {
            canvas.save();
            canvas.translate(o.dx, o.dy);
            canvas.scale(s * u * scale);
            shape(
              Path()
                ..moveTo(-22, 6)
                ..quadraticBezierTo(-22, -6, -10, -7)
                ..cubicTo(-8, -19, 8, -20, 12, -8)
                ..quadraticBezierTo(23, -8, 22, 6)
                ..close(),
              color,
            );
            canvas.restore();
          }

          puff(center + Offset(-12 * u, 6 * u), 0.78, 0x30bfe9ff);
          puff(center + Offset(8 * u, 4 * u), 1.05, 0x60d8f8ff);
          for (var i = 0; i < 4; i++) {
            final lift = ((t * 1.4 + i * 0.25) % 1.0);
            final px = center.dx + (i - 1.5) * 9 * u;
            final py = center.dy + 10 * u - lift * 28 * u;
            final alpha = math.sin(lift * math.pi).clamp(0.0, 1.0);
            canvas.drawCircle(
              Offset(px, py),
              (1.3 + (i.isEven ? 0.5 : 0.0)) * u,
              Paint()
                ..color = const Color(
                  0xffb8fff3,
                ).withValues(alpha: alpha * 0.75),
            );
          }
        } else if (scene == CardScene.beacon || scene == CardScene.summit) {
          // Real crescent cutout shared for clean nocturnal balance.
          final outer = Path()
            ..addOval(
              Rect.fromCircle(center: center, radius: moonRadius * 0.9),
            );
          final cutout = Path()
            ..addOval(
              Rect.fromCircle(
                center: center + const Offset(4, -3) * u * scale,
                radius: moonRadius * 0.78,
              ),
            );
          shape(outer, 0x16d9f5ff);
          shape(
            Path.combine(PathOperation.difference, outer, cutout),
            0xffd8faf6,
          );
        } else {
          // Real crescent cutout so it blends cleanly over any card background color.
          final outer = Path()
            ..addOval(Rect.fromCircle(center: center, radius: moonRadius));
          final cutout = Path()
            ..addOval(
              Rect.fromCircle(
                center: center + const Offset(4.5, -3.5) * u * scale,
                radius: moonRadius * 0.88,
              ),
            );
          shape(outer, 0x18d9f5ff);
          shape(
            Path.combine(PathOperation.difference, outer, cutout),
            0xffd8faf6,
          );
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
          ..shader = LinearGradient(
            colors: [
              const Color(0x00172958),
              Color(i == 0 ? 0x607b8adf : 0xbb182f65),
            ],
            stops: const [.32, 1],
          ).createShader(Offset.zero & size),
      );
    }
    if (scene == CardScene.campus) {
      for (var i = 0; i < 9; i++) {
        final x = w - (i + 1) * 14 * u, y = h - (14 + (i * 13) % 25) * u;
        canvas.drawRect(
          Rect.fromLTRB(x, y, x + 15 * u, h),
          ink..color = const Color(0xaa142657),
        );
        for (var j = 0; j < 3; j++) {
          final twinkle =
              0.45 +
              0.55 *
                  (0.5 +
                      0.5 *
                          math.sin(
                            clock.value * math.pi * 6 + i * 1.7 + j * 2.3,
                          ));
          final baseAlpha = week ? 0.35 : 0.72;
          canvas.drawCircle(
            Offset(x + (3 + j * 4) * u, y + 5 * u),
            u,
            Paint()
              ..color = const Color(
                0xffffe5a1,
              ).withValues(alpha: baseAlpha * twinkle),
          );
        }
      }
    } else if (coast) {
      canvas.drawRect(
        Rect.fromLTWH(0, h - 14 * u, w, 14 * u),
        ink..color = const Color(0x333cbae4),
      );
      // Shimmering moonlight reflection aligned directly under the moon anchor.
      for (var i = 0; i < 5; i++) {
        final drift = math.sin(t * 7 + i * 1.4) * 2.5 * u;
        final halfW = (13 - i * 1.9) * u;
        final ry = h - (12 - i * 2.4) * u;
        final alpha = 0.72 - i * 0.11;
        canvas.drawLine(
          Offset(anchor.dx + drift - halfW, ry),
          Offset(anchor.dx + drift + halfW, ry),
          Paint()
            ..strokeWidth = 1.2 * u
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xff9cf5ee).withValues(alpha: alpha),
        );
      }
    } else if (scene == CardScene.beacon) {
      // Gentle coastal lighthouse with sweeping moonlight beam.
      final bx = w - 26 * u;
      final base = h - 6 * u;
      final topY = h - 42 * u;
      final sweep = math.sin(clock.value * math.pi * 2) * 0.14;
      canvas.save();
      canvas.translate(bx, topY + 3 * u);
      canvas.rotate(-0.18 + sweep);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-82 * u, -14 * u)
          ..lineTo(-82 * u, 14 * u)
          ..close(),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.centerRight,
            end: Alignment.centerLeft,
            colors: [Color(0x55fff3b8), Color(0x1afff3b8), Color(0x00fff3b8)],
          ).createShader(Rect.fromLTWH(-82 * u, -14 * u, 82 * u, 28 * u)),
      );
      canvas.restore();
      shape(
        Path()
          ..moveTo(bx - 6 * u, base)
          ..lineTo(bx - 3.5 * u, topY + 4 * u)
          ..lineTo(bx + 3.5 * u, topY + 4 * u)
          ..lineTo(bx + 6 * u, base)
          ..close(),
        0xcc10224d,
      );
      shape(
        Path()
          ..moveTo(bx - 4.5 * u, topY + 4 * u)
          ..lineTo(bx, topY - 2 * u)
          ..lineTo(bx + 4.5 * u, topY + 4 * u)
          ..close(),
        0xdd183068,
      );
      dot(Offset(bx, topY + 3 * u), 2.3 * u, 0xfffff4bd);
      canvas.drawRect(
        Rect.fromLTWH(0, h - 7 * u, w, 7 * u),
        ink..color = const Color(0x443cbae4),
      );
    } else if (scene == CardScene.summit) {
      // Crisp stepped peaks with a subtle dotted trail climbing toward the top.
      for (var i = 0; i < 4; i++) {
        final px = w - (18 + i * 26) * u;
        final top = h - (22 + (i % 2 == 0 ? 18 : 6)) * u;
        shape(
          Path()
            ..moveTo(px - 22 * u, h)
            ..lineTo(px, top)
            ..lineTo(px + 22 * u, h)
            ..close(),
          i.isEven ? 0xbb142856 : 0x88243d78,
        );
      }
      final trail = Path()
        ..moveTo(w - 92 * u, h - 6 * u)
        ..quadraticBezierTo(w - 60 * u, h - 18 * u, w - 18 * u, h - 38 * u);
      final tm = trail.computeMetrics().first;
      final tDist = tm.length * Curves.easeOutCubic.transform(clock.value);
      for (double d = 0; d < tDist; d += 7 * u) {
        canvas.drawPath(
          tm.extractPath(d, math.min(tDist, d + 3 * u)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2 * u
            ..strokeCap = StrokeCap.round
            ..color = const Color(0x999ef5ea),
        );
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
          0xaa122959,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.placement != placement || old.scene != scene || old.clock != clock;
}
