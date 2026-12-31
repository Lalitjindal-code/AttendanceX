import 'package:attendify/features/dashboard/widgets/progress_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ProgressRing exposes label and value to screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ProgressRing(
            percentage: 82.5,
            title: 'Overall',
            subtitle: 'Above goal',
            color: Colors.teal,
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Progress for Overall'), findsOneWidget);
    final node = tester.getSemantics(
      find.bySemanticsLabel('Progress for Overall'),
    );
    expect(node.value, '82.5 percent');
    handle.dispose();
  });
}
