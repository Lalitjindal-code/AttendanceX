import 'package:flutter/material.dart';
import '../../../core/widgets/scene_card.dart';

class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    super.key,
    required this.goal,
    required this.onNext,
    this.onChanged,
  });
  final double goal;
  final VoidCallback onNext;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final editing = onChanged != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final label = '${goal.round()}%';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SceneCard(
              scene: CardScene.coast,
              padding: const EdgeInsets.symmetric(vertical: 24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                gradient: const LinearGradient(
                  colors: [Color(0xff162858), Color(0xff494598)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Center(
                child: ExcludeSemantics(
                  child: TweenAnimationBuilder<double>(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    tween: Tween(begin: editing ? 1.0 : 0.0, end: 1.0),
                    builder: (context, t, child) => SizedBox.square(
                      dimension: editing ? 152 : 182,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Positioned.fill(
                            child: CircularProgressIndicator(
                              value: editing ? goal / 100 : t,
                              strokeCap: StrokeCap.round,
                              strokeWidth: 10,
                              backgroundColor: Colors.white24,
                              color: const Color(0xff5ad2dc),
                            ),
                          ),
                          if (editing)
                            Padding(
                              padding: const EdgeInsets.all(18),
                              child: FittedBox(
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontFamily: 'PlusJakartaSans',
                                    fontSize: 40,
                                    fontWeight: FontWeight.w800,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            )
                          else
                            Transform.scale(
                              scale: .75 + .25 * t,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(25),
                                child: Image.asset(
                                  'assets/images/app_logo.png',
                                  width: 100,
                                  height: 100,
                                  cacheWidth: 220,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              editing ? 'Set your attendance target' : 'Welcome to Attendify',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text(
              editing
                  ? 'Use your college minimum. You can change the target for each subject later.'
                  : 'Mark each class with a swipe and see how many classes you need to reach your target.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (editing) ...[
              const SizedBox(height: 20),
              Semantics(
                label: 'Attendance target',
                child: Slider(
                  value: goal,
                  min: 10,
                  max: 100,
                  divisions: 90,
                  label: label,
                  semanticFormatterCallback: (v) => '${v.round()} percent',
                  onChanged: onChanged,
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final value in [65, 75, 80, 85])
                    ChoiceChip(
                      selectedColor: colors.primary,
                      label: Text(
                        '$value%',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: goal == value
                              ? colors.onPrimary
                              : colors.onSurface,
                        ),
                      ),
                      selected: goal == value,
                      showCheckmark: false,
                      onSelected: (_) => onChanged!(value.toDouble()),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: onNext,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(editing ? 'Save target' : 'Get started'),
            ),
          ],
        ),
      ),
    );
  }
}
