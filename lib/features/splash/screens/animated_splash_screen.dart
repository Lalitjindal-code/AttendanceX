import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/config/app_config.dart';

/// Keep the destination mounted under the animation so it can prepare its first frame.
class AnimatedSplashScreen extends StatefulWidget {
  const AnimatedSplashScreen({
    super.key,
    required this.child,
    required this.onAnimationComplete,
    this.ready = true,
    this.brightness,
    this.amoled = true,
    this.playbackRate = AnimatedSplashScreen.defaultPlaybackRate,
  });
  final Widget child;
  final VoidCallback onAnimationComplete;
  final bool ready;
  final Brightness? brightness;
  final bool amoled;
  final double playbackRate;
  static const timelineMs = 2000;
  // Default returning-launch rate; first launch overrides via LaunchHost.
  static const defaultPlaybackRate = 0.6;
  static const duration = Duration(
    milliseconds: timelineMs ~/ defaultPlaybackRate,
  );
  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen>
    with SingleTickerProviderStateMixin {
  static const handoff = 1750 / AnimatedSplashScreen.timelineMs;
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: (AnimatedSplashScreen.timelineMs / widget.playbackRate)
          .round(),
    ),
    animationBehavior: AnimationBehavior.preserve,
  )..addListener(_tick);
  bool _started = false,
      _reduced = false,
      _tapped = false,
      _finished = false,
      _waiting = false;

  void _tick() {
    if (!_waiting && !widget.ready && _clock.value >= handoff) {
      _waiting = true;
      _clock.value = handoff;
      return;
    }
    if (!_tapped && _clock.value >= 1150 / AnimatedSplashScreen.timelineMs) {
      _tapped = true;
      final state = WidgetsBinding.instance.lifecycleState;
      if (!_reduced && (state == null || state == AppLifecycleState.resumed)) {
        HapticFeedback.lightImpact();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_finished) return;
    final wasReduced = _reduced;
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_started && (wasReduced || !_reduced)) return;
    if (_reduced) {
      _started = true;
      _clock.value = handoff;
      _waiting = true;
      _exitIfReady();
    } else if (!_started) {
      _started = true;
      _play();
    }
  }

  void _play() {
    _clock.forward().then((_) {
      if (mounted && !_waiting && widget.ready) _finish();
    });
  }

  @override
  void didUpdateWidget(AnimatedSplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready != oldWidget.ready) _exitIfReady();
  }

  void _exitIfReady() {
    if (!_waiting || !widget.ready || _finished) return;
    _waiting = false;
    if (_reduced) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _finish();
      });
    } else {
      _play();
    }
  }

  void _finish() {
    if (_finished) return;
    setState(() => _finished = true);
    widget.onAnimationComplete();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark =
        (widget.brightness ?? MediaQuery.platformBrightnessOf(context)) ==
        Brightness.dark;
    return Stack(
      alignment: Alignment.topLeft,
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: !_finished,
          child: IgnorePointer(ignoring: !_finished, child: widget.child),
        ),
        if (!_finished)
          FadeTransition(
            opacity: _clock.drive(
              Tween(begin: 1.0, end: 0.0).chain(
                CurveTween(
                  curve: const Interval(handoff, 1, curve: Curves.easeInOut),
                ),
              ),
            ),
            child: SplashArtwork(
              clock: _clock,
              dark: dark,
              amoled: widget.amoled,
            ),
          ),
      ],
    );
  }
}

class SplashArtwork extends StatelessWidget {
  const SplashArtwork({
    super.key,
    required this.dark,
    this.amoled = false,
    this.clock = const AlwaysStoppedAnimation(1.0),
  });
  final bool dark;
  final bool amoled;
  final Animation<double> clock;

  @override
  Widget build(BuildContext context) {
    final background = !dark
        ? Colors.white
        : amoled
        ? Colors.black
        : const Color(0xff0e1116);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
        label: 'Opening ${AppConfig.appName}',
        excludeSemantics: true,
        child: ColoredBox(
          color: background,
          child: SafeArea(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 320,
                  height: 330,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: AttendifyLogoPainter(clock, background),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 226,
                        left: 16,
                        right: 16,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Wordmark(clock: clock, dark: dark),
                            const SizedBox(height: 8),
                            _Tagline(clock: clock, dark: dark),
                          ],
                        ),
                      ),
                    ],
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

