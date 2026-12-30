import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/schedule/providers/schedule_providers.dart';
import 'package:attendify/features/simulator/screens/leave_planner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('leave preview shows subject impact and can be cleared', (
    tester,
  ) async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final semester = Semester()
      ..id = 1
      ..startDate = now;
    final subject = Subject()
      ..id = 2
      ..name = 'Mathematics';
    final slot = Schedule()
      ..id = 3
      ..semesterId = 1
      ..subjectId = 2
      ..dayOfWeek = tomorrow.weekday;
    DateTimeRange? range = DateTimeRange(start: tomorrow, end: tomorrow);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allSchedulesProvider.overrideWith((ref) => Stream.value([slot])),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => LeavePlanner(
                  semester: semester,
                  subjects: [subject],
                  records: const [],
                  present: 3,
                  total: 4,
                  goal: 75,
                  range: range,
                  onPick: (value) => setState(() => range = value),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('60.00%'), findsOneWidget);
    expect(find.text('Mathematics  ·  1'), findsOneWidget);
    expect(find.textContaining('Estimated goal date'), findsOneWidget);
    await tester.tap(find.text('Clear dates'));
    await tester.pumpAndSettle();
    expect(range, isNull);
    expect(find.text('75.00%'), findsOneWidget);
    await tester.tap(find.text('Choose leave dates'));
    await tester.pumpAndSettle();
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
