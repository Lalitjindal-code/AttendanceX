import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:attendify/core/enums/gt_mode.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/database/collections/attendance_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/dashboard/providers/dashboard_provider.dart';
import 'package:attendify/features/dashboard/models/dashboard_state.dart';
import 'package:attendify/features/dashboard/models/attendance_summary.dart';
import 'package:attendify/features/dashboard/models/smart_suggestion.dart';
import 'package:attendify/features/dashboard/widgets/dashboard_header.dart';
import 'package:attendify/features/dashboard/widgets/hero_health_card.dart';
import 'package:attendify/features/dashboard/widgets/next_class_card.dart';
import 'package:attendify/features/dashboard/widgets/quick_stats_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dashboard_focus_test.dart' show slot;

void main() {
  test(
    'Period counts respect semester, Monday, month, today and attendance rules',
    () {
      final semester = Semester()..startDate = DateTime(2026, 12, 3);
      Attendance record(int day, AttendanceStatus status) => Attendance()
        ..date = DateTime.utc(2026, 12, day)
        ..status = status;
      final stats = dashboardStats(
        [
          record(1, AttendanceStatus.absent),
          record(5, AttendanceStatus.present),
          record(7, AttendanceStatus.absent),
          record(8, AttendanceStatus.medical),
          record(8, AttendanceStatus.gt),
          record(8, AttendanceStatus.exam),
          record(9, AttendanceStatus.present),
        ],
        const AppSettings(gtMode: GtMode.countAsAbsent),
        semester,
        DateTime(2026, 12, 8, 12),
      );
      expect(
        [
          stats.attendedToday,
          stats.totalToday,
          stats.attendedThisWeek,
          stats.totalThisWeek,
          stats.attendedThisMonth,
          stats.totalThisMonth,
        ],
        [1, 1, 1, 2, 2, 3],
      );
    },
  );
  testWidgets('Responsive dashboard, sky replay and theme preview', (
    tester,
  ) async {
    const export = bool.fromEnvironment('EXPORT_DASHBOARD');
    if (export) {
      final icons = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await tester.runAsync(icons.load);
      for (final family in ['PlusJakartaSans', 'Inter']) {
        final loader = FontLoader(family)
          ..addFont(rootBundle.load('assets/fonts/$family.ttf'));
        await tester.runAsync(loader.load);
      }
    }
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final hour in [11, 18, 21, 6]) {
      final small = hour == 6;
      final key = GlobalKey();
      final sky = GlobalKey();
      await tester.binding.setSurfaceSize(
        Size(small ? 320 : 390, small ? 1800 : 960),
      );
      final now = DateTime(2026, 12, 17, hour, 24);
      final lecture = slot(1, '$hour:00', '${hour + 1}:00');
      lecture.subject.name = 'Computer Networks';
      lecture.schedule.room = 'Lab 204';
      await tester.pumpWidget(
        MaterialApp(
          theme: hour == 11
              ? AppTheme.light
              : hour == 18
              ? AppTheme.dark
              : AppTheme.amoled,
          home: MediaQuery(
            data: MediaQueryData(
              size: tester.view.physicalSize,
              textScaler: TextScaler.linear(small ? 1.6 : 1),
              disableAnimations: small,
            ),
            child: RepaintBoundary(
              key: key,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      RepaintBoundary(
                        key: sky,
                        child: DashboardMasthead(
                          now: now,
                          name: small ? 'LongUsernameForTesting' : 'Lalit',
                          count: 2,
                          status: 'Online',
                          icon: Icons.cloud_outlined,
                          onStatus: () {},
                          onProfile: () {},
                          onBell: () {},
                        ),
                      ),
                      HeroHealthCard(
                        state: const DashboardState(
                          overallSummary: OverallAttendanceSummary(
                            effectivePresent: 42,
                            effectiveTotal: 50,
                            totalPresentRecords: 42,
                            totalAbsentRecords: 8,
                            totalMedicalRecords: 0,
                            totalGTRecords: 0,
                            totalHolidayRecords: 0,
                            totalPendingRecords: 0,
                          ),
                          overallSuggestion: SmartSuggestion(
                            type: SmartSuggestionType.safeBunk,
                            classes: 6,
                            message: 'You can miss 6 classes and stay at 75%.',
                          ),
                        ),
                        goal: 75,
                        onDetails: () {},
                      ),
                      TodayHeading(marked: 2, total: 3, edit: () {}),
                      PendingClasses(
                        now: now,
                        classes: [lecture],
                        hasMarked: true,
                        onMore: (_) {},
                        onMark: (_, __) async {},
                      ),
                      const QuickStatsRow(
                        quickStats: QuickStats(
                          attendedToday: 2,
                          totalToday: 2,
                          attendedThisWeek: 9,
                          totalThisWeek: 11,
                          attendedThisMonth: 21,
                          totalThisMonth: 25,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 11));
      expect(tester.takeException(), isNull);
      expect(
        find.byTooltip('Animate landscape'),
        small ? findsNothing : findsOneWidget,
      );
      if (!small) {
        if (export) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1.5);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File(
              'build/dashboard-$hour.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.tap(find.byTooltip('Animate landscape'));
        await tester.pump();
        if (export && hour == 21 && const bool.fromEnvironment('EXPORT_SKY')) {
          final frames = <String>[];
          final boundary =
              sky.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          for (int i = 0; i <= 240; i++) {
            if (i > 0) await tester.pump(const Duration(microseconds: 41667));
            await tester.runAsync(() async {
              final image = await boundary.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              frames.add(base64Encode(bytes!.buffer.asUint8List()));
              image.dispose();
            });
          }
          expect(frames.first, isNot(frames.last));
          await tester.runAsync(() async {
            final template = await File(
              'tool/dashboard_review.html',
            ).readAsString();
            final screens = [
              for (final h in [11, 18, 21])
                base64Encode(
                  await File('build/dashboard-$h.png').readAsBytes(),
                ),
            ];
            await File('build/dashboard-motion.html').writeAsString(
              template.replaceFirst(
                '/*DATA*/',
                jsonEncode({'frames': frames, 'screens': screens}),
              ),
            );
          });
        } else {
          await tester.pump(const Duration(milliseconds: 2250));
        }
        expect(tester.takeException(), isNull);
      }
    }
  });
}
