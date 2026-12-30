import '../../../core/widgets/app_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ads/interstitial_ad_manager.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/errors/app_exception.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../database/repositories/subject_repository.dart';
import '../../../engines/subject_validator.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/subject_providers.dart';
import '../widgets/subject_color_picker.dart';

class SubjectFormSheet extends ConsumerStatefulWidget {
  final int? subjectId;

  const SubjectFormSheet({super.key, this.subjectId});

  @override
  ConsumerState<SubjectFormSheet> createState() => _SubjectFormSheetState();
}

class _SubjectFormSheetState extends ConsumerState<SubjectFormSheet> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _facultyNameController = TextEditingController();
  final _facultyEmailController = TextEditingController();
  final _facultyPhoneController = TextEditingController();
  final _creditsController = TextEditingController(text: '3');
  final _goalController = TextEditingController(text: '75.0');
  final _notesController = TextEditingController();
  int _selectedColor = SubjectColorPicker.defaultColors[0];

  bool _isLoading = false;
  String? _error;
  Subject? _existingSubject;
  int? _semesterId;

  @override
  void initState() {
    super.initState();
    _semesterId = ref.read(semesterStateProvider)?.id;
    _goalController.text = ref
        .read(settingsProvider)
        .defaultGoalPercentage
        .toString();
    if (widget.subjectId != null) {
      _loadSubject();
    }
  }

  Future<void> _loadSubject() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final subject = await ref
          .read(subjectRepositoryProvider)
          .getById(widget.subjectId!);
      if (!mounted) return;
      if (subject == null || subject.semesterId != _semesterId) {
        throw StateError('Missing subject');
      }
      _existingSubject = subject;
      _nameController.text = subject.name;
      _facultyNameController.text = subject.facultyName ?? '';
      _facultyEmailController.text = subject.facultyEmail ?? '';
      _facultyPhoneController.text = subject.facultyPhone ?? '';
      _creditsController.text = subject.credits.toString();
      _goalController.text = subject.goalPercentage.toString();
      _notesController.text = subject.notes ?? '';
      _selectedColor = subject.colorValue;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Subject unavailable.')));
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _facultyNameController.dispose();
    _facultyEmailController.dispose();
    _facultyPhoneController.dispose();
    _creditsController.dispose();
    _goalController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? _validateOptionalEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return null;
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v);
    return ok ? null : 'Enter a valid email address';
  }

  Future<void> _save() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });
    final repo = ref.read(subjectRepositoryProvider);

    final subject = _existingSubject ?? Subject();
    subject.name = _nameController.text;
    subject.facultyName = _facultyNameController.text.trim().isEmpty
        ? null
        : _facultyNameController.text.trim();
    subject.facultyEmail = _facultyEmailController.text.trim().isEmpty
        ? null
        : _facultyEmailController.text.trim();
    subject.facultyPhone = _facultyPhoneController.text.trim().isEmpty
        ? null
        : _facultyPhoneController.text.trim();
    subject.credits = int.parse(_creditsController.text.trim());
    subject.goalPercentage = double.parse(_goalController.text.trim());
    subject.notes = _notesController.text.trim().isEmpty
        ? null
        : _notesController.text.trim();
    subject.colorValue = _selectedColor;

    final activeSemester = ref.read(semesterStateProvider);
    if (activeSemester == null || activeSemester.id != _semesterId) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No active semester selected')),
        );
      }
      return;
    }

    try {
      if (widget.subjectId == null) {
        subject.semesterId = activeSemester.id;
        await repo.create(subject);
      } else {
        await repo.update(subject);
      }
      if (!mounted) return;
      ref.invalidate(subjectProvider(subject.id));
      InterstitialAdManager.instance.showAdIfAvailable(
        feature: 'subject_save',
        onNavigation: () {
          if (mounted) Navigator.of(context).pop();
        },
      );
    } on AppException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not save subject.';
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<SubjectDeletionImpact?> _impact() async {
    try {
      return await ref
          .read(subjectRepositoryProvider)
          .getDeletionImpact(widget.subjectId!);
    } catch (_) {
      return null;
    }
  }

  Future<void> _delete() async {
    if (widget.subjectId == null) return;

    final repo = ref.read(subjectRepositoryProvider);
    final impact = await _impact();
    if (impact == null) {
      if (mounted) setState(() => _error = 'Could not check linked records.');
      return;
    }

    if (!mounted) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: appDialogTitle(
          context,
          icon: Icons.delete_outline_rounded,
          title: 'Delete subject?',
          destructive: true,
        ),
        content: Text(
          'This subject contains:\n\n'
          '• ${impact.schedulesCount} schedule entries\n'
          '• ${impact.attendancesCount} attendance records\n'
          '• ${impact.historyCount} attendance history records\n'
          '• ${impact.tasksCount} academic tasks\n\n'
          'This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (mounted &&
        confirm == true &&
        ref.read(semesterStateProvider)?.id == _semesterId) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
      try {
        await repo.deletePermanently(widget.subjectId!);
      } catch (_) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not delete subject.')),
          );
        }
        return;
      }
      if (mounted) Navigator.of(context).pop();
    }
  }

  Widget _sectionCard(BuildContext context, {required Widget child}) {
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final isEditing = widget.subjectId != null;
    final stack =
        MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(16) > 19;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final selectedColorObj = Color(_selectedColor);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: c.outlineVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: selectedColorObj.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selectedColorObj.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 20,
                      color: selectedColorObj,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEditing ? 'Edit Subject' : 'Add Subject',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          isEditing
                              ? 'Update course details and target'
                              : 'Set up course name, goal & faculty',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isEditing)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded),
                      tooltip: 'Delete Subject',
                      color: c.error,
                      onPressed: _isLoading ? null : _delete,
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.outlineVariant.withValues(alpha: 0.6)),
            if (_error != null)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: c.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            Flexible(
              child: _isLoading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.xxl),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _sectionCard(
                              context,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Course Details',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _nameController,
                                    decoration: const InputDecoration(
                                      labelText: 'Subject Name *',
                                      hintText: 'e.g. Data Structures',
                                      prefixIcon: Icon(Icons.menu_book_rounded),
                                    ),
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    validator: SubjectValidator.validateName,
                                  ),
                                  const SizedBox(height: 14),
                                  Flex(
                                    direction: stack
                                        ? Axis.vertical
                                        : Axis.horizontal,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        flex: stack ? 0 : 1,
                                        fit: stack
                                            ? FlexFit.loose
                                            : FlexFit.tight,
                                        child: TextFormField(
                                          controller: _creditsController,
                                          decoration: const InputDecoration(
                                            labelText: 'Credits *',
                                            prefixIcon: Icon(
                                              Icons.star_outline_rounded,
                                            ),
                                          ),
                                          keyboardType: TextInputType.number,
                                          validator:
                                              SubjectValidator.validateCredits,
                                          textInputAction: TextInputAction.next,
                                        ),
                                      ),
                                      SizedBox(
                                        width: stack ? 0 : 12,
                                        height: stack ? 14 : 0,
                                      ),
                                      Flexible(
                                        flex: stack ? 0 : 1,
                                        fit: stack
                                            ? FlexFit.loose
                                            : FlexFit.tight,
                                        child: TextFormField(
                                          controller: _goalController,
                                          decoration: const InputDecoration(
                                            labelText: 'Goal % *',
                                            prefixIcon: Icon(
                                              Icons.track_changes_rounded,
                                            ),
                                          ),
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          validator:
                                              SubjectValidator.validateGoal,
                                          textInputAction: TextInputAction.next,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      for (final g in [70, 75, 80, 85])
                                        ActionChip(
                                          label: Text('$g%'),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () {
                                            setState(() {
                                              _goalController.text = '$g.0';
                                            });
                                          },
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    'Accent Color',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: c.onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 10),
                                  SubjectColorPicker(
                                    selectedColor: _selectedColor,
                                    onColorSelected: (color) =>
                                        setState(() => _selectedColor = color),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            _sectionCard(
                              context,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Faculty Details (Optional)',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _facultyNameController,
                                    decoration: const InputDecoration(
                                      labelText: 'Faculty Name',
                                      prefixIcon: Icon(Icons.person_outline),
                                    ),
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _facultyEmailController,
                                    decoration: const InputDecoration(
                                      labelText: 'Faculty Email',
                                      prefixIcon: Icon(Icons.email_outlined),
                                    ),
                                    keyboardType: TextInputType.emailAddress,
                                    validator: _validateOptionalEmail,
                                    textInputAction: TextInputAction.next,
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _facultyPhoneController,
                                    decoration: const InputDecoration(
                                      labelText: 'Faculty Phone',
                                      prefixIcon: Icon(Icons.phone_outlined),
                                    ),
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.next,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            _sectionCard(
                              context,
                              child: TextFormField(
                                controller: _notesController,
                                decoration: const InputDecoration(
                                  labelText: 'Notes (Optional)',
                                  hintText: 'Syllabus, room, or textbook info',
                                  prefixIcon: Icon(Icons.notes_rounded),
                                ),
                                maxLines: 2,
                                maxLength: 300,
                                validator: SubjectValidator.validateNotes,
                                textInputAction: TextInputAction.done,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(
                  top: BorderSide(
                    color: c.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isLoading
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _isLoading ? null : _save,
                        child: Text(
                          isEditing ? 'Save Changes' : 'Save Subject',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Helper function to show the subject form as a bottom sheet
Future<void> showSubjectFormSheet(BuildContext context, {int? subjectId}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => SubjectFormSheet(subjectId: subjectId),
  );
}
