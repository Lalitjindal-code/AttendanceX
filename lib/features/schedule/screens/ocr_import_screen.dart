import '../../../core/errors/app_exception.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/enums/day_of_week.dart';
import '../../../core/enums/lecture_type.dart';
import '../../../core/theme/app_color_scheme.dart';
import '../../../database/collections/schedule_collection.dart';
import '../../../engines/subject_validator.dart';
import '../../settings/providers/semester_provider.dart';
import '../../settings/providers/settings_provider.dart';
import '../../subjects/providers/subject_providers.dart';
import '../../../database/collections/subject_collection.dart';
import '../providers/schedule_providers.dart';
import '../services/ocr_timetable_service.dart';
import 'timetable_qr_screen.dart';

class OcrImportScreen extends ConsumerStatefulWidget {
  const OcrImportScreen({super.key});

  @override
  ConsumerState<OcrImportScreen> createState() => _OcrImportScreenState();
}

class _OcrImportScreenState extends ConsumerState<OcrImportScreen> {
  File? _selectedImage;
  bool _isProcessing = false;
  bool _isSaving = false;
  String? _rawText;
  // Editable list state
  late List<_EditableEntry> _editableEntries;

  @override
  void initState() {
    super.initState();
    _editableEntries = [];
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 90,
      maxWidth: 2000,
    );
    if (picked == null) return;

    setState(() {
      _selectedImage = File(picked.path);
      _rawText = null;
    });

