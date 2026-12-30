import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/account_widgets.dart';
import '../../../core/enums/task_type.dart';
import '../../../database/collections/subject_collection.dart';
import '../../../services/notification_service.dart';
import '../../subjects/providers/subject_providers.dart';
import '../../settings/providers/settings_provider.dart';

class NotificationManagerScreen extends ConsumerStatefulWidget {
  const NotificationManagerScreen({super.key});
  @override
  ConsumerState<NotificationManagerScreen> createState() => _ManagerState();
}

class _ManagerState extends ConsumerState<NotificationManagerScreen> {
  bool saving = false;
  Future<void> change(Future<void> Function() action) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ref.invalidate(settingsProvider);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not update reminders. Try again.')));
      }
    } finally {
      if (mounted) {
        setState(() => saving = false);
      }
    }
  }

  Future<void> toggle(bool value) async {
    if (value) {
      final granted = await NotificationService.instance.requestPermissions();
      if (!mounted) return;
      if (granted != true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Allow notifications in device settings to enable reminders.')));
        return;
      }
    }
    await ref.read(settingsProvider.notifier).updateNotificationsEnabled(value);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final subjects = ref.watch(subjectsProvider);
    final enabled = settings.notificationsEnabled;
    final edit = enabled && !saving;
    final time = DateTime.tryParse('2000-01-01T${settings.dailyReminderTime}');
    final daily = time == null
        ? const TimeOfDay(hour: 20, minute: 0)
        : TimeOfDay.fromDateTime(time);
    final types = settings.enabledTaskTypes;
    final minutes = settings.lectureReminderMinutes;
    return Scaffold(
        appBar: AppBar(
            title: const FittedBox(
                fit: BoxFit.scaleDown, child: Text('Reminder settings'))),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
            children: [
              AccountBanner(
                  scene: CardScene.beacon,
                  label: 'Notifications',
                  title: enabled ? 'Reminders on' : 'Reminders off',
                  detail: enabled
                      ? 'Class alerts, missed attendance and deadlines.'
                      : 'Your preferences are saved while alerts are off.',
                  action: Semantics(
                      label: 'Enable reminders',
                      child: Switch(
                          value: enabled,
                          onChanged:
                              saving ? null : (v) => change(() => toggle(v)),
                          activeTrackColor:
                              Theme.of(context).colorScheme.primary,
                          activeThumbColor:
                              Theme.of(context).colorScheme.onPrimary))),
              AccountSection('Timing', [
                ListTile(
                    enabled: edit,
                    leading: const Icon(Icons.schedule),
                    title: const Text('Before class'),
                    trailing: DropdownButton<int>(
                        value: minutes,
                        items: [
                          for (final n in {5, 10, 15, 30, minutes})
                            DropdownMenuItem(
                                value: n,
                                child: Text('$n min',
                                    style:
                                        Theme.of(context).textTheme.labelLarge))
                        ],
                        onChanged: edit
                            ? (v) {
                                if (v != null) {
                                  change(() =>
                                      notifier.updateLectureReminderMinutes(v));
                                }
                              }
                            : null)),
                SwitchListTile(
                    secondary: const Icon(Icons.fact_check_outlined),
                    title: const Text('Missed attendance'),
                    subtitle: const Text(
                        'Daily check for unmarked classes over the last 7 days'),
                    value: settings.dailyReminderEnabled,
                    onChanged: edit
                        ? (v) =>
                            change(() => notifier.updateDailyReminderEnabled(v))
                        : null),
                if (settings.dailyReminderEnabled)
                  ListTile(
                      enabled: edit,
                      leading: const Icon(Icons.alarm),
                      title: const Text('Daily check time'),
                      subtitle: Text(time == null
                          ? 'Choose a valid time'
                          : daily.format(context)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final value = await showTimePicker(
                            context: context, initialTime: daily);
                        if (mounted && value != null) {
                          await change(() => notifier.updateDailyReminderTime(
                              '${value.hour.toString().padLeft(2, "0")}:${value.minute.toString().padLeft(2, "0")}'));
                        }
                      })
              ]),
              AccountSection('Planner reminders', [
                Padding(
                    padding: const EdgeInsets.all(14),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(spacing: 8, runSpacing: 4, children: [
                          for (final type in TaskType.values)
                            FilterChip(
                                label: Text(taskLabel(type.name),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                            color: types.contains(type.name)
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .onPrimary
                                                : Theme.of(context)
                                                    .colorScheme
                                                    .onSurface)),
                                selectedColor:
                                    Theme.of(context).colorScheme.primary,
                                checkmarkColor:
                                    Theme.of(context).colorScheme.onPrimary,
                                selected: types.contains(type.name),
                                onSelected: edit
                                    ? (on) {
                                        final next = types.toSet();
                                        if (on) {
                                          next.add(type.name);
                                        } else {
                                          next.remove(type.name);
                                        }
                                        change(() =>
                                            notifier.updateEnabledTaskTypes(
                                                next.toList()));
                                      }
                                    : null)
                        ])))
              ]),
              AccountSection(
                  'By subject',
                  subjects.when<List<Widget>>(
                      loading: () => [const LinearProgressIndicator()],
                      error: (_, __) => [
                            TextButton(
                                onPressed: () =>
                                    ref.invalidate(subjectsProvider),
                                child: const Text('Retry subjects'))
                          ],
                      data: (all) {
                        final active = all.where((s) => s.isActive);
                        if (active.isEmpty) {
                          return [
                            const ListTile(title: Text('No active subjects'))
                          ];
                        }
                        return [
                          for (final s in active)
                            ExpansionTile(
                                key: PageStorageKey(s.id),
                                leading: Icon(Icons.circle,
                                    color: Color(s.colorValue), size: 14),
                                title: Text(s.name,
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                                subtitle: Text(
                                    [
                                      if (s.classNotificationsEnabled)
                                        'Classes',
                                      if (s.plannerNotificationsEnabled)
                                        'Planner',
                                      if (!s.classNotificationsEnabled &&
                                          !s.plannerNotificationsEnabled)
                                        'Off'
                                    ].join(' · '),
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                                children: [
                                  for (final planner in [false, true])
                                    SwitchListTile(
                                        title: Text(planner
                                            ? 'Planner reminders'
                                            : 'Class alerts'),
                                        value: planner
                                            ? s.plannerNotificationsEnabled
                                            : s.classNotificationsEnabled,
                                        onChanged: edit
                                            ? (v) => change(() async {
                                                  final copy = Subject.fromMap(
                                                      s.toMap());
                                                  if (planner) {
                                                    copy.plannerNotificationsEnabled =
                                                        v;
                                                  } else {
                                                    copy.classNotificationsEnabled =
                                                        v;
                                                  }
                                                  await ref
                                                      .read(
                                                          subjectRepositoryProvider)
                                                      .update(copy);
                                                })
                                            : null)
                                ])
                        ];
                      }))
            ]));
  }

  String taskLabel(String name) =>
      name[0].toUpperCase() +
      name.substring(1).replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]}');
}