class _Tagline extends StatelessWidget {
  const _Tagline({required this.clock, required this.dark});
  final Animation<double> clock;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    const total = AnimatedSplashScreen.timelineMs;
    final reveal = clock.drive(
      CurveTween(
        curve: const Interval(
          1500 / total,
          1750 / total,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return FadeTransition(
      opacity: reveal,
      child: AnimatedBuilder(
        animation: reveal,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 8 * (1 - reveal.value)),
          child: child,
        ),
        child: Text(
          'Track smarter. Stay on target.',
          textAlign: TextAlign.center,
          style: TextStyle(
            inherit: false,
            fontFamily: 'PlusJakartaSans',
            fontSize: 13,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.2,
            color: dark
                ? Colors.white.withValues(alpha: 0.58)
                : const Color(0xff0f172a).withValues(alpha: 0.55),
          ),
        ),
      ),
    );
  }
}

/// Keep each glyph's width fixed so later letters never push earlier ones.
class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.clock, required this.dark});
  final Animation<double> clock;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    const name = AppConfig.appName;
    final style = TextStyle(
      inherit: false,
      fontFamily: 'PlusJakartaSans',
      fontSize: 34,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.2,
      color: dark ? Colors.white : const Color(0xff0f172a),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < name.length; i++) _letter(name[i], i, style),
        ],
      ),
    );
  }

  Widget _letter(String glyph, int index, TextStyle style) {
    final start = 1250 + 26 * index;
    const total = AnimatedSplashScreen.timelineMs;
    final reveal = clock.drive(
      CurveTween(
        curve: Interval(
          start / total,
          (start + 230) / total,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return FadeTransition(
      opacity: reveal,
      child: AnimatedBuilder(
        animation: reveal,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 14 * (1 - reveal.value)),
          child: child,
        ),
        child: Text(glyph, style: style),
      ),
    );
  }
}

double _phase(
  double ms,
  double start,
  double end, [
  Curve curve = Curves.linear,
]) => curve.transform(((ms - start) / (end - start)).clamp(0.0, 1.0));

/// One continuous stroke, sampled from elapsed time rather than frame count.
/// Coordinates are in logical pixels relative to the centre of the letter.
class CheckInMotion {
  const CheckInMotion(this.ms);
  final double ms;
  static const start = Offset(-96, 0);
  static const end = Offset(96, 0);
  static const badge = Offset(38.5, 37.25);
  static const docked = [
    Offset(24.5, 38),
    Offset(33.75, 47.5),
    Offset(52.25, 27.5),
  ];
  static const tick = [Offset(-53, 1), Offset(-16, 38), Offset(54, -36)];

  // Constant vertical acceleration through the throw. A short tangent arc
  // redirects the descending tip onto the horizontal line at contact.
  static Offset flight(double ms) {
    final t = _phase(ms, 0, 260);
    if (ms <= 260) return Offset(-4 - 98 * t, 100 - 409 * t + 294 * t * t);
    final u = _phase(ms, 260, 320);
    return Offset(
      -102 - 22.6 * u + 28.6 * u * u,
      (-15 + 11.31 * u) * (1 - u) * (1 - u),
    );
  }

  double get spread => _phase(ms, 320, 615, const Cubic(.25, .13, .53, 1));
  double get fold => _phase(ms, 725, 965, Curves.easeInOutCubic);
  double get dock => _phase(ms, 965, 1175, Curves.easeInOut);
  Offset get badgeCenter => badge * dock;
  // Sample a fixed pen trace in page space. Already-written ink never
  // stretches with the tip or changes randomly between frames.
  static double penY(double u) {
    if (u <= 0 || u >= 1) return 0;
    final bend = math.sin(math.pi * u);
    final sweep =
        6.1 * math.sin(3.3 * math.pi * u - .95) +
        2.9 * math.sin(6.5 * math.pi * u + .6);
    return bend * (sweep + 1.1 * math.sin(11 * math.pi * u)) +
        3.2 * math.sin(2 * math.pi * u);
  }

  static double pressure(double u) =>
      .5 +
      1.65 *
          math.pow(math.sin(math.pi * u), .6) *
          (1 + .43 * math.sin(5 * math.pi * u + .25));

  // A brief damped wave after the pen stops. Both ends remain pinned.
  double deflection(double u) {
    if (ms <= 615 || ms >= 850 || u <= 0 || u >= 1) return 0;
    final t = (ms - 615) / 235;
    return 5.0 *
        math.sin(math.pi * u) *
        math.sin(3 * math.pi * t) *
        (1 - t) *
        (1 - t);
  }

