import 'dart:async';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/features/dashboard/widgets/attendance_swipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const key = ValueKey('card');
  final marks = <AttendanceStatus>[];
  Future<void> mount(
    WidgetTester tester, {
    bool rtl = false,
    bool reduced = false,
    bool enabled = true,
    Completer<void>? block,
  }) async {
    marks.clear();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: SizedBox(
                  width: 300,
                  height: 140,
                  child: AttendanceSwipe(
                    enabled: enabled,
                    onMark: (s) async {
                      marks.add(s);
                      await block?.future;
                    },
                    child: const ColoredBox(key: key, color: Colors.blue),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'Short flings, vertical movement, reversal and cancel never submit',
    (tester) async {
      await mount(tester);
      final card = find.byKey(key);
      final origin = tester.getCenter(card);
      await tester.fling(card, const Offset(85, 0), 1800);
      await tester.pumpAndSettle();
      expect(marks, isEmpty, reason: 'fling');
      await tester.drag(card, const Offset(15, 130));
      await tester.pumpAndSettle();
      expect(marks, isEmpty, reason: 'vertical');
      for (final cancel in [false, true]) {
        final drag = await tester.startGesture(origin);
        await drag.moveBy(const Offset(150, 0));
        await tester.pump();
        expect(find.text('Present'), findsOneWidget);
        if (cancel) {
          await drag.cancel();
        } else {
          await drag.moveBy(const Offset(-100, 0));
          await drag.up();
        }
        await tester.pumpAndSettle();
        expect(tester.getCenter(card), origin);
        expect(marks, isEmpty, reason: cancel ? 'cancel' : 'reverse');
      }
      expect(marks, isEmpty);
    },
  );
  testWidgets('Threshold, RTL, reduced motion and locked cards', (
    tester,
  ) async {
    for (final rtl in [false, true]) {
      await mount(tester, rtl: rtl, reduced: true);
      final card = find.byKey(key);
      final origin = tester.getCenter(card);
      await tester.drag(card, const Offset(130, 0));
      await tester.pump();
      expect(tester.getCenter(card), origin);
      await tester.drag(card, const Offset(-130, 0));
      await tester.pumpAndSettle();
      expect(
        marks,
        rtl
            ? [AttendanceStatus.absent, AttendanceStatus.present]
            : [AttendanceStatus.present, AttendanceStatus.absent],
      );
    }
    await mount(tester, enabled: false);
    await tester.drag(find.byKey(key), const Offset(-165, 0));
    expect(marks, isEmpty);
  });
  testWidgets('Only one mark while save is pending', (tester) async {
    final block = Completer<void>();
    await mount(tester, block: block);
    for (var i = 0; i < 2; i++) {
      await tester.drag(
        find.byKey(key),
        const Offset(160, 0),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
    }
    expect(marks, [AttendanceStatus.present]);
    block.complete();
    await tester.pumpAndSettle();
  });
}
