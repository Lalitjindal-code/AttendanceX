import 'package:flutter/material.dart';

/// Confirmation dialog for semester auto-advance.
///
/// Returns `true` if the user tapped **Switch semester**, `false` for
/// **Not now**.
Future<bool> showSemesterAutoAdvanceDialog(
  BuildContext context, {
  required int targetSemester,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => AlertDialog(
      title: const Text('New semester'),
      content: Text(
        'A new semester appears to have started. Switch to Semester $targetSemester?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Switch semester'),
        ),
      ],
    ),
  );
  return result == true;
}
