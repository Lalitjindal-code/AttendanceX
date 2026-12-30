import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_durations.dart';

class HeaderIllustration extends StatefulWidget {
  const HeaderIllustration({super.key, this.hour, this.replay = 0});
  final int? hour;
  final int replay;
  @override
  State<HeaderIllustration> createState() => _SkyState();
}

class _SkyState extends State<HeaderIllustration>
    with SingleTickerProviderStateMixin {
  late final clock =
      AnimationController(vsync: this, duration: AppDurations.skyEntrance);
  bool? _shouldPlay;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final play = !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (_shouldPlay != play) {
      _shouldPlay = play;
      if (play) {
        clock.forward(from: clock.value >= 1 ? 0 : clock.value);
      } else {
        clock.stop();
        if (MediaQuery.disableAnimationsOf(context)) {
          clock.value = 1;
        }
      }
    }
  }

  @override
  void didUpdateWidget(HeaderIllustration oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.replay != widget.replay && _shouldPlay == true) {
      clock.forward(from: 0);
    }
  }

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(
          size: const Size(400, 210),
          painter: _AlpineLake(clock, widget.hour ?? DateTime.now().hour)));
}

class _AlpineLake extends CustomPainter {
  _AlpineLake(this.clock, this.hour) : super(repaint: clock);
  final Animation<double> clock;
  final int hour;
  @override
  bool shouldRepaint(_AlpineLake old) => old.hour != hour || old.clock != clock;
  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final night = hour < 6 || hour >= 19;
    final twilight = hour == 6 || hour >= 17 && hour < 19;
    final t = clock.value;
    final phase = 2 * math.pi * t;
    const sky = Rect.fromLTWH(0, 0, 400, 210);
    c.save();
    c.scale(size.width / 400, size.height / 210);
    final p = Paint();
    void fill(Path path, int color) {
      c.drawPath(path, p..color = Color(color));
    }

