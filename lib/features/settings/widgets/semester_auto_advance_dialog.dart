import 'package:flutter/material.dart';

/// Confirmation dialog for semester auto-advance.
///
/// Returns `true` if the user tapped **Switch**, `false` for **Abhi nahi**.
Future<bool> showSemesterAutoAdvanceDialog(
  BuildContext context, {
  required int targetSemester,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Naya semester'),
      content: Text(
        'Naya semester shuru ho gaya lagta hai — Semester $targetSemester par switch karein?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Abhi nahi'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Switch'),
        ),
      ],
    ),
  );
  return result == true;
}
