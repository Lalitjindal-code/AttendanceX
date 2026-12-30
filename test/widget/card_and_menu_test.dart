import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:io';
import 'package:flutter/rendering.dart';
import 'package:attendify/features/schedule/screens/ocr_import_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:attendify/core/theme/app_theme.dart';
import 'package:attendify/core/widgets/scene_card.dart';
import 'package:attendify/core/enums/day_of_week.dart';
import 'package:attendify/features/settings/providers/semester_provider.dart';
import 'package:attendify/features/settings/providers/settings_provider.dart';
import 'package:attendify/features/settings/models/app_settings.dart';
import 'package:attendify/features/subjects/providers/subject_providers.dart';
import 'package:attendify/database/collections/subject_collection.dart';
import 'package:attendify/database/collections/semester_collection.dart';
import 'package:attendify/features/subjects/screens/subject_form_screen.dart';
import 'package:attendify/features/schedule/screens/schedule_form_screen.dart';
import 'package:attendify/features/planner/screens/task_form_screen.dart';

class _Term extends SemesterState {
  @override
  Semester build() => Semester()
    ..id = 1
    ..name = 'Semester 1'
    ..startDate = DateTime(2026);
}

class _Preferences extends Settings {
  @override
  AppSettings build() => const AppSettings();
}

void main() {
  testWidgets(
    'Photo import accepts typed subjects and weekend classes on compact screens',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            semesterStateProvider.overrideWith(_Term.new),
            subjectsProvider.overrideWith((_) => Stream.value(<Subject>[])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: const OcrImportScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final add = find.text('Add manually');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Subject name is required'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'Networks');
      await tester.pumpAndSettle(const Duration(seconds: 5));
      final day = find.byType(DropdownButton<int>);
      await tester.ensureVisible(day);
      await tester.tap(day);
      await tester.pumpAndSettle();
      final sun = find.text(DayOfWeek.sunday.shortLabel).last;
      await tester.ensureVisible(sun);
      await tester.pumpAndSettle();
      await tester.tap(sun);
      await tester.pumpAndSettle();
      expect(tester.widget<DropdownButton<int>>(day).value, 7);
      expect(find.text('Networks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  if (const bool.fromEnvironment('EXPORT_CARDS')) {
    testWidgets('Render vector scene playback', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: const Color(0xff0f152b),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final scene in CardScene.values)
                      SceneCard(
                        scene: scene,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: const LinearGradient(
                            colors: [Color(0xff162858), Color(0xff494598)],
                          ),
                        ),
                        child: const SizedBox(width: 350, height: 106),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final frames = <String>[];
      for (var i = 0; i <= 84; i++) {
        if (i > 0) await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          frames.add(base64Encode(bytes!.buffer.asUint8List()));
          image.dispose();
        });
      }
      await tester.runAsync(() async {
        await File('build/card-frames.json').writeAsString(jsonEncode(frames));
      });
    });
  }
  testWidgets(
    'All scenes settle, respect reduced motion and pass through taps',
    (tester) async {
      var taps = 0;
      for (final reduce in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final scene in CardScene.values)
                      SceneCard(
                        scene: scene,
                        decoration: const BoxDecoration(color: Colors.indigo),
                        child: InkWell(
                          onTap: () => taps++,
                          child: const SizedBox(width: 310, height: 96),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.binding.hasScheduledFrame, !reduce);
        await tester.tap(find.byType(InkWell).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(taps, 2);
    },
  );
  for (final name in ['subject', 'schedule', 'task']) {
    testWidgets('Compact add $name sheet with large text', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 660));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const longName = 'Introduction to Computing and Distributed Systems';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            semesterStateProvider.overrideWith(_Term.new),
            settingsProvider.overrideWith(_Preferences.new),
            subjectsProvider.overrideWith(
              (_) => Stream.value([
                Subject()
                  ..id = 42
                  ..name = longName,
              ]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () {
                    switch (name) {
                      case 'subject':
                        showSubjectFormSheet(context);
                        break;
                      case 'task':
                        showTaskFormSheet(context);
                        break;
                      default:
                        showScheduleFormSheet(context, dayOfWeek: 7);
                    }
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (name != 'subject') {
        final field = find.byType(DropdownButtonFormField<int>);
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text(longName).last);
        await tester.pumpAndSettle();
        expect(tester.state<FormFieldState<int>>(field).value, 42);
        if (name == 'schedule') {
          final day = find.byWidgetPredicate(
            (w) => w is ChoiceChip && w.tooltip == DayOfWeek.saturday.label,
          );
          await tester.ensureVisible(day);
          await tester.tap(day);
          await tester.pumpAndSettle();
          expect(tester.widget<ChoiceChip>(day).selected, isTrue);
        }
      }
      await tester.ensureVisible(find.byType(TextFormField).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