    await _runOcr();
  }

  Future<void> _runOcr() async {
    if (_selectedImage == null) return;
    setState(() => _isProcessing = true);

    try {
      final parsed =
          await OcrTimetableService.parseImageAdvanced(_selectedImage!);

      // We still want to extract raw text for the error display fallback
      final text = await OcrTimetableService.extractText(_selectedImage!);

      final subjects = ref.read(subjectsProvider).valueOrNull ?? [];
      setState(() {
        _rawText = text;
        _editableEntries = parsed.map((e) {
          final match = _matchExistingSubject(e, subjects);
          return _EditableEntry.fromParsed(e, matchedSubjectId: match?.id);
        }).toList();
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OCR failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Subject? _matchExistingSubject(
      ParsedScheduleEntry entry, List<Subject> subjects) {
    final target = SubjectValidator.normalizeName(entry.subjectName).toLowerCase();
    final code = entry.subjectCode?.toLowerCase();
    for (final s in subjects) {
      final sName = s.name.toLowerCase();
      if (sName == target) return s;
      if (code != null && code.isNotEmpty && sName.contains(code)) return s;
    }
    return null;
  }

  Future<void> _saveSchedules({bool shareQrAfter = false}) async {
    final semester = ref.read(semesterStateProvider);
    if (semester == null) return;

    if (_isSaving) return;
    final selected = _editableEntries.where((e) => e.isSelected).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one class to import.')),
      );
      return;
    }
    setState(() => _isSaving = true);

    final subjects = List<Subject>.from(
        ref.read(subjectsProvider).valueOrNull ?? const <Subject>[]);
    final subjectRepo = ref.read(subjectRepositoryProvider);
    final scheduleRepo = ref.read(scheduleRepositoryProvider);
    final defaultGoal = ref.read(settingsProvider).defaultGoalPercentage;
    final createdByKey = <String, int>{};
    var colorIndex = subjects.length;
    var createdSubjectsCount = 0;

    final batch = <Schedule>[];

    try {
      for (final entry in selected) {
        var subjectId = entry.matchedSubjectId;
        if (subjectId == null || !subjects.any((s) => s.id == subjectId)) {
          final cleanName =
              SubjectValidator.normalizeName(entry.subjectName).isEmpty
                  ? (entry.subjectCode ?? 'Subject')
                  : SubjectValidator.normalizeName(entry.subjectName);
          final key = cleanName.toLowerCase();

          final existing = subjects
              .where((s) => s.name.toLowerCase() == key)
              .firstOrNull;
          if (existing != null) {
            subjectId = existing.id;
          } else if (createdByKey.containsKey(key)) {
            subjectId = createdByKey[key]!;
          } else {
            final color = AppColorScheme
                .subjectColors[colorIndex % AppColorScheme.subjectColors.length];
            colorIndex++;
            final newSubject = Subject()
              ..semesterId = semester.id
              ..name = cleanName.length > 60
                  ? cleanName.substring(0, 60)
                  : cleanName
              ..facultyName = entry.faculty
              ..colorValue = color.toARGB32()
              ..goalPercentage = defaultGoal
              ..minimumPercentage = defaultGoal;
            await subjectRepo.create(newSubject);
            subjectId = newSubject.id;
            createdByKey[key] = subjectId;
            subjects.add(newSubject);
            createdSubjectsCount++;
          }
        }

        final schedule = Schedule()
          ..semesterId = semester.id
          ..subjectId = subjectId
          ..dayOfWeek = entry.dayOfWeek
          ..startTime = entry.startTime
          ..endTime = entry.endTime
          ..room = entry.room
          ..type = entry.type
          ..order = 0;

        batch.add(schedule);
      }

      await scheduleRepo.importClasses(batch);
      if (!mounted) return;
      final msg = createdSubjectsCount > 0
          ? 'Created $createdSubjectsCount subjects & added ${batch.length} classes.'
          : 'Added ${batch.length} classes.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      if (shareQrAfter) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const TimetableQrScreen()),
        );
      } else {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is AppException
                ? e.message
                : 'Import failed. No classes added.')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _addManualEntry() {
    setState(() {
      _editableEntries.add(_EditableEntry(
        isSelected: true,
        subjectName: 'New Subject',
        dayOfWeek: 1,
        startTime: '09:00',
        endTime: '10:00',
      ));
      // if error was showing, clear it so we can see the list
      _rawText ??= '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(subjectsProvider).valueOrNull ?? [];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Import Timetable from Photo'),
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_editableEntries.isNotEmpty) ...[
            IconButton(
              tooltip: 'Save & Share as QR',
              onPressed: _isSaving
                  ? null
                  : () => _saveSchedules(shareQrAfter: true),
              icon: const Icon(Icons.qr_code_2_rounded),
            ),
            TextButton.icon(
              onPressed: _isSaving ? null : () => _saveSchedules(),
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save_rounded),
              label: const Text('Save'),
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Step 1 — Pick Image
            _buildStepCard(
              step: '1',
              title: 'Choose Timetable Photo',
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('Camera'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('Gallery'),
                    ),
                  ),
                ],
              ),
            ),

            // Preview selected image
            if (_selectedImage != null) ...[
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  _selectedImage!,
                  height: 200,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.lg),

            // Processing indicator
            if (_isProcessing) ...[
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: AppSpacing.sm),
              const Center(
                  child: Text('Extracting text from image...',
                      style: TextStyle(color: Colors.grey))),
              const SizedBox(height: AppSpacing.lg),
            ],

            // Step 2 — Parsed Results
            if (_editableEntries.isNotEmpty) ...[
              _buildStepCard(
                step: '2',
                title: 'Review & Match Subjects',
                subtitle:
                    'Match detected class names to your subjects and select which to save.',
                child: Column(
                  children: _editableEntries.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final e = entry.value;
                    return _ParsedEntryTile(
                      entry: e,
                      subjects: subjects,
                      onChanged: (updated) {
                        setState(() => _editableEntries[idx] = updated);
                      },
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton.icon(
                onPressed: _addManualEntry,
                icon: const Icon(Icons.add_circle_outline_rounded),
                label: const Text('Add Entry Manually'),
              ),
            ] else if (!_isProcessing && _rawText != null) ...[
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        color: theme.colorScheme.error, size: 40),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Could not detect schedule entries',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: theme.colorScheme.onErrorContainer),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Make sure the image is clear and includes day names (Mon, Tue...) and times (9:00-10:00). Try retaking the photo.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer
                              .withValues(alpha: 0.8)),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      onPressed: _addManualEntry,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Manually Instead'),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStepCard({
    required String step,
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: theme.colorScheme.primary,
                child: Text(step,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(title,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.only(left: 30),
              child: Text(subtitle,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _EditableEntry {
  bool isSelected;
  String subjectName;
  String? subjectCode;
  int dayOfWeek;
  String startTime;
  String endTime;
  String? room;
  String? faculty;
  LectureType type;
  int? matchedSubjectId;

  _EditableEntry({
    required this.isSelected,
    required this.subjectName,
    this.subjectCode,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.room,
    this.faculty,
    this.type = LectureType.lecture,
    this.matchedSubjectId,
  });

  factory _EditableEntry.fromParsed(
    ParsedScheduleEntry e, {
    int? matchedSubjectId,
  }) {
    return _EditableEntry(
      isSelected: true,
      subjectName: e.subjectName,
      subjectCode: e.subjectCode,
      dayOfWeek: e.dayOfWeek,
      startTime: e.startTime,
      endTime: e.endTime,
      room: e.room,
      faculty: e.faculty,
      type: e.type,
      matchedSubjectId: matchedSubjectId,
    );
  }

  _EditableEntry copyWith({
    bool? isSelected,
    String? subjectName,
    String? subjectCode,
    int? dayOfWeek,
    String? startTime,
    String? endTime,
    String? room,
    String? faculty,
    LectureType? type,
    int? matchedSubjectId,
    bool clearMatchedSubject = false,
  }) {
    return _EditableEntry(
      isSelected: isSelected ?? this.isSelected,
      subjectName: subjectName ?? this.subjectName,
      subjectCode: subjectCode ?? this.subjectCode,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      room: room ?? this.room,
      faculty: faculty ?? this.faculty,
      type: type ?? this.type,
      matchedSubjectId:
          clearMatchedSubject ? null : (matchedSubjectId ?? this.matchedSubjectId),
    );
  }
}

class _ParsedEntryTile extends StatelessWidget {
  final _EditableEntry entry;
  final List<Subject> subjects;
  final ValueChanged<_EditableEntry> onChanged;

  const _ParsedEntryTile({
    required this.entry,
    required this.subjects,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: entry.isSelected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.3)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: entry.isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.5)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: entry.isSelected,
                onChanged: (v) => onChanged(entry.copyWith(isSelected: v)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.subjectName,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        // Day Dropdown
                        DropdownButton<int>(
                          value: entry.dayOfWeek,
                          isDense: true,
                          underline: const SizedBox(),
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold),
                          items: DayOfWeek.weekdays
                              .map((d) => DropdownMenuItem(
                                    value: d.value,
                                    child: Text(d.shortLabel),
                                  ))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              onChanged(entry.copyWith(dayOfWeek: val));
                            }
                          },
                        ),
                        const Text('•'),
                        // Start Time
                        InkWell(
                          onTap: () async {
                            final parts = entry.startTime.split(':');
                            final time = TimeOfDay(
                                hour: int.tryParse(parts[0]) ?? 9,
                                minute: int.tryParse(parts[1]) ?? 0);
                            final newTime = await showTimePicker(
                                context: context, initialTime: time);
                            if (newTime != null) {
                              final hh =
                                  newTime.hour.toString().padLeft(2, '0');
                              final mm =
                                  newTime.minute.toString().padLeft(2, '0');
                              onChanged(entry.copyWith(startTime: '$hh:$mm'));
                            }
                          },
                          child: Text(
                            entry.startTime,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                decoration: TextDecoration.underline),
                          ),
                        ),
                        const Text('–'),
                        // End Time
                        InkWell(
                          onTap: () async {
                            final parts = entry.endTime.split(':');
                            final time = TimeOfDay(
                                hour: int.tryParse(parts[0]) ?? 10,
                                minute: int.tryParse(parts[1]) ?? 0);
                            final newTime = await showTimePicker(
                                context: context, initialTime: time);
                            if (newTime != null) {
                              final hh =
                                  newTime.hour.toString().padLeft(2, '0');
                              final mm =
                                  newTime.minute.toString().padLeft(2, '0');
                              onChanged(entry.copyWith(endTime: '$hh:$mm'));
                            }
                          },
                          child: Text(
                            entry.endTime,
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                decoration: TextDecoration.underline),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // Subject matcher dropdown (null = auto-create new subject)
          DropdownButtonFormField<int?>(
            decoration: InputDecoration(
              labelText: 'Subject (auto-creates if new)',
              labelStyle: TextStyle(
                  fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              isDense: true,
            ),
            isExpanded: true,
            initialValue: entry.matchedSubjectId,
            items: [
              DropdownMenuItem<int?>(
                value: null,
                child: Text(
                  'Create new: ${entry.subjectName}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ...subjects.map((s) => DropdownMenuItem<int?>(
                    value: s.id,
                    child: Text(s.name,
                        style: const TextStyle(fontSize: 13),
                        overflow: TextOverflow.ellipsis),
                  )),
            ],
            onChanged: (val) => onChanged(
              val == null
                  ? entry.copyWith(clearMatchedSubject: true)
                  : entry.copyWith(matchedSubjectId: val),
            ),
          ),
        ],
      ),
    );
  }
}
