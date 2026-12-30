import 'dart:async';
import 'package:attendify/features/dashboard/widgets/dashboard_prompts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showcaseview/showcaseview.dart';

void main() {
  late ShowcaseView tour;
  setUp(() => tour = ShowcaseView.register());
  tearDown(() => tour.unregister());
  testWidgets(
    'Hidden branch queues only the latest prompt and waits for active dialogs',
    (tester) async {
      final visible = ValueNotifier(false);
      final first = Completer<void>();
      final events = <String>[];
      late BuildContext child;
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: visible,
            builder: (_, active, body) =>
                DashboardVisibility(visible: active, child: body!),
            child: DashboardPrompts(
              child: Builder(
                builder: (context) {
                  child = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );
      for (final label in ['old', 'latest']) {
        DashboardPrompts.enqueue(child, DashboardPrompt.profile, () async {
          events.add(label);
        });
      }
      DashboardPrompts.enqueue(
        child,
        DashboardPrompt.mandatoryUpdate,
        () async {
          events.add('update');
          await first.future;
        },
      );
      await tester.pump();
      expect(events, isEmpty);
      visible.value = true;
      await tester.pumpAndSettle();
      expect(events, ['update']);
      visible.value = false;
      await tester.pump();
      first.complete();
      await tester.pumpAndSettle();
      expect(events, ['update']);
      visible.value = true;
      await tester.pumpAndSettle();
      expect(events, ['update', 'latest']);
      await tester.pumpWidget(const SizedBox());
      visible.dispose();
    },
  );
  testWidgets(
    'Tutorial blocks prompts until dismissal and disposal drops queued work',
    (tester) async {
      final key = GlobalKey();
      late BuildContext child;
      var count = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardPrompts(
              child: Builder(
                builder: (context) {
                  child = context;
                  return Showcase(
                    key: key,
                    description: 'Guide',
                    child: const Text('Target'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      tour.startShowCase([key]);
      DashboardPrompts.enqueue(child, DashboardPrompt.update, () async {
        count++;
      });
      await tester.pump();
      expect(count, 0);
      tour.dismiss();
      await tester.pump();
      expect(count, 1);
      DashboardPrompts.enqueue(child, DashboardPrompt.profile, () async {
        count++;
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      expect(count, 1);
    },
  );
}
