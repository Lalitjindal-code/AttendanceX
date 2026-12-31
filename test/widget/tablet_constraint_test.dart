import 'package:attendify/navigation/shell_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Tablet content is capped and centered, phone is full width', (
    tester,
  ) async {
    Future<double> childWidth(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: TabletContentConstraint(
              child: SizedBox.expand(key: Key('content')),
            ),
          ),
        ),
      );
      return tester.getSize(find.byKey(const Key('content'))).width;
    }

    expect(await childWidth(const Size(1400, 900)), 1100);
    expect(await childWidth(const Size(390, 800)), 390);
  });
}
