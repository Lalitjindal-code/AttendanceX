import 'dart:async';
import 'package:attendify/core/widgets/startup_recovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Failed startup can retry without creating concurrent sessions',
    () async {
      var attempts = 0;
      final boot = Completer<void>();
      late VoidCallback retry;
      final runner = StartupRunner(
        () async {
          attempts++;
          if (attempts == 1) throw StateError('storage unavailable');
          await boot.future;
        },
        (error, stack, restart) {
          expect(error, isA<StateError>());
          retry = restart;
        },
      );
      await runner.run();
      retry();
      retry();
      await runner.run();
      expect(attempts, 2);
      boot.complete();
      await boot.future;
    },
  );

  testWidgets(
    'Recovery action is reachable with large text and short viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 340));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: StartupRecovery(retry: () => attempts++),
          ),
        ),
      );
      final action = find.text('Try again');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      expect(attempts, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
