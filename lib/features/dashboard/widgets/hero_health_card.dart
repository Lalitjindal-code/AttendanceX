import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_durations.dart';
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
            ? (dark ? const Color(0xff50e1bc) : const Color(0xff047857))
            : c.error;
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
    final radius = BorderRadius.circular(24);
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Material(
            color: theme.cardTheme.color,
            borderRadius: radius,
            child: Ink(
              decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        c.primary.withValues(alpha: dark ? .14 : .08),
                        c.primary.withValues(alpha: .015)
                      ]),
                  border: Border.all(color: c.primary.withValues(alpha: .17))),
              child: InkWell(
                  onTap: onDetails,
                  borderRadius: radius,
                  child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Expanded(
                                  child: Text('Overall attendance',
                                      style: theme.textTheme.titleMedium)),
                              Icon(Icons.arrow_forward_rounded,
                                  color: c.primary,
                                  semanticLabel: 'View analytics')
                            ]),
                            const SizedBox(height: 18),
                            LayoutBuilder(builder: (context, box) {
                              final ring = Semantics(
                                  label: hasData
                                      ? '${value.toStringAsFixed(1)} percent attendance'
                                      : 'No attendance recorded',
                                  child: ExcludeSemantics(
                                      child: TweenAnimationBuilder<double>(
                                    duration: duration,
                                    curve: Curves.easeOutCubic,
                                    tween: Tween(begin: 0, end: value),
                                    builder: (context, v, _) => SizedBox.square(
                                        dimension: 112,
                                        child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Positioned.fill(
                                                  child:
                                                      CircularProgressIndicator(
                                                          value: (v / 100)
                                                              .clamp(0, 1),
                                                          strokeWidth: 8,
                                                          strokeCap:
                                                              StrokeCap.round,
                                                          color: accent,
                                                          backgroundColor: c
                                                              .primary
                                                              .withValues(
                                                                  alpha: .12))),
                                              Positioned.fill(
                                                  child: Transform.rotate(
                                                      angle: goal /
                                                          100 *
                                                          (2 * math.pi),
                                                      child: Align(
                                                          alignment: Alignment
                                                              .topCenter,
                                                          child: Transform.translate(
                                                              offset:
                                                                  const Offset(
                                                                      0, -5),
                                                              child: DecoratedBox(
                                                                  decoration: BoxDecoration(
                                                                      color: c
                                                                          .onSurface,
                                                                      shape: BoxShape
                                                                          .circle,
                                                                      border: Border.all(
                                                                          color: c.surface,
                                                                          width: 2)),
                                                                  child: const SizedBox.square(dimension: 10)))))),
                                              Padding(
                                                  padding:
                                                      const EdgeInsets.all(9),
                                                  child: FittedBox(
                                                      child: Text(
                                                          hasData
                                                              ? '${v.toStringAsFixed(1)}%'
                                                              : '—',
                                                          style: TextStyle(
                                                              fontFamily:
                                                                  'Inter',
                                                              fontSize: 28,
                                                              letterSpacing: -1,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color:
                                                                  c.onSurface,
                                                              fontFeatures: const [
                                                                FontFeature
                                                                    .tabularFigures()
                                                              ])))),
                                            ])),
                                  )));
                              final stats = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(status,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                                color: accent,
                                                fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 4),
                                    Text('Target $target%',
                                        style: theme.textTheme.bodyMedium),
                                    if (hasData) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                          '${summary!.effectivePresent} of ${summary.effectiveTotal} counted classes',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                  color: c.onSurfaceVariant))
                                    ],
                                  ]);
                              if (box.maxWidth < 240 ||
                                  MediaQuery.textScalerOf(context).scale(16) >
                                      22) {
                                return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Center(child: ring),
                                      const SizedBox(height: 16),
                                      stats
                                    ]);
                              }
                              return Row(children: [
                                ring,
                                const SizedBox(width: 24),
                                Expanded(child: stats)
                              ]);
                            }),
                            if (message != null &&
                                message.trim().isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Divider(height: 1, color: c.outlineVariant),
                              const SizedBox(height: 12),
                              Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                        !hasData
                                            ? Icons.info_outline_rounded
                                            : safe
                                                ? Icons
                                                    .check_circle_outline_rounded
                                                : Icons.trending_up_rounded,
                                        color: accent,
                                        size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text(message,
                                            style: theme.textTheme.bodyMedium))
                                  ]),
                            ],
                          ]))),
            )));
  }
}
