import 'package:flutter/material.dart';
import '../utils/sati_email_parser.dart';

/// Result returned from [SatiBranchSemesterDialog].
class BranchSemesterSelection {
  const BranchSemesterSelection({
    required this.branch,
    required this.semester,
    this.isCustomBranch = false,
  });

  final String branch;
  final int semester;
  final bool isCustomBranch;

  String get semesterLabel => SatiEmailParser.semesterLabel(semester);
}

/// Interactive confirmation / manual selection dialog for branch & semester.
///
/// - When [detectedBranch] and [detectedSemester] are provided, starts in a
///   confirm step showing the detected details with an **Edit** button.
/// - Otherwise (or after tapping **Edit**), shows the 12 canonical branches,
///   any [customBranches], a **Create new branch** option, and a 1..8
///   semester selector so the user is never stuck.
class SatiBranchSemesterDialog extends StatefulWidget {
  const SatiBranchSemesterDialog({
    super.key,
    this.detectedBranch,
    this.detectedSemester,
    this.customBranches = const [],
    this.isCollegeEmail = false,
  });

  final String? detectedBranch;
  final int? detectedSemester;
  final List<String> customBranches;
  final bool isCollegeEmail;

  @override
  State<SatiBranchSemesterDialog> createState() =>
      _SatiBranchSemesterDialogState();
}

class _SatiBranchSemesterDialogState extends State<SatiBranchSemesterDialog> {
  static const String _createNewSentinel = '__create_new_branch__';

  late bool _confirmMode;
  late String _selectedBranch;
  late int _selectedSemester;
  bool _creatingCustom = false;
  final _customController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final hasDetected =
        widget.detectedBranch != null && widget.detectedSemester != null;
    _confirmMode = hasDetected;
    _selectedBranch =
        widget.detectedBranch ?? SatiEmailParser.canonicalBranches.first;
    _selectedSemester = (widget.detectedSemester ?? 1).clamp(1, 8);
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  List<String> get _allBranches {
    final seen = <String>{};
    final out = <String>[];
    for (final b in [
      ...SatiEmailParser.canonicalBranches,
      ...widget.customBranches,
      if (widget.detectedBranch != null) widget.detectedBranch!,
    ]) {
      final t = b.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) {
        out.add(t);
      }
    }
    return out;
  }

  void _submit() {
    if (_creatingCustom) {
      final custom = _customController.text.trim();
      if (custom.isEmpty) {
        setState(() => _error = 'Enter a branch name.');
        return;
      }
      Navigator.pop(
        context,
        BranchSemesterSelection(
          branch: custom,
          semester: _selectedSemester,
          isCustomBranch: true,
        ),
      );
      return;
    }

    Navigator.pop(
      context,
      BranchSemesterSelection(
        branch: _selectedBranch,
        semester: _selectedSemester,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (_confirmMode) {
      return AlertDialog(
        title: const Text('Confirm your details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.isCollegeEmail
                  ? 'We detected these details from your SATI email:'
                  : 'Please confirm your branch and semester:',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Branch',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _selectedBranch,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Semester',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    SatiEmailParser.semesterLabel(_selectedSemester),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => _confirmMode = false),
            child: const Text('Edit'),
          ),
          FilledButton(onPressed: _submit, child: const Text('Confirm')),
        ],
      );
    }

    final branches = _allBranches;
    final dropdownValue = _creatingCustom
        ? _createNewSentinel
        : (branches.contains(_selectedBranch)
              ? _selectedBranch
              : branches.first);

    return AlertDialog(
      scrollable: true,
      title: const Text('Select branch & semester'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: dropdownValue,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Branch'),
            items: [
              for (final b in branches)
                DropdownMenuItem(value: b, child: Text(b)),
              const DropdownMenuItem(
                value: _createNewSentinel,
                child: Text('+ Create new branch'),
              ),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _error = null;
                if (value == _createNewSentinel) {
                  _creatingCustom = true;
                } else {
                  _creatingCustom = false;
                  _selectedBranch = value;
                }
              });
            },
          ),
          if (_creatingCustom) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _customController,
              decoration: InputDecoration(
                labelText: 'New branch name',
                hintText: 'e.g. Robotics & Automation',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _selectedSemester,
            decoration: const InputDecoration(labelText: 'Semester'),
            items: [
              for (var s = 1; s <= 8; s++)
                DropdownMenuItem(
                  value: s,
                  child: Text(SatiEmailParser.semesterLabel(s)),
                ),
            ],
            onChanged: (value) {
              if (value != null) {
                setState(() => _selectedSemester = value);
              }
            },
          ),
        ],
      ),
      actions: [FilledButton(onPressed: _submit, child: const Text('Save'))],
    );
  }
}
