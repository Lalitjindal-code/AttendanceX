import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/extensions/attendance_status_extension.dart';
import '../../../core/widgets/account_widgets.dart';
import '../../../database/collections/attendance_history_collection.dart';
import '../../attendance/providers/attendance_providers.dart';

final subjectHistoryProvider = StreamProvider.autoDispose
    .family<List<AttendanceHistory>, (int, int)>(
      (ref, ids) => ref
          .watch(attendanceRepositoryProvider)
          .watchHistoryBySubject(ids.$1, ids.$2),
    );

class AttendanceHistoryView extends ConsumerStatefulWidget {
  const AttendanceHistoryView({
    super.key,
    required this.subjectId,
    required this.semesterId,
    required this.subjectName,
  });
  final int subjectId, semesterId;
  final String subjectName;
  @override
  ConsumerState<AttendanceHistoryView> createState() => _HistoryState();
}

class _HistoryState extends ConsumerState<AttendanceHistoryView> {
  AttendanceStatus? selected;
  DateTimeRange? range;
  String label(AttendanceStatus? status) => switch (status) {
    null => 'All',
    AttendanceStatus.gt => 'GT',
    _ => toBeginningOfSentenceCase(status.name),
  };
  Future<void> pick() async {
    final result = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      initialDateRange: range,
      helpText: 'Select class dates',
    );
    if (mounted && result != null) {
      setState(() => range = result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = subjectHistoryProvider((
      widget.semesterId,
      widget.subjectId,
    ));
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Attendance history'),
        ),
        actions: [
          IconButton(
            tooltip: 'Filter dates',
            onPressed: pick,
            icon: const Icon(Icons.date_range),
          ),
        ],
      ),
      body: ref
          .watch(source)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => Center(
              child: FilledButton(
                onPressed: () => ref.invalidate(source),
                child: const Text('Retry history'),
              ),
            ),
            data: (records) {
              final items =
                  records.where((r) {
                    final day = DateUtils.dateOnly(r.date);
                    return (selected == null || r.newStatus == selected) &&
                        (range == null ||
                            (!day.isBefore(range!.start) &&
                                !day.isAfter(range!.end)));
                  }).toList()..sort((a, b) {
                    final day = b.date.compareTo(a.date);
                    return day != 0 ? day : b.changedAt.compareTo(a.changedAt);
                  });
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                itemCount: items.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AccountBanner(
                          scene: CardScene.campus,
                          label: 'Subject history',
                          title: widget.subjectName,
                          detail:
                              '${items.length} status ${items.length == 1 ? "change" : "changes"} · By class date',
                          leading: const Icon(
                            Icons.history_rounded,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final value in <AttendanceStatus?>{
                              null,
                              ...records.map((e) => e.newStatus),
                              selected,
                            })
                              Builder(
                                builder: (context) {
                                  final isSel = selected == value;
                                  final ink =
                                      value?.inkColor(t.brightness) ??
                                      t.colorScheme.primary;
                                  final tint =
                                      value?.containerColor(t.brightness) ??
                                      t.colorScheme.surfaceContainerLow;
                                  final selFg =
                                      ThemeData.estimateBrightnessForColor(
                                            ink,
                                          ) ==
                                          Brightness.dark
                                      ? Colors.white
                                      : Colors.black;
                                  return ChoiceChip(
                                    showCheckmark: false,
                                    avatar: value == null
                                        ? null
                                        : Icon(
                                            value.icon,
                                            size: 15,
                                            color: isSel ? selFg : ink,
                                          ),
                                    backgroundColor: tint,
                                    selectedColor: ink,
                                    side: BorderSide(
                                      color: isSel
                                          ? ink
                                          : ink.withValues(alpha: 0.3),
                                    ),
                                    label: Text(
                                      label(value),
                                      style: t.textTheme.labelMedium?.copyWith(
                                        color: isSel
                                            ? selFg
                                            : value == null
                                            ? t.colorScheme.onSurface
                                            : ink,
                                      ),
                                    ),
                                    selected: isSel,
                                    onSelected: (on) => setState(
                                      () => selected = on ? value : null,
                                    ),
                                  );
                                },
                              ),
                            if (range != null)
                              InputChip(
                                label: Text(
                                  '${DateFormat.yMMMd().format(range!.start)} – ${DateFormat.yMMMd().format(range!.end)}',
                                ),
                                onDeleted: () => setState(() => range = null),
                              ),
                          ],
                        ),
                        if (items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 36),
                            child: Text(
                              records.isEmpty
                                  ? 'No recorded changes yet.'
                                  : 'No changes match these filters.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                      ],
                    );
                  }
                  final r = items[i - 1];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (i == 1 ||
                          !DateUtils.isSameDay(items[i - 2].date, r.date))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 18, 0, 6),
                          child: Text(
                            DateFormat('EEE, d MMM yyyy').format(r.date),
                            style: t.textTheme.titleSmall,
                          ),
                        ),
                      Builder(
                        builder: (context) {
                          final ink = r.newStatus.inkColor(t.brightness);
                          final tint = r.newStatus.containerColor(t.brightness);
                          return Card(
                            child: ListTile(
                              leading: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: tint,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  r.newStatus.icon,
                                  size: 20,
                                  color: ink,
                                ),
                              ),
                              title: Text(
                                '${label(r.previousStatus)} → ${label(r.newStatus)}',
                                style: t.textTheme.titleSmall,
                              ),
                              subtitle: Text(
                                'Changed ${DateFormat.yMMMd().add_jm().format(r.changedAt.toLocal())}',
                                style: t.textTheme.bodySmall?.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              );
            },
          ),
    );
  }
}
