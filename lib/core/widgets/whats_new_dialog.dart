import 'package:flutter/material.dart';
import '../constants/app_radius.dart';

class WhatsNewDialog extends StatelessWidget {
  final String releaseNotes;
  final String version;

  const WhatsNewDialog({
    super.key,
    required this.releaseNotes,
    required this.version,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final notes = releaseNotes.trim().isNotEmpty
        ? releaseNotes.trim()
        : 'Bug fixes, visual polish, and performance improvements.';

    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
      contentPadding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      title: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.new_releases_rounded,
              color: c.onPrimaryContainer,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "What's new",
                  style: t.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.primaryContainer.withValues(alpha: .7),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'v$version',
                    style: t.textTheme.labelSmall?.copyWith(
                      color: c.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: Container(
        width: double.maxFinite,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            color: c.outlineVariant.withValues(alpha: .55),
          ),
        ),
        child: Text(
          notes,
          style: t.textTheme.bodyMedium?.copyWith(
            color: c.onSurface,
            height: 1.5,
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    );
  }
}
