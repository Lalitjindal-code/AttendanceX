import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_spacing.dart';
import '../../settings/providers/settings_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../college/utils/sati_email_parser.dart';
import '../../college/widgets/branch_semester_picker.dart';
import '../../profile/providers/active_profile_provider.dart';

class OnboardingProfileForm extends ConsumerStatefulWidget {
  final VoidCallback onComplete;
  final ValueChanged<bool>? onSaving;

  const OnboardingProfileForm({
    super.key,
    required this.onComplete,
    this.onSaving,
  });

  @override
  ConsumerState<OnboardingProfileForm> createState() =>
      _OnboardingProfileFormState();
}

class _OnboardingProfileFormState extends ConsumerState<OnboardingProfileForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_isLoading) return;
    widget.onSaving?.call(true);
    setState(() => _isLoading = true);

    try {
      String? email;
      try {
        email = ref.read(authStateProvider).valueOrNull?.email;
      } catch (_) {
        email = null;
      }
      final parsed = SatiEmailParser.parse(email);
      bool hasBranch = false;
      bool hasSemester = false;
      try {
        final existingProfile = ref
            .read(activeProfileStreamProvider)
            .valueOrNull;
        hasBranch =
            existingProfile?.branch != null &&
            existingProfile!.branch!.trim().isNotEmpty;
        hasSemester =
            existingProfile?.currentSemester != null &&
            existingProfile!.currentSemester!.trim().isNotEmpty;
      } catch (_) {}

      String? chosenBranch;
      String? chosenSemester;
      if (email != null &&
          email.trim().isNotEmpty &&
          (!hasBranch || !hasSemester)) {
        final selection = await showDialog<BranchSemesterSelection>(
          context: context,
          barrierDismissible: false,
          builder: (_) => SatiBranchSemesterDialog(
            detectedBranch: parsed.branchName,
            detectedSemester: parsed.semester,
            customBranches: ref
                .read(settingsProvider.notifier)
                .getCustomBranches(),
            isCollegeEmail: parsed.isCollegeEmail,
          ),
        );
        if (!mounted) return;
        if (selection != null) {
          if (selection.isCustomBranch) {
            await ref
                .read(settingsProvider.notifier)
                .addCustomBranch(selection.branch);
          }
          chosenBranch = selection.branch;
          chosenSemester = selection.semesterLabel;
        }
      }

      await ref
          .read(settingsProvider.notifier)
          .updateProfile(
            name: _nameController.text.trim(),
            branch: chosenBranch,
            currentSemester: chosenSemester,
            isCollegeEmail: parsed.isCollegeEmail ? true : null,
          );

      if (!mounted) return;
      widget.onSaving?.call(false);
      setState(() => _isLoading = false);
      widget.onComplete();
    } catch (e) {
      if (mounted) {
        widget.onSaving?.call(false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Set up your profile',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Tell us a little bit about yourself.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xxl),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    hintText: 'e.g. John Doe',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Please enter your name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.xxl),
                FilledButton(
                  onPressed: _isLoading ? null : _submit,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Continue'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
