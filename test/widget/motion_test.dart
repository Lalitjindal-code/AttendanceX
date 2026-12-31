import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/widgets/motion.dart';
import 'package:attendify/features/schedule/widgets/day_selector_pills.dart';
import 'package:attendify/core/enums/day_of_week.dart';

void main() {
  testWidgets('horizontal navigation ignores short and vertical drags', (
    tester,
  ) async {
    final steps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: SwipeSteps(onStep: steps.add, child: const SizedBox.expand()),
      ),
    );
    final control = find.byType(SwipeSteps);
    await tester.drag(control, const Offset(0, 100));
    await tester.drag(control, const Offset(12, 0));
    expect(steps, isEmpty);
    await tester.drag(control, const Offset(-160, 0));
    await tester.drag(control, const Offset(160, 0));
    expect(steps, [1, -1]);
  });
  testWidgets(
    'switching and reversing tabs retains state and reduced motion skips tween',
    (tester) async {
      final key = GlobalKey();
      Widget app(int index, bool reduced) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: TabMotion(
            index: index,
            children: [
              Text('A', key: key),
              const Text('B'),
            ],
          ),
        ),
      );
      await tester.pumpWidget(app(0, false));
      final original = key.currentContext;
      await tester.pumpWidget(app(1, false));
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('B'), findsOneWidget);
      await tester.pumpWidget(app(0, false));
      await tester.pumpAndSettle();
      expect(key.currentContext, same(original));
      await tester.pumpWidget(app(1, true));
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byType(TabMotion),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        1,
      );
    },
  );
  testWidgets('weekend chip stays in view on narrow screens', (tester) async {
    Widget app(int index) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 270,
          child: DaySelectorPills(
            today: DayOfWeek.monday.value - 1,
            counts: const [2, 3, 4, 1, 3, 0, 1],
            selectedDayIndex: index,
            onDaySelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(0));
    await tester.pumpWidget(app(6));
    await tester.pumpAndSettle();
    expect(find.text('Sun').hitTestable(), findsOneWidget);
  });
  testWidgets('swipe cue reveals the attendance status near threshold', (
    tester,
  ) async {
    final progress = ValueNotifier<double>(0);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MarkCue(present: true, progress: progress)),
      ),
    );
    expect(find.text('Present'), findsNothing);
    progress.value = .4;
    await tester.pump();
    expect(find.text('Present'), findsOneWidget);
  });
}
