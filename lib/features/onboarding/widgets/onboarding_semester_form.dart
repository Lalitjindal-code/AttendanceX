import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_spacing.dart';
import '../../settings/providers/semester_provider.dart';
import '../../college/providers/college_auth_provider.dart';
import '../../college/data/college_data.dart';
import '../../../scripts/import_aids_1st_sem.dart';
import '../../../scripts/aiads_3rd_sem_script.dart';
import '../../../scripts/cse_blockchain_1st_sem_script.dart';
import '../../settings/providers/settings_provider.dart';
import '../../settings/utils/semester_auto_advance.dart';
import '../../profile/providers/active_profile_provider.dart';

class OnboardingSemesterForm extends ConsumerStatefulWidget {
  final VoidCallback onComplete;
  final ValueChanged<bool>? onSaving;
  final VoidCallback? onImported;

  const OnboardingSemesterForm({
    super.key,
    required this.onComplete,
    this.onSaving,
    this.onImported,
  });

  @override
  ConsumerState<OnboardingSemesterForm> createState() =>
      _OnboardingSemesterFormState();
}

class _OnboardingSemesterFormState
    extends ConsumerState<OnboardingSemesterForm> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController(text: 'Semester 1');
  DateTime? _selectedDate;
  final _dateFormatter = DateFormat('MMMM d, yyyy');
  bool _isLoading = false;
  bool _useTemplate = false;
  int _selectedSemester = 1;
  String _selectedBranch = CollegeData.branches.first;
  bool _preConfirmed = false;
  bool _didPrefill = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didPrefill) return;
    _didPrefill = true;
    try {
      final profile = ref.read(activeProfileStreamProvider).valueOrNull;
      final branch = profile?.branch?.trim();
      final semNum = SemesterAutoAdvance.parseSemesterNumber(
        profile?.currentSemester,
      );
      if (branch != null && branch.isNotEmpty && semNum != null) {
        _selectedBranch = branch;
        _selectedSemester = semNum.clamp(1, 8);
        _preConfirmed = true;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool _isAiads(String branch) =>
      branch == 'AIADS' || branch == 'AI & Data Science';
  bool _isBlockchain(String branch) =>
      branch == 'BCT (Blockchain Technology)' || branch == 'CSE (Blockchain)';

  bool _isAvailable(int? sem, String branch) {
    if (sem == 1 && _isAiads(branch)) return true;
    if (sem == 3 && _isAiads(branch)) return true;
    if (sem == 1 && _isBlockchain(branch)) return true;
    return false;
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(DateTime.now().year - 5),
      lastDate: DateTime(DateTime.now().year + 5),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: Theme.of(context).colorScheme.primary,
              onPrimary: Theme.of(context).colorScheme.onPrimary,
              surface: Theme.of(context).colorScheme.surfaceContainerHigh,
              onSurface: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    if (_isLoading) return;
    widget.onSaving?.call(true);
    setState(() => _isLoading = true);

    try {
      final isCollegeUser = ref.read(isCollegeUserProvider);
      final name = (isCollegeUser || _preConfirmed)
          ? 'Semester $_selectedSemester - $_selectedBranch'
          : _nameController.text.trim();

      // Only write branch/semester when the user selected them on this step.
      if (isCollegeUser && !_preConfirmed) {
        await ref
            .read(settingsProvider.notifier)
            .updateProfile(
              branch: _selectedBranch,
              currentSemester: 'Semester $_selectedSemester',
            );
      }

      await ref
          .read(semesterStateProvider.notifier)
          .updateSemester(name, _selectedDate ?? DateTime.now());

      final importing =
          (isCollegeUser || _preConfirmed) &&
          _useTemplate &&
          _isAvailable(_selectedSemester, _selectedBranch);
      if (importing) {
        final goal = ref.read(settingsProvider).defaultGoalPercentage;
        if (_selectedSemester == 1 && _isAiads(_selectedBranch)) {
          await ImportAids1stSem.run(onboardingGoal: goal);
        } else if (_selectedSemester == 3 && _isAiads(_selectedBranch)) {
          await ImportTimetableAiads3rdSem.run(onboardingGoal: goal);
        } else if (_selectedSemester == 1 && _isBlockchain(_selectedBranch)) {
          await ImportTimetableCseBlockchain1stSem.run(onboardingGoal: goal);
        }
      }

      if (!mounted) return;
      widget.onSaving?.call(false);
      setState(() => _isLoading = false);
      if (importing) {
        (widget.onImported ?? widget.onComplete)();
      } else {
        widget.onComplete();
      }
    } catch (e) {
      if (mounted) {
        widget.onSaving?.call(false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is StateError && e.message == 'existing-schedule'
                  ? 'Classes already exist. Uncheck the college timetable to keep them and continue.'
                  : 'Could not save your semester. Please try again.',
            ),
          ),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                  'Set up your semester',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  _preConfirmed
                      ? 'Confirm your semester start date to continue.'
                      : 'Choose your semester and when it started.',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xxl),
                if (_preConfirmed) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.4,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '$_selectedBranch · Semester $_selectedSemester',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isAvailable(_selectedSemester, _selectedBranch)) ...[
                    const SizedBox(height: AppSpacing.md),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _useTemplate,
                      onChanged: (v) =>
                          setState(() => _useTemplate = v ?? false),
                      title: const Text('Use the college timetable'),
                      subtitle: const Text(
                        'For an empty timetable only. Leave unchecked to import a QR or add subjects yourself.',
                      ),
                    ),
                  ],
                ] else if (ref.watch(isCollegeUserProvider)) ...[
                  DropdownButtonFormField<int>(
                    isExpanded: true,
                    initialValue: _selectedSemester,
                    decoration: const InputDecoration(
                      labelText: 'Semester',
                      prefixIcon: Icon(Icons.school_outlined),
                    ),
                    items: CollegeData.semesters
                        .map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text('Semester $s'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) => setState(() {
                      _useTemplate = false;
                      _selectedSemester = val!;
                    }),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _selectedBranch,
                    decoration: const InputDecoration(
                      labelText: 'Branch',
                      prefixIcon: Icon(Icons.class_outlined),
                    ),
                    items: CollegeData.branches.map((b) {
                      final isAvailable = _isAvailable(_selectedSemester, b);
                      return DropdownMenuItem(
                        value: b,
                        child: Text(
                          isAvailable ? '$b (Available)' : b,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) => setState(() {
                      _useTemplate = false;
                      _selectedBranch = val!;
                    }),
                  ),
                  if (_isAvailable(_selectedSemester, _selectedBranch))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _useTemplate,
                      onChanged: (v) =>
                          setState(() => _useTemplate = v ?? false),
                      title: const Text('Use the college timetable'),
                      subtitle: const Text(
                        'For an empty timetable only. Leave unchecked to import a QR or add subjects yourself.',
                      ),
                    ),
                ] else ...[
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Semester Name',
                      hintText: 'e.g. Semester 1',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
                    ),
                    textCapitalization: TextCapitalization.words,
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Please enter a name';
                      }
                      return null;
                    },
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                InkWell(
                  onTap: _selectDate,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Start Date (Optional)',
                      prefixIcon: Icon(Icons.date_range_outlined),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _selectedDate == null
                              ? 'Not set'
                              : _dateFormatter.format(_selectedDate!),
                          style: theme.textTheme.bodyLarge,
                        ),
                        Icon(
                          Icons.arrow_drop_down,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                FilledButton(
                  onPressed: _isLoading ? null : _submit,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          'Next',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
