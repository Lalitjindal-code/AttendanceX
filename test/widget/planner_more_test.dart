import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/core/enums/task_priority.dart';
import 'package:attendify/core/enums/task_type.dart';
import 'package:attendify/core/enums/task_status.dart';
import 'package:attendify/database/collections/academic_task_collection.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/repositories/planner_repository.dart';
import 'package:attendify/features/planner/providers/planner_provider.dart';
import 'package:attendify/features/planner/models/planner_filter.dart';
import 'package:attendify/features/planner/screens/planner_screen.dart';
import 'package:attendify/features/more/screens/more_screen.dart';
import 'package:attendify/navigation/app_routes.dart';

class _Unused extends Fake implements PlannerRepository {}

void main() {
  testWidgets(
    'Planner tabs, More routing, large text and restricted admin rows',
    (tester) async {
      const export = bool.fromEnvironment('EXPORT_PLANNER');
      if (export) {
        for (final font in ['PlusJakartaSans', 'Inter', 'MaterialIcons']) {
          final loader = FontLoader(font)
            ..addFont(
              rootBundle.load(
                font == 'MaterialIcons'
                    ? 'fonts/MaterialIcons-Regular.otf'
                    : 'assets/fonts/$font.ttf',
              ),
            );
          await tester.runAsync(loader.load);
        }
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime(2026, 12, 17, 11);
      final tasks = <AcademicTask>[];
      for (final title in [
        'Submit lab report',
        'Review graph theory',
        'Prepare project demo',
        'Practice SQL',
        'Design review',
        'Read chapter 4',
        'Problem set',
      ]) {
        final n = tasks.length;
        tasks.add(
          AcademicTask()
            ..id = n + 1
            ..title = title
            ..subjectId = n % 2 + 1
            ..type = n == 0 ? TaskType.labFile : TaskType.assignment
            ..priority = n == 0 ? TaskPriority.high : TaskPriority.medium
            ..dueDate = now.add(Duration(days: n < 2 ? 0 : n - 1))
            ..dueTime = n == 0 ? '09:30' : '17:00'
            ..status = n >= 3 ? TaskStatus.completed : TaskStatus.pending
            ..notificationOffsets = [60],
        );
      }
      for (final small in [false, true]) {
        await tester.binding.setSurfaceSize(
          Size(small ? 320 : 390, small ? 1450 : 880),
        );
        for (final more in [false, true]) {
          String? route;
          final key = GlobalKey();
          final title = more ? 'More' : 'Planner';
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                plannerRepositoryProvider.overrideWithValue(_Unused()),
              ],
              child: MaterialApp(
                theme: more ? AppTheme.amoled : AppTheme.light,
                home: Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      disableAnimations: small,
                      textScaler: TextScaler.linear(small ? 1.5 : 1),
                    ),
                    child: RepaintBoundary(
                      key: key,
                      child: Scaffold(
                        appBar: AppBar(
                          title: Text(title),
                          actions: [
                            if (more)
                              IconButton(
                                icon: const Icon(
                                  Icons.notifications_none_rounded,
                                ),
                                onPressed: () {},
                              )
                            else ...[
                              IconButton(
                                icon: const Icon(Icons.tune_rounded),
                                onPressed: () {},
                              ),
                              IconButton.filled(
                                icon: const Icon(Icons.add),
                                onPressed: () {},
                              ),
                            ],
                            const SizedBox(width: 12),
                          ],
                        ),
                        body: more
                            ? MoreMenu(
                                name: 'Lalit',
                                info: 'Computer Science  ·  Semester 4',
                                open: (r) => route = r,
                                onLogout: () {},
                                onReward: () {},
                                banner: false,
                              )
                            : PlannerAgenda(
                                tasks: tasks,
                                subjects: [
                                  Subject()
                                    ..id = 1
                                    ..name = 'Computer Networks',
                                  Subject()
                                    ..id = 2
                                    ..name = 'Discrete Mathematics'
                                    ..colorValue = 0xff9337ce,
                                ],
                                now: now,
                                filter: const PlannerFilter(),
                                onReset: () {},
                                onAdd: () {},
                                banner: false,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (export && !small) {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final image = await boundary.toImage(pixelRatio: 1.25);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                'build/$title.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          if (more) {
            expect(find.text('Registered users'), findsNothing);
            await tester.tap(find.text('Calendar'));
            expect(route, AppRoutes.calendar);
            await tester.ensureVisible(find.text('Settings'));
            await tester.tap(find.text('Settings'));
            expect(route, AppRoutes.settings);
          } else {
            expect(find.text('Overdue'), findsOneWidget);
            await tester.drag(find.text('Open'), const Offset(-85, 0));
            await tester.pumpAndSettle();
            expect(find.text('Tomorrow'), findsNothing);
            await tester.tap(find.text('Done'));
            await tester.pumpAndSettle();
            expect(find.text('Practice SQL'), findsOneWidget);
            expect(find.text('Submit lab report'), findsNothing);
          }
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}
