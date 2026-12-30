import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/features/dashboard/models/attendance_summary.dart';
import 'package:attendify/features/dashboard/models/dashboard_state.dart';
import 'package:attendify/features/dashboard/models/smart_suggestion.dart';
import 'package:attendify/features/dashboard/widgets/hero_health_card.dart';
import 'package:attendify/features/dashboard/widgets/next_class_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LectureCardModel slot(int id, String start, String end) => LectureCardModel(
  attendance: null,
  schedule: Schedule()
    ..id = id
    ..startTime = start
    ..endTime = end,
  subject: Subject()
    ..id = id
    ..name = 'Computer Networks and Distributed Systems',
  summary: SubjectAttendanceSummary(
    subjectId: id,
    effectivePresent: 0,
    effectiveTotal: 0,
    totalPresentRecords: 0,
    totalAbsentRecords: 0,
    totalHolidayRecords: 0,
    totalMedicalRecords: 0,
    totalGTRecords: 0,
    totalPendingRecords: 0,
  ),
  suggestion: const SmartSuggestion(
    type: SmartSuggestionType.noData,
    classes: 0,
    message: '',
  ),
);

void main() {
  test('Live, upcoming and past slots are distinct at boundaries', () {
    final classes = [
      slot(1, '08:00', '09:00'),
      slot(2, '10:00', '11:00'),
      slot(3, '13:00', '14:00'),
    ];
    ClassSlot at(int h) => featuredClass(classes, DateTime(2026, 12, 21, h));
    expect(at(9).index, 1);
    expect(at(10).live, isTrue);
    expect(at(10).index, 1);
    expect(at(11).index, 2);
    expect(at(14).label, 'Needs marking');
    expect(
      featuredClass([slot(4, 'bad', '12:00')], DateTime.now()).live,
      isFalse,
    );
  });
  testWidgets('Target, analytics and attendance actions at large text size', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var opened = false;
    final actions = <AttendanceStatus>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.amoled,
        home: MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(1.5),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  HeroHealthCard(
                    state: const DashboardState(
                      overallSummary: OverallAttendanceSummary(
                        effectivePresent: 4,
                        effectiveTotal: 5,
                        totalPresentRecords: 4,
                        totalAbsentRecords: 1,
                        totalHolidayRecords: 0,
                        totalMedicalRecords: 0,
                        totalGTRecords: 0,
                        totalPendingRecords: 0,
                      ),
                    ),
                    goal: 85,
                    onDetails: () => opened = true,
                  ),
                  PendingClasses(
                    classes: [slot(1, '10:00', '11:00')],
                    hasMarked: false,
                    onMore: (_) {},
                    onMark: (_, s) async {
                      actions.add(s);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('80.0%'), findsOneWidget);
    expect(find.text('Below target'), findsOneWidget);
    await tester.tap(find.text('Overall attendance'));
    expect(opened, isTrue);
    for (final label in ['Present', 'Absent']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(actions, [AttendanceStatus.present, AttendanceStatus.absent]);
    actions.clear();
    final title = find.text('Computer Networks and Distributed Systems');
    await tester.ensureVisible(title);
    await tester.drag(title, const Offset(145, 0));
    await tester.pumpAndSettle();
    await tester.drag(title, const Offset(-145, 0));
    await tester.pumpAndSettle();
    expect(actions, [AttendanceStatus.present, AttendanceStatus.absent]);
    expect(tester.takeException(), isNull);
  });
}
