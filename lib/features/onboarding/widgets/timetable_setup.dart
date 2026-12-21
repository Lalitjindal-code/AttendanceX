import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class TimetableSetup extends StatelessWidget {
  const TimetableSetup(
      {super.key,
      required this.onImport,
      required this.onManual,
      required this.onLater});
  final VoidCallback onImport, onManual, onLater;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mobile = !kIsWeb &&
        [TargetPlatform.android, TargetPlatform.iOS]
            .contains(defaultTargetPlatform);
    return Center(
        child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                      alignment: Alignment.centerLeft,
                      child: CircleAvatar(
                          radius: 32,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Icon(Icons.calendar_month_rounded,
                              size: 32,
                              color: theme.colorScheme.onPrimaryContainer))),
                  const SizedBox(height: 24),
                  Text('Set up your timetable',
                      style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 12),
                  Text(
                      mobile
                          ? 'Scan a classmate’s Attendify QR or choose a saved QR image. Review the classes before saving.'
                          : 'Start with your first subject. You can add class times in Schedule.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 28),
                  if (mobile) ...[
                    FilledButton.icon(
                        onPressed: onImport,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Import timetable QR')),
                    const SizedBox(height: 12),
                  ],
                  OutlinedButton.icon(
                      onPressed: onManual,
                      icon: const Icon(Icons.add),
                      label: const Text('Add a subject manually')),
                  const SizedBox(height: 12),
                  TextButton(
                      onPressed: onLater, child: const Text('Set up later')),
                ])));
  }
}
