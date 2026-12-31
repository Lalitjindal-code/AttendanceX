import 'package:attendify/features/dashboard/widgets/quick_stats_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('TodayHeading exposes marked count and edit action to AT', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var edited = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TodayHeading(marked: 3, total: 5, edit: () => edited = true),
        ),
      ),
    );

    // Screen readers hear the full sentence, not the raw "3/5" glyphs.
    expect(find.bySemanticsLabel('3 of 5 classes marked'), findsOneWidget);
    expect(find.bySemanticsLabel('3/5'), findsNothing);
    // Icon-only edit action carries a tooltip/semantics label.
    expect(find.byTooltip('Mark full day'), findsOneWidget);
    await tester.tap(find.byTooltip('Mark full day'));
    expect(edited, isTrue);
    handle.dispose();
  });

  testWidgets('TodayHeading hides count semantics when no classes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TodayHeading(marked: 0, total: 0, edit: () {})),
      ),
    );
    expect(find.bySemanticsLabel('0 of 0 classes marked'), findsNothing);
    expect(find.byTooltip('Mark full day'), findsNothing);
    handle.dispose();
  });
}
