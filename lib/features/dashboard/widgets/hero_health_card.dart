import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_durations.dart';
import '../../../core/constants/app_radius.dart';
import '../../../core/enums/attendance_status.dart';
import '../models/dashboard_state.dart';

class HeroHealthCard extends StatelessWidget {
  const HeroHealthCard(
      {super.key,
      required this.state,
      required this.goal,
      required this.onDetails});
  final DashboardState state;
  final double goal;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final summary = state.overallSummary;
    final hasData = (summary?.effectiveTotal ?? 0) > 0;
    final value = summary?.attendancePercentage ?? 0;
    final safe = value >= goal;
    final dark = theme.brightness == Brightness.dark;
    final accent = !hasData
        ? c.primary
        : safe
            ? AppColors.statusInk(AttendanceStatus.present, theme.brightness)
            : AppColors.statusInk(AttendanceStatus.absent, theme.brightness);
    final accentTint = !hasData
        ? c.primaryContainer.withValues(alpha: dark ? 0.35 : 0.45)
        : safe
            ? AppColors.statusContainer(
                AttendanceStatus.present, theme.brightness)
            : AppColors.statusContainer(
                AttendanceStatus.absent, theme.brightness);
    final status = !hasData
        ? 'No records'
        : safe
            ? 'On target'
            : 'Below target';
    final target = goal.toStringAsFixed(goal % 1 == 0 ? 0 : 1);
    final message = hasData
        ? state.overallSuggestion?.message
        : 'Mark your first class to see your attendance.';
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppDurations.attendance;
    final radius = BorderRadius.circular(AppRadius.largeCard);
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
            color: theme.cardTheme.color,
            shape: RoundedRectangleBorder(
                borderRadius: radius,
                side:
                    BorderSide(color: c.outlineVariant.withValues(alpha: .6))),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onDetails,
                child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text('Overall attendance',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.w700))),
                            Icon(Icons.north_east_rounded,
                                size: 19, color: c.onSurfaceVariant)
                          ]),
                          const SizedBox(height: 12),
                          TweenAnimationBuilder<double>(
                              duration: duration,
                              curve: Curves.easeOutCubic,
                              tween: Tween(begin: 0, end: value),
                              builder: (context, v, _) {
                                final info = Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                              hasData
                                                  ? '${v.toStringAsFixed(1)}%'
                                                  : '—',
                                              style: theme
                                                  .textTheme.displayMedium
                                                  ?.copyWith(
                                                      fontSize: 38,
                                                      letterSpacing: -1.4,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: c.onSurface,
                                                      fontFeatures: const [
                                                    FontFeature.tabularFigures()
                                                  ]))),
                                      const SizedBox(height: 6),
                                      Wrap(
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 9,
                                                        vertical: 3),
                                                decoration: BoxDecoration(
                                                    color: accentTint,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999)),
                                                child: Text(status,
                                                    style: theme
                                                        .textTheme.labelSmall
                                                        ?.copyWith(
                                                            color: accent,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700))),
                                            Text('Goal $target%',
                                                style: theme
                                                    .textTheme.labelMedium
                                                    ?.copyWith(
                                                        color:
                                                            c.onSurfaceVariant))
                                          ])
                                    ]);
                                final ring = CustomPaint(
                                    painter: _Gauge(
                                        value: v / 100,
                                        goal: goal / 100,
                                        accent: accent,
                                        track: c.surfaceContainerHighest,
                                        ink: c.onSurface),
                                    child: SizedBox.square(
                                        dimension: 92,
                                        child: Center(
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.all(14),
                                                child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    child: Column(children: [
                                                      Text(
                                                          '${summary?.effectivePresent ?? 0}/${summary?.effectiveTotal ?? 0}',
                                                          style: theme.textTheme
                                                              .titleMedium
                                                              ?.copyWith(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800)),
                                                      Text('Attended',
                                                          style: theme.textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                  color: c
                                                                      .onSurfaceVariant))
                                                    ]))))));
                                return LayoutBuilder(
                                    builder: (context, box) => box.maxWidth <
                                                244 ||
                                            MediaQuery.textScalerOf(context)
                                                    .scale(16) >
                                                22
                                        ? Column(children: [
                                            ring,
                                            const SizedBox(height: 10),
                                            info
                                          ])
                                        : Row(children: [
                                            Expanded(child: info),
                                            const SizedBox(width: 10),
                                            ring
                                          ]));
                              }),
                          if (message != null && message.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.button),
                                    color: accentTint),
                                child: Row(children: [
                                  Icon(
                                      hasData && safe
                                          ? Icons.check_circle_outline_rounded
                                          : Icons.lightbulb_outline_rounded,
                                      size: 19,
                                      color: accent),
                                  const SizedBox(width: 9),
                                  Expanded(
                                      child: Text(message,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                  color: c.onSurface,
                                                  fontWeight: FontWeight.w500)))
                                ]))
                          ]
                        ])))));
  }
}

class _Gauge extends CustomPainter {
  const _Gauge(
      {required this.value,
      required this.goal,
      required this.accent,
      required this.track,
      required this.ink});
  final double value, goal;
  final Color accent, track, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 6;
    final area = Rect.fromCircle(center: center, radius: r);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 8
      ..color = track;
    canvas.drawCircle(center, r, paint);
    const start = -math.pi / 2;
    if (value > 0) {
      canvas.drawArc(
          area,
          start,
          2 * math.pi * value,
          false,
          paint
            ..shader = SweepGradient(
                    transform: const GradientRotation(start),
                    colors: [accent.withValues(alpha: .6), accent])
                .createShader(area));
    }
    final delta = Offset.fromDirection(start + goal * 2 * math.pi);
    canvas.drawLine(
        center + delta * (r - 6),
        center + delta * (r + 6),
        Paint()
          ..color = ink
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_Gauge old) =>
      value != old.value ||
      goal != old.goal ||
      accent != old.accent ||
      track != old.track ||
      ink != old.ink;
}
