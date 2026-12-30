import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/scene_card.dart';
import 'package:intl/intl.dart';
import '../../../engines/attendance_engine.dart';
import '../../dashboard/models/smart_suggestion.dart';

String goalLabel(double goal) => '${NumberFormat('0.##').format(goal)}%';

String projectionAdvice(int present, int total, double goal) {
  final advice = AttendanceEngine.calculateSmartSuggestion(
      effectivePresent: present, effectiveTotal: total, goalPercentage: goal);
  final n = advice.classes;
  if (total == 0) return 'No counted classes yet';
  if (goal <= 0) return 'No minimum attendance goal';
  if (n < 0) return '100% is no longer possible after an absence.';
  if (advice.type == SmartSuggestionType.safeBunk) {
    return 'You can miss $n more ${n == 1 ? 'class' : 'classes'} and stay on target.';
  }
  if (advice.type == SmartSuggestionType.attendMore) {
    return 'Attend the next $n ${n == 1 ? 'class' : 'classes'} to reach your goal.';
  }
  return 'On target. Attend the next class to stay there.';
}

class AttendanceOverview extends StatelessWidget {
  const AttendanceOverview(
      {super.key,
      required this.present,
      required this.total,
      required this.goal,
      this.before,
      this.beforeTotal});
  final int present, total;
  final int? before, beforeTotal;
  final double goal;
  @override
  Widget build(BuildContext context) {
    final projected = before != null;
    final rate = total == 0 ? 0.0 : present / total;
    final current = (beforeTotal ?? 0) == 0 ? null : before! / beforeTotal!;
    final delta = current == null ? null : (rate - current) * 100;
    final accent = total == 0
        ? Colors.white70
        : rate * 100 + 1e-8 >= goal
            ? AppColors.presentDark
            : AppColors.absentDark;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420);
    Widget column(String title, String value) => Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(fontSize: 12, color: Color(0xffd0dbfc))),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))
        ]));
    return SceneCard(
        placement: SkyPlacement.belowGoal,
        scene: before == null ? CardScene.orbit : CardScene.flight,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(25),
            gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xff142954), Color(0xff454593)])),
        child: DefaultTextStyle(
            style: const TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontWeight: FontWeight.w600,
                color: Colors.white),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: rate),
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      builder: (_, v, child) => Row(children: [
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(
                                      projected
                                          ? 'Projected attendance'
                                          : 'Overall attendance',
                                      style: const TextStyle(
                                          color: Color(0xffdae5ff),
                                          fontSize: 14)),
                                  FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                          total == 0
                                              ? '—'
                                              : '${(v * 100).toStringAsFixed(1)}%',
                                          style: const TextStyle(
                                              fontFamily: 'PlusJakartaSans',
                                              fontWeight: FontWeight.w800,
                                              fontSize: 38,
                                              letterSpacing: -1.4,
                                              fontFeatures: [
                                                FontFeature.tabularFigures()
                                              ]))),
                                  Text('$present of $total attended',
                                      style: const TextStyle(fontSize: 13))
                                ])),
                            const SizedBox(width: 12),
                            CustomPaint(
                                painter: _Meter(v, goal / 100, accent),
                                child: SizedBox.square(
                                    dimension: 86,
                                    child: Center(
                                        child: Padding(
                                            padding: const EdgeInsets.all(11),
                                            child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Column(children: [
                                                  const Text('Goal',
                                                      style: TextStyle(
                                                          fontSize: 12)),
                                                  Text(goalLabel(goal),
                                                      style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          fontSize: 17))
                                                ]))))))
                          ])),
                  const SizedBox(height: 14),
                  Text(projectionAdvice(present, total, goal),
                      style:
                          TextStyle(color: accent, height: 1.4, fontSize: 13)),
                  const Divider(height: 30, color: Colors.white24),
                  Row(
                      children: projected
                          ? [
                              column(
                                  'Current',
                                  current == null
                                      ? '—'
                                      : '${(100 * current).toStringAsFixed(1)}%'),
                              column(
                                  'Change',
                                  delta == null
                                      ? '—'
                                      : '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)} pts')
                            ]
                          : [
                              column('Attend next',
                                  '${(100 * (present + 1) / (total + 1)).toStringAsFixed(1)}%'),
                              column('Miss next',
                                  '${(100 * present / (total + 1)).toStringAsFixed(1)}%')
                            ])
                ])));
  }
}

class _Meter extends CustomPainter {
  const _Meter(this.rate, this.goal, this.accent);
  final double rate, goal;
  final Color accent;
  @override
  void paint(Canvas c, Size size) {
    final center = size.center(Offset.zero), radius = size.width / 2 - 5;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7
      ..color = Colors.white24;
    c.drawCircle(center, radius, pen);
    if (rate > 0) {
      c.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2,
          rate * math.pi * 2, false, pen..color = accent);
    }
    final angle = goal * math.pi * 2 - math.pi / 2;
    c.drawLine(
        center + Offset.fromDirection(angle, radius - 5),
        center + Offset.fromDirection(angle, radius + 5),
        pen
          ..color = Colors.white
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_Meter old) =>
      rate != old.rate || goal != old.goal || accent != old.accent;
}
