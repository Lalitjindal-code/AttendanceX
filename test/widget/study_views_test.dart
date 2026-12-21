import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/schedule_collection.dart';
import 'package:attendify/features/dashboard/models/attendance_summary.dart';
import 'package:attendify/features/subjects/screens/subjects_screen.dart';
import 'package:attendify/features/schedule/screens/schedule_screen.dart';

void main() {
  testWidgets('Search, filter, day changes and readable layouts',
      (tester) async {
    const export = bool.fromEnvironment('EXPORT_STUDY');
    if (export) {
      for (final font in ['PlusJakartaSans', 'Inter', 'MaterialIcons']) {
        final loader = FontLoader(font)
          ..addFont(rootBundle.load(font == 'MaterialIcons'
              ? 'fonts/MaterialIcons-Regular.otf'
              : 'assets/fonts/$font.ttf'));
        await tester.runAsync(loader.load);
      }
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final items = <Course>[];
    for (final (name, faculty, color, n) in [
      ('Computer Networks', 'Dr. A. Mehta', 0xff2960ca, 18),
      ('Discrete Mathematics', 'Prof. Sharma', 0xff693eb3, 13),
      ('Operating Systems', 'Dr. Bose', 0xff007961, 16),
      ('Software Engineering', 'Prof. Rao', 0xffbb5429, -1)
    ]) {
      final id = items.length + 1;
      items.add((
        subject: Subject()
          ..name = name
          ..facultyName = faculty
          ..id = id
          ..colorValue = color,
        stats: SubjectAttendanceSummary(
            subjectId: id,
            effectivePresent: n < 0 ? 0 : n,
            effectiveTotal: n < 0 ? 0 : 20,
            totalPresentRecords: n < 0 ? 0 : n,
            totalAbsentRecords: n < 0 ? 0 : 20 - n,
            totalMedicalRecords: 0,
            totalPendingRecords: 0,
            totalGTRecords: 0,
            totalHolidayRecords: 0)
      ));
    }
    final slots = <Schedule>[];
    for (int i = 0; i < 7; i++) {
      for (int j = 0; j < [2, 4, 3, 2, 4, 1, 0][i]; j++) {
        slots.add(Schedule()
          ..id = slots.length + 1
          ..dayOfWeek = i + 1
          ..subjectId = j + 1
          ..room = 'Room ${201 + j}'
          ..startTime = ['09:00', '10:00', '11:30', '13:00'][j]
          ..endTime = ['10:00', '11:00', '12:30', '14:00'][j]);
      }
    }
    for (final small in [false, true]) {
      await tester.binding
          .setSurfaceSize(Size(small ? 320 : 390, small ? 1250 : 870));
      for (final schedule in [false, true]) {
        int day = 1;
        final key = GlobalKey();
        final title = schedule ? 'Schedule' : 'Subjects';
        await tester.pumpWidget(MaterialApp(
            theme: schedule ? AppTheme.amoled : AppTheme.light,
            home: Builder(
                builder: (context) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        disableAnimations: small,
                        textScaler: TextScaler.linear(small ? 1.5 : 1)),
                    child: RepaintBoundary(
                        key: key,
                        child: Scaffold(
                            appBar: AppBar(title: Text(title), actions: [
                              if (schedule) ...[
                                IconButton(
                                    onPressed: () {},
                                    icon: const Icon(Icons.qr_code_rounded)),
                                IconButton(
                                    onPressed: () {},
                                    icon: const Icon(
                                        Icons.document_scanner_outlined))
                              ],
                              IconButton.filled(
                                  onPressed: () {},
                                  icon: const Icon(Icons.add)),
                              const SizedBox(width: 12)
                            ]),
                            body: schedule
                                ? StatefulBuilder(
                                    builder: (_, update) => ListView(children: [
                                          WeekAgenda(
                                              day: day,
                                              now:
                                                  DateTime(2026, 12, 8, 10, 24),
                                              subjects: items
                                                  .map((e) => e.subject)
                                                  .toList(),
                                              slots: slots,
                                              change: (d) =>
                                                  update(() => day = d),
                                              onEdit: ([s]) {},
                                              onMark: day == 1
                                                  ? (_, __) async {}
                                                  : null,
                                              marks: const [])
                                        ]))
                                : CourseList(
                                    items: items,
                                    adFree: true,
                                    hasSemester: true,
                                    showBanner: false)))))));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (export && !small) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.25);
            final bytes =
                await image.toByteData(format: ui.ImageByteFormat.png);
            await File('build/$title.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        if (schedule) {
          expect(find.text('Live'), findsOneWidget);
          await tester.drag(find.text('Tuesday'), const Offset(-96, 0));
          await tester.pumpAndSettle();
          expect(day, 2);
          await tester.tap(find.text('Sun'));
          await tester.pumpAndSettle();
          expect(find.text('No classes on Sunday'), findsOneWidget);
        } else {
          await tester.tap(find.text('Below goal  1'));
          await tester.pumpAndSettle();
          expect(find.text('Computer Networks'), findsNothing);
          await tester.enterText(find.byType(TextField), 'SHARMA');
          await tester.pumpAndSettle();
          expect(find.text('Discrete Mathematics'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    }
  });
}