    void gradient(Rect rect, List<int> colors) {
      c.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: colors.map(Color.new).toList())
                .createShader(rect));
    }

    gradient(
        sky,
        night
            ? [0xff0b123e, 0xff454cac, 0xffbb99de]
            : twilight
                ? [0xff493c97, 0xfff18491, 0xffffd896]
                : [0xff1161b7, 0xff67c7f3, 0xffffefba]);
    if (night) {
      for (int i = 0; i < 58; i++) {
        final alpha = .52 + .34 * math.sin(phase * 3 + i * 9);
        c.drawCircle(
            Offset((i * 137 % 400).toDouble(), (i * i * 7 % 105).toDouble()),
            i % 6 == 0 ? 1.1 : .62,
            p..color = Colors.white.withValues(alpha: alpha));
      }
      final fly = (t - .19) / .14;
      if (fly > 0 && fly < 1) {
        final eased = Curves.easeOutCubic.transform(fly);
        final end = Offset(285 - eased * 112, 10 + eased * 58);
        final tail = end + const Offset(48, -25);
        final alpha = math.sin(fly * math.pi).clamp(0.0, 1.0);
        c.drawLine(
            tail,
            end,
            Paint()
              ..strokeWidth = 1.6
              ..strokeCap = StrokeCap.round
              ..shader = LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: [
                    Colors.transparent,
                    Colors.white.withValues(alpha: alpha * 0.85),
                  ]).createShader(
                Rect.fromPoints(tail, end),
                textDirection: TextDirection.ltr,
              ));
        c.drawCircle(
          end,
          1.7,
          Paint()..color = const Color(0xffe8f8ff).withValues(alpha: alpha),
        );
      }
    }
    // Keep the celestial disc circular even on a tall, text-scaled header.
    c.save();
    c.translate(301, 74);
    c.scale(1, size.width / 400 * 210 / size.height);
    if (night) {
      // Tighter, softer halo so the crescent cutout stays crisp and doesn't wash out.
      final halo = Rect.fromCircle(
          center: Offset.zero, radius: 46 + 2 * math.sin(phase));
      c.drawOval(
          halo,
          Paint()
            ..shader = const RadialGradient(
              colors: [
                Color(0x4db8dfff),
                Color(0x1f8fbaff),
                Color(0x008fbaff),
              ],
              stops: [0.0, 0.55, 1.0],
            ).createShader(halo));

      final outerDisc = Path()
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: 22));
      final cutout = Path()
        ..addOval(Rect.fromCircle(center: const Offset(9, -7), radius: 19.5));
      final crescent =
          Path.combine(PathOperation.difference, outerDisc, cutout);

      // Subtle cool earthshine inside the dark side for a realistic lunar disc.
      fill(outerDisc, 0x16d9ecff);
      fill(crescent, 0xfff4f9ff);
    } else {
      final halo = Rect.fromCircle(
          center: Offset.zero, radius: 68 + 3 * math.sin(phase));
      c.drawOval(
          halo,
          Paint()
            ..shader = const RadialGradient(colors: [
              Color(0xaaffea9e),
              Colors.transparent,
            ]).createShader(halo));
      final disc = Path()
        ..addOval(Rect.fromCircle(center: Offset.zero, radius: 24));
      fill(disc, 0xfffff6c8);
    }
    c.restore();
    void cloud(double x, double y, double k) {
      c.save();
      c.translate(x, y);
      c.scale(k);
      fill(
          Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(7, -5, 22, -5)
            ..cubicTo(27, -16, 40, -14, 46, -11)
            ..cubicTo(58, -33, 83, -25, 89, -11)
            ..quadraticBezierTo(108, -12, 111, -5)
            ..lineTo(139, 0)
            ..close(),
          night ? 0x336fa3ff : 0x99fff3e0);
      fill(
          Path()
            ..moveTo(8, 4)
            ..lineTo(113, 3)
            ..lineTo(47, 7)
            ..close(),
          0x33ffffff);
      c.restore();
    }

    cloud(135 + 20 * t, 63, .65);
    cloud(316 - 23 * t, 99, .94);
    cloud(169 - 29 * t, 114, .85);
    // Each bird banks on a separate arc. The flock settles in view.
    for (int i = 0; i < 5; i++) {
      final x = 227 + i * 14 - 49 * t;
      final y = 84 + (i - 2).abs() * 7 + 5 * math.sin(phase + i * .6);
      final wing = 3.2 * math.cos(8 * phase + i) * math.pow(1 - t, 0.5) - 1.6;
      c.save();
      c.translate(x, y);
      c.scale(i == 2 ? 1 : .7);
      c.drawPath(
          Path()
            ..moveTo(-6, wing)
            ..quadraticBezierTo(-2, wing - 1, 0, 1)
            ..quadraticBezierTo(2, wing - 2, 6, wing - .8),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round
            ..color = const Color(0xff132450));
      c.restore();
    }
    fill(
        Path()
          ..moveTo(0, 90)
          ..lineTo(110, 128)
          ..lineTo(159, 100)
          ..lineTo(207, 135)
          ..lineTo(246, 112)
          ..lineTo(278, 132)
          ..lineTo(323, 108)
          ..lineTo(349, 118)
          ..lineTo(400, 80)
          ..lineTo(400, 170)
          ..lineTo(0, 170),
        night
            ? 0xff6563ad
            : twilight
                ? 0xffaf6791
                : 0xff659ac2);
    fill(
        Path()
          ..moveTo(94, 164)
          ..lineTo(180, 128)
          ..lineTo(205, 138)
          ..lineTo(254, 98)
          ..lineTo(278, 121)
          ..lineTo(290, 124)
          ..lineTo(305, 140)
          ..lineTo(355, 90)
          ..lineTo(400, 132)
          ..lineTo(400, 170),
        night
            ? 0xff333978
            : twilight
                ? 0xff52487b
                : 0xff26669a);
    fill(
        Path()
          ..moveTo(254, 98)
          ..lineTo(278, 121)
          ..lineTo(290, 124)
          ..lineTo(323, 157)
          ..lineTo(277, 144)
          ..lineTo(264, 122)
          ..close()
          ..moveTo(355, 90)
          ..lineTo(400, 132)
          ..lineTo(400, 165)
          ..lineTo(366, 130)
          ..close(),
        night ? 0xff202656 : 0xff173966);
    fill(
        Path()
          ..moveTo(222, 124)
          ..lineTo(254, 98)
          ..lineTo(278, 121)
          ..lineTo(259, 111)
          ..lineTo(252, 117)
          ..lineTo(249, 112)
          ..lineTo(238, 122)
          ..lineTo(240, 116)
          ..close()
          ..moveTo(322, 123)
          ..lineTo(355, 90)
          ..lineTo(382, 115)
          ..lineTo(358, 102)
          ..lineTo(353, 110)
          ..lineTo(349, 106)
          ..lineTo(337, 120)
          ..lineTo(338, 113)
          ..close(),
        night
            ? 0xffa6b9ff
            : twilight
                ? 0xffffcab0
                : 0xffe5f7ff);
    gradient(
        const Rect.fromLTWH(0, 158, 400, 52),
        night
            ? [0xff8488db, 0xff192f67]
            : twilight
                ? [0xffffb496, 0xff51549b]
                : [0xff90e3ed, 0xff116998]);
    for (int i = 0; i < 17; i++) {
      final x = 301 + math.sin(i * 18 + phase * 2) * 8;
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(
                  center: Offset(x, 160 + i * 2.8),
                  width: 4 + (i * 17 % 27).toDouble(),
                  height: 1.2),
              const Radius.circular(1)),
          p..color = Color(night ? 0x70e2faff : 0x99ffefcb));
    }
    fill(
        Path()
          ..moveTo(0, 84)
          ..quadraticBezierTo(161, 107, 269, 166)
          ..lineTo(0, 179)
          ..close()
          ..moveTo(400, 121)
          ..lineTo(314, 165)
          ..lineTo(400, 168),
        0xff19365b);
    for (int side in [-1, 1]) {
      final path = Path();
      for (int i = 0; i < 31; i++) {
        final x = side == 1 ? 398 - i * 3.0 : 70 + i * 6.5;
        final y = side == 1 ? 156 + i * 1.8 : 143 + i * 2.2;
        final h = (32 - i) * (.55 + (i * 13 % 17) * .075);
        path
          ..moveTo(x, y - h)
          ..lineTo(x + h * .12, y - h * .57)
          ..lineTo(x + h * .065, y - h * .61)
          ..lineTo(x + h * .18, y - h * .28)
          ..lineTo(x + h * .10, y - h * .33)
          ..lineTo(x + h * .23, y)
          ..lineTo(x - h * .23, y)
          ..lineTo(x - h * .10, y - h * .33)
          ..lineTo(x - h * .18, y - h * .28)
          ..lineTo(x - h * .065, y - h * .61)
          ..lineTo(x - h * .12, y - h * .57)
          ..close();
      }
      fill(path, 0xff091d39);
    }
    fill(
        Path()
          ..moveTo(0, 115)
          ..lineTo(70, 138)
          ..lineTo(277, 210)
          ..lineTo(0, 210)
          ..close()
          ..moveTo(400, 152)
          ..lineTo(300, 210)
          ..lineTo(400, 210),
        0xff091d39);
    c.drawRect(
        sky,
        Paint()
          ..shader = const LinearGradient(
              colors: [Color(0xe7081632), Color(0x99071938), Color(0x00071938)],
              stops: [0, .33, .72]).createShader(sky));
    c.restore();
  }
}
