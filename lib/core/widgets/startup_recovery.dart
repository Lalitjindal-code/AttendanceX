import 'dart:async';
import 'package:flutter/material.dart';

/// Owns one startup attempt, including its auth subscription, at a time.
class StartupRunner {
  StartupRunner(this.start, this.onFailure);

  final Future<void> Function() start;
  final void Function(Object, StackTrace, VoidCallback) onFailure;
  bool _running = false;

  Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      await start();
    } catch (error, stack) {
      onFailure(error, stack, () => unawaited(run()));
    } finally {
      _running = false;
    }
  }
}

class StartupRecovery extends StatelessWidget {
  const StartupRecovery({super.key, required this.retry});
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.refresh_rounded,
                  size: 48,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 20),
                Text(
                  'Attendify couldn’t start',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Try again to open your account and local attendance data. If this keeps happening, check your device storage and restart the app.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: retry,
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
