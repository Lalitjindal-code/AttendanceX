import 'package:flutter/material.dart';

/// Shared header row for dialogs matching the redesigned UpdateDialog style.
Widget appDialogTitle(
  BuildContext context, {
  required IconData icon,
  required String title,
  bool destructive = false,
}) {
  final t = Theme.of(context);
  final c = t.colorScheme;
  final bg = destructive ? c.errorContainer : c.primaryContainer;
  final fg = destructive ? c.onErrorContainer : c.onPrimaryContainer;

  return Row(
    children: [
      Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: fg, size: 22),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          title,
          style: t.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );
}
