import 'package:flutter/material.dart';

class OnboardingPage extends StatelessWidget {
  const OnboardingPage(
      {super.key, required this.goal, required this.onNext, this.onChanged});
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(
            child: ExcludeSemantics(
                child: TweenAnimationBuilder<double>(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          tween: Tween(begin: editing ? 1.0 : 0.0, end: 1.0),
          builder: (context, t, child) => SizedBox.square(
              dimension: editing ? 152 : 182,
              child: Stack(alignment: Alignment.center, children: [
                Positioned.fill(
                    child: CircularProgressIndicator(
                        value: editing ? goal / 100 : t,
                        strokeCap: StrokeCap.round,
                        strokeWidth: 10,
                        backgroundColor: colors.surfaceContainerHighest,
                        color: colors.primary)),
                if (editing)
                  Padding(
                      padding: const EdgeInsets.all(18),
                      child: FittedBox(
                          child: Text(label,
                              style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 40,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onSurface))))
                else
                  Transform.scale(
                      scale: .75 + .25 * t,
                      child: Icon(Icons.done_rounded,
                          size: 104,
                          color: theme.brightness == Brightness.dark
                              ? const Color(0xFF50E1BC)
                              : const Color(0xFF047857))),
              ])),
        ))),
        const SizedBox(height: 36),
        Text(editing ? 'Set your attendance target' : 'Welcome to Attendify',
            textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 12),
        Text(
            editing
                ? 'Use your college minimum. You can change the target for each subject later.'
                : 'Mark each class with a swipe and see how many classes you need to reach your target.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: colors.onSurfaceVariant)),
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
                  onChanged: onChanged)),
          Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final value in [65, 75, 80, 85])
                  ChoiceChip(
                      label: Text('$value%'),
                      selected: goal == value,
                      showCheckmark: false,
                      onSelected: (_) => onChanged!(value.toDouble())),
              ]),
        ],
        const SizedBox(height: 32),
        FilledButton.icon(
            onPressed: onNext,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: Text(editing ? 'Save target' : 'Get started')),
      ]),
    ));
  }
}
