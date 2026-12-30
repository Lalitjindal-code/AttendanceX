import 'scene_card.dart';
export 'scene_card.dart' show CardScene;
import 'package:flutter/material.dart';

class AccountBanner extends StatelessWidget {
  const AccountBanner({
    super.key,
    required this.label,
    required this.title,
    required this.detail,
    this.scene = CardScene.alpine,
    this.leading,
    this.action,
  });
  final CardScene scene;
  final String label, title, detail;
  final Widget? leading, action;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff162858), Color(0xff494598)],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: CardSky(
              scene: scene,
              placement: action != null
                  ? SkyPlacement.belowGoal
                  : SkyPlacement.standard,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        label.toUpperCase(),
                        style: const TextStyle(
                          color: Color(0xff8bffe4),
                          fontSize: 12,
                          letterSpacing: 1.3,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (action != null) action!,
                  ],
                ),
                const SizedBox(height: 13),
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  layoutBuilder: (child, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, if (child != null) child],
                  ),
                  child: Text(
                    title,
                    key: ValueKey(title),
                    style: t.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    detail,
                    style: t.bodyMedium?.copyWith(
                      color: const Color(0xffe2e7ff),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AccountSection extends StatelessWidget {
  const AccountSection(this.name, this.children, {super.key});
  final String name;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(3, 22, 0, 10),
          child: Text(
            name,
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Material(
          color: t.brightness == Brightness.light
              ? t.colorScheme.surface
              : t.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: ListTileTheme(
            data: ListTileTheme.of(context).copyWith(
              titleTextStyle: t.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              subtitleTextStyle: t.textTheme.bodySmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
              iconColor: t.colorScheme.primary,
            ),
            child: Column(
              children: [
                for (final (i, w) in children.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  w,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
