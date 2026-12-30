import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/account_widgets.dart';
import '../../../navigation/app_routes.dart';
import '../../../services/notification_service.dart';
import '../models/reminder_payload.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _CenterState();
}

class _CenterState extends State<NotificationsScreen>
    with WidgetsBindingObserver {
  List<(PendingNotificationRequest, ReminderPayload)> rows = [];
  bool busy = false, failed = false;
  String filter = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    }
  }

  Future<void> refresh() async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final pending =
          await NotificationService.instance.getPendingNotifications();
      if (!mounted) return;
      final entries = [
        for (final n in pending) (n, ReminderPayload.read(n.payload))
      ];
      entries.sort((a, b) {
        final x = a.$2.when, y = b.$2.when;
        if (x == null && y == null) return a.$1.id.compareTo(b.$1.id);
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      });
      rows = entries;
      if (!entries.any((e) => e.$2.type == filter)) {
        filter = 'All';
      }
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<void> cancel([PendingNotificationRequest? item]) async {
    final all = item == null;
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: appDialogTitle(c,
                    icon: all
                        ? Icons.notifications_off_outlined
                        : Icons.alarm_off_rounded,
                    title:
                        all ? 'Clear all reminders?' : 'Cancel this reminder?',
                    destructive: true),
                content: Text(
                    '${item?.title ?? "This clears the current queue."}\n\nSchedule updates may add reminders again. To turn them off, use reminder settings.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Keep')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(all ? 'Clear all' : 'Remove'))
                ]));
    if (!mounted || ok != true || busy) return;
    setState(() => busy = true);
    try {
      if (item == null) {
        await NotificationService.instance.cancelAllNotifications();
      } else {
        await NotificationService.instance.cancelNotification(item.id);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unable to cancel. Try again.')));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
        await refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final next = rows.firstOrNull?.$2.when;
    final visible =
        rows.where((e) => filter == 'All' || e.$2.type == filter).toList();
    String stamp(DateTime d) =>
        '${DateFormat.MMMd().format(d)} · ${TimeOfDay.fromDateTime(d).format(context)}';
    return Scaffold(
        appBar: AppBar(
            title: const FittedBox(
                fit: BoxFit.scaleDown, child: Text('Notifications')),
            actions: [
              IconButton(
                  tooltip: 'Refresh',
                  onPressed: busy ? null : refresh,
                  icon: const Icon(Icons.refresh)),
              IconButton(
                  tooltip: 'Reminder settings',
                  onPressed: busy
                      ? null
                      : () async {
                          await context.push(AppRoutes.notificationManager);
                          if (mounted) {
                            await refresh();
                          }
                        },
                  icon: const Icon(Icons.tune_rounded))
            ]),
        body: RefreshIndicator(
            onRefresh: refresh,
            child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                itemCount: failed ? 1 : 1 + visible.length,
                itemBuilder: (context, index) {
                  if (failed) {
                    return Center(
                        child: FilledButton.icon(
                            onPressed: refresh,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry loading reminders')));
                  }
                  if (index == 0) {
                    if (busy && rows.isEmpty) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AccountBanner(
                              scene: CardScene.beacon,
                              label: 'On this device',
                              title: rows.isEmpty
                                  ? 'No upcoming alerts'
                                  : '${rows.length} scheduled',
                              detail: next == null
                                  ? 'Manage class and planner alerts in reminder settings.'
                                  : 'Next alert  ·  ${stamp(next)}',
                              action: const Icon(
                                  Icons.notifications_active_outlined,
                                  color: Colors.white)),
                          if (busy) const LinearProgressIndicator(),
                          if (rows.isEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 22),
                                child: OutlinedButton(
                                    onPressed: () async {
                                      await context
                                          .push(AppRoutes.notificationManager);
                                      if (mounted) {
                                        await refresh();
                                      }
                                    },
                                    child: const Text('Reminder settings')))
                          else ...[
                            const SizedBox(height: 14),
                            Wrap(spacing: 7, children: [
                              for (final type in {
                                'All',
                                ...rows.map((e) => e.$2.type)
                              })
                                ChoiceChip(
                                    showCheckmark: false,
                                    label: Text(type,
                                        style: t.textTheme.labelMedium
                                            ?.copyWith(
                                                color: type == filter
                                                    ? t.colorScheme.onPrimary
                                                    : t.colorScheme.onSurface)),
                                    selected: type == filter,
                                    selectedColor: t.colorScheme.primary,
                                    onSelected: (_) =>
                                        setState(() => filter = type))
                            ]),
                            Row(children: [
                              Expanded(
                                  child: Text('Upcoming',
                                      style: t.textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.w800))),
                              TextButton(
                                  onPressed: busy ? null : () => cancel(),
                                  child: Text('Clear all',
                                      style: t.textTheme.labelLarge?.copyWith(
                                          color: t.colorScheme.error)))
                            ])
                          ]
                        ]);
                  }
                  final (n, meta) = visible[index - 1];
                  final icon = switch (meta.type) {
                    'Class' => Icons.school_outlined,
                    'Attendance' => Icons.fact_check_outlined,
                    'Planner' => Icons.task_alt,
                    _ => Icons.notifications_outlined
                  };
                  return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 6, 16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Icon(icon,
                                      size: 18, color: t.colorScheme.primary),
                                  const SizedBox(width: 7),
                                  Expanded(
                                      child: Text(
                                          meta.when == null
                                              ? meta.type
                                              : stamp(meta.when!),
                                          style: t.textTheme.labelMedium
                                              ?.copyWith(
                                                  color: t.colorScheme.primary,
                                                  fontWeight:
                                                      FontWeight.w700))),
                                  IconButton(
                                      tooltip: 'Cancel reminder',
                                      onPressed: busy ? null : () => cancel(n),
                                      icon: const Icon(Icons.close_rounded,
                                          size: 19))
                                ]),
                                Text(n.title ?? 'Reminder',
                                    style: t.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w800)),
                                if (n.body != null)
                                  Padding(
                                      padding: const EdgeInsets.only(
                                          top: 5, right: 10),
                                      child: Text(n.body!,
                                          style: t.textTheme.bodySmall))
                              ])));
                })));
  }
}