  Offset trace(double u) {
    final written = Offset(-96 + 192 * u, penY(u) + deflection(u));
    if (fold == 0) return written;
    final corner = u < .34
        ? Offset.lerp(tick[0], tick[1], u / .34)!
        : Offset.lerp(tick[1], tick[2], (u - .34) / (1 - .34))!;
    final finalPoint = u < .34
        ? Offset.lerp(docked[0], docked[1], u / .34)!
        : Offset.lerp(docked[1], docked[2], (u - .34) / (1 - .34))!;
    return Offset.lerp(Offset.lerp(written, corner, fold), finalPoint, dock)!;
  }

  Offset point(int i) => trace(const [0.0, .34, 1.0][i] * spread);
}

class AttendifyLogoPainter extends CustomPainter {
  AttendifyLogoPainter(this.clock, this.background) : super(repaint: clock);
  final Animation<double> clock;
  final Color background;
  bool get dark => background != Colors.white;
  static const _mint = Color(0xff2dd4bf);
  static const _sky = Color(0xff60a5fa);
  static const _center = CheckInMotion.badge;
  // Trace from behind the tick up to the crown, then down the left stem.
  static final _arch =
      (Path()
            ..moveTo(28, 12.5)
            ..lineTo(2.25, -48.25)
            ..quadraticBezierTo(0, -53, -2.25, -48.25)
            ..lineTo(-48.75, 50.75))
          .computeMetrics()
          .first;
  static final _bar =
      (Path()
            ..moveTo(25.5, 43.5)
            ..cubicTo(-18.75, 21.25, -28, 49.25, -48.25, 55))
          .computeMetrics()
          .first;
  static final _blue = ui.Gradient.linear(
    const Offset(0, -71),
    const Offset(-48, 71),
    const [Color(0xff3b82f6), Color(0xff3730a3)],
  );
  static final _teal = ui.Gradient.linear(
    const Offset(28, 8),
    const Offset(48, 67),
    const [_mint, Color(0xff0d9488)],
  );
  static final _navy = ui.Gradient.linear(
    const Offset(-42, 42),
    const Offset(-18, 53),
    const [Color(0xff10275e), Color(0xff1e3a8a)],
  );
  static final _thread = ui.Gradient.linear(
    CheckInMotion.start,
    CheckInMotion.end,
    const [_sky, Color(0xff6ee7ff), _mint],
    const [0, .5, 1],
  );
  static final _threadLight = ui.Gradient.linear(
    CheckInMotion.start,
    CheckInMotion.end,
    const [Color(0xff3730a3), Color(0xff2563eb), Color(0xff0d9488)],
    const [0, .5, 1],
  );
  static final _light = ui.Gradient.radial(
    Offset.zero,
    1,
    const [
      Colors.white,
      Color(0x70ffffff),
      Color(0x18ffffff),
      Color(0x00ffffff),
    ],
    const [0, .21, .63, 1],
  );

  // A small radial falloff avoids full-screen blur and offscreen saveLayers.
  void _halo(
    Canvas canvas,
    Offset at,
    double radius,
    Color color,
    double alpha,
  ) {
    if (alpha <= 0) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(radius);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = _light
        ..colorFilter = ColorFilter.mode(
          color.withValues(alpha: alpha),
          BlendMode.modulate,
        ),
    );
    canvas.restore();
  }

  static double badgeScale(double ms) {
    if (ms <= 975) return 0;
    if (ms >= 1300) return 1;
    if (ms <= 1175) return 1.15 * _phase(ms, 975, 1175, Curves.easeOutCubic);
    return 1.15 - .15 * _phase(ms, 1175, 1300, Curves.easeInOut);
  }

  void _throw(Canvas canvas, double ms) {
    final fade = 1 - _phase(ms, 320, 420);
    if (fade <= 0) return;
    final t = _phase(ms, 0, 310);
    final radius = 1.4 + 3.6 * t;
    final head = CheckInMotion.flight(ms);
    // Taper one ribbon along the previous 145 ms of the throw. Shared
    // edges avoid the bright seams of overlapping rounded line segments.
    const samples = 22;
    final length = math.min(ms, 145.0);
    if (length > 0) {
      final trail = Path();
      final back = <Offset>[];
      for (var i = 0; i <= samples; i++) {
        final u = i / samples;
        final time = ms - length * u;
        final pos = CheckInMotion.flight(time);
        final tangent =
            CheckInMotion.flight(time + 1) - CheckInMotion.flight(time - 1);
        final normal =
            Offset(-tangent.dy, tangent.dx) *
            (radius * .60 * (1 - u) / math.max(.001, tangent.distance));
        final edge = pos + normal;
        if (i == 0) {
          trail.moveTo(edge.dx, edge.dy);
        } else {
          trail.lineTo(edge.dx, edge.dy);
        }
        back.add(pos - normal);
      }
      for (final p in back.reversed) {
        trail.lineTo(p.dx, p.dy);
      }
      trail.close();
      final tail = CheckInMotion.flight(ms - length);
      final tint = dark ? const Color(0xff89d9ff) : const Color(0xff3b82f6);
      final pen = Paint()
        ..shader = ui.Gradient.linear(head, tail, [
          tint.withValues(alpha: .9 * fade),
          _sky.withValues(alpha: 0),
        ]);
      canvas.drawPath(trail, pen);
      canvas.drawPath(
        trail,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * 1.25
          ..strokeJoin = StrokeJoin.round
          ..shader = ui.Gradient.linear(head, tail, [
            _sky.withValues(alpha: .14 * fade),
            _sky.withValues(alpha: 0),
          ]),
      );
    }
    if (ms < 320) _spark(canvas, head, radius, _sky, 1);
  }

  void _spark(
    Canvas canvas,
    Offset point,
    double r,
    Color color,
    double intensity,
  ) {
    _halo(canvas, point, r * 6.5, color, (dark ? .82 : .38) * intensity);
    canvas.drawCircle(
      point,
      r,
      Paint()
        ..color = (dark ? Colors.white : color).withValues(alpha: intensity),
    );
  }

  // Include the exact 34% corner of the check. Only the moving tip needs
  // fresh samples while the pen is writing.
  static final _inkSamples = List.generate(101, (i) {
    final u = i / 100;
    return (
      u: u,
      ink: const CheckInMotion(615).trace(u),
      tick: const CheckInMotion(965).trace(u),
      width: CheckInMotion.pressure(u),
    );
  }, growable: false);
  void _string(Canvas canvas, CheckInMotion motion) {
    final ms = motion.ms;
    final a = motion.point(0), b = motion.point(1), c = motion.point(2);
    final path = Path()..moveTo(a.dx, a.dy);
    final ink = Path();
    final writing = motion.fold < 1;
    if (writing) {
      final limit = motion.spread;
      final lower = <Offset>[];
      final fold = motion.fold;
      for (var i = 0; i < _inkSamples.length; i++) {
        final sample = _inkSamples[i];
        final tip = sample.u >= limit;
        final pos = tip
            ? c
            : Offset.lerp(
                sample.ink + Offset(0, motion.deflection(sample.u)),
                sample.tick,
                fold,
              )!;
        final half =
            (tip ? CheckInMotion.pressure(limit) : sample.width) *
            .5 *
            (1 - fold);
        if (i == 0) {
          ink.moveTo(pos.dx, pos.dy - half);
        } else {
          ink.lineTo(pos.dx, pos.dy - half);
          path.lineTo(pos.dx, pos.dy);
        }
        lower.add(Offset(pos.dx, pos.dy + half));
        if (tip) break;
      }
      for (final pos in lower.reversed) {
        ink.lineTo(pos.dx, pos.dy);
      }
      ink.close();
    } else {
      path
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy);
    }
    final width = .65 + 8.10 * motion.fold;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final light = 1 - _phase(ms, 940, 1145);
    if (light > 0) {
      for (final w in [12.0, 5.0]) {
        pen
          ..strokeWidth = width + w
          ..color = _mint.withValues(alpha: light * (dark ? .095 : .055));
        canvas.drawPath(path, pen);
      }
    }
    // The travelling stroke turns white only where it enters the badge.
    // This keeps its ends readable against white at every intermediate frame.
    pen
      ..strokeWidth = width
      ..color = Colors.white;
    if (motion.dock < 1) {
      pen.shader = dark ? _thread : _threadLight;
      if (writing) canvas.drawPath(ink, Paint()..shader = pen.shader);
      canvas.drawPath(path, pen);
      final radius = 30.75 * badgeScale(ms);
      if (radius > 0) {
        canvas.save();
        canvas.clipPath(
          Path()..addOval(
            Rect.fromCircle(center: motion.badgeCenter, radius: radius),
          ),
        );
        canvas.drawPath(path, pen..shader = null);
        canvas.restore();
      }
    } else {
      canvas.drawPath(path, pen);
    }
    final dots = 1 - _phase(ms, 725, 850);
    if (dots > 0) {
      for (var i = 0; i < 5; i++) {
        final position = i / 4;
        final strength =
            dots *
            ((motion.spread - position + (i == 4 ? .06 : 0)) * 16).clamp(
              0.0,
              1.0,
            );
        if (strength == 0) continue;
        final anchor = motion.trace(position);
        canvas.drawCircle(
          anchor,
          1.95 * strength,
          Paint()..color = dark ? Colors.white : const Color(0xff2563eb),
        );
      }
    }
    if (ms < 685) {
      _spark(
        canvas,
        c,
        3.7,
        Color.lerp(_sky, _mint, motion.spread)!,
        1 - _phase(ms, 595, 685),
      );
    }
    if (ms > 605 && ms < 1145) {
      final u = _phase(ms, 605, 965, Curves.easeInOut);
      final intensity = _phase(ms, 605, 655) * light;
      final tip = motion.trace(u);
      final color = Color.lerp(_sky, _mint, u)!;
      final tail = Path();
      for (var i = 0; i <= 10; i++) {
        final p = motion.trace(math.max(0, u - .19 + .019 * i));
        if (i == 0) {
          tail.moveTo(p.dx, p.dy);
        } else {
          tail.lineTo(p.dx, p.dy);
        }
      }
      final from = motion.trace(math.max(0, u - .19));
      if ((tip - from).distance > 1) {
        canvas.drawPath(
          tail,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2 + motion.fold * 1.5
            ..shader = ui.Gradient.linear(from, tip, [
              color.withValues(alpha: 0),
              (dark ? Colors.white : _mint).withValues(alpha: intensity),
            ]),
        );
      }
      _spark(canvas, tip, 4.3, color, intensity);
    }
  }

  void _brand(Canvas canvas, double ms) {
    final arc = _phase(ms, 1025, 1300, Curves.easeOutCubic);
    final bridge = _phase(ms, 1090, 1320, Curves.easeOutCubic);
    final thickness = _phase(ms, 1010, 1300, Curves.easeInOut);
    final center = CheckInMotion(ms).badgeCenter;
    final pop = badgeScale(ms);
    final glow =
        _phase(ms, 960, 1165) * (1 - _phase(ms, 1180, 1750, Curves.easeOut));
    if (dark) {
      _halo(
        canvas,
        const Offset(-13, -5),
        117,
        const Color(0xff3166ff),
        .15 * arc + .32 * glow,
      );
      _halo(canvas, center, 84, _mint, .12 * pop + .35 * glow);
    }
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (bridge > 0) {
      pen
        ..shader = _navy
        ..strokeWidth = 32 * thickness;
      canvas.drawPath(_bar.extractPath(0, _bar.length * bridge), pen);
    }
    if (arc > 0) {
      pen
        ..shader = _blue
        ..strokeWidth = 3 + 37.75 * thickness;
      canvas.drawPath(_arch.extractPath(0, _arch.length * arc), pen);
      if (arc < 1 && thickness < .7) {
        final tip = _arch.getTangentForOffset(_arch.length * arc)!.position;
        _spark(canvas, tip, 4, _sky, 1 - thickness / .7);
      }
    }
    if (pop > 0) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(pop);
      canvas.translate(-_center.dx, -_center.dy);
      canvas.drawCircle(_center, 36.25, Paint()..color = background);
      canvas.drawCircle(_center, 30.75, Paint()..shader = _teal);
      canvas.restore();
    }
    if (ms >= 1150 && ms < 1750) {
      final pulse = _phase(ms, 1150, 1750, Curves.easeOut);
      canvas.drawCircle(
        center,
        30.75 * (1.15 + .45 * pulse),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _mint.withValues(alpha: .5 * (1 - pulse)),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ms = clock.value * AnimatedSplashScreen.timelineMs;
    final scale = math.min(size.width / 320, size.height / 330);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2 - 26 * scale);
    canvas.scale(scale);
    if (ms < 420) _throw(canvas, ms);
    if (ms > 960) _brand(canvas, ms);
    if (ms >= 320) _string(canvas, CheckInMotion(ms));
    canvas.restore();
  }

  @override
  bool shouldRepaint(AttendifyLogoPainter old) =>
      old.clock != clock || old.background != background;
}
