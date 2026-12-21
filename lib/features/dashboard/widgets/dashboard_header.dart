import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../navigation/app_routes.dart';
import 'header_illustration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:attendify/services/notification_service.dart';
import 'package:attendify/features/sync/services/firebase_sync_service.dart';

class DashboardHeader extends ConsumerStatefulWidget {
  const DashboardHeader({super.key, required this.userName, this.photoUrl});
  final String userName;
  final String? photoUrl;
  @override
  ConsumerState<DashboardHeader> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<DashboardHeader>
    with WidgetsBindingObserver {
  Timer? timer;
  DateTime now = DateTime.now();
  int count = 0, request = 0;
  bool active = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    align();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    if (mounted) setState(align);
  }

  void align() {
    timer?.cancel();
    if (!active || !TickerMode.valuesOf(context).enabled) return;
    now = DateTime.now();
    refreshCount();
    timer = Timer(
        Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
        () {
      if (mounted) setState(align);
    });
  }

  Future<void> refreshCount() async {
    final id = ++request;
    try {
      final pending =
          await NotificationService.instance.getPendingNotifications();
      if (mounted && id == request && pending.length != count) {
        setState(() => count = pending.length);
      }
    } catch (_) {
      if (mounted && id == request && count != 0) setState(() => count = 0);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(syncStateProvider);
    final status = switch (sync) {
      SyncState.offline => 'Offline · Changes are stored on this device',
      SyncState.online => 'Online · Connected to the network',
      SyncState.syncing => 'Sync in progress',
    };
    return DashboardMasthead(
        now: now,
        name: widget.userName,
        url: widget.photoUrl,
        count: count,
        status: status,
        icon: switch (sync) {
          SyncState.offline => Icons.cloud_off_outlined,
          SyncState.online => Icons.cloud_outlined,
          SyncState.syncing => Icons.cloud_sync_outlined
        },
        onStatus: () {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(status)));
        },
        onProfile: () => context.push(AppRoutes.profile),
        onBell: () async {
          await context.push(AppRoutes.notifications);
          if (mounted) refreshCount();
        });
  }
}

class DashboardMasthead extends StatefulWidget {
  const DashboardMasthead(
      {super.key,
      required this.now,
      required this.name,
      this.url,
      required this.count,
      required this.status,
      required this.icon,
      required this.onStatus,
      required this.onBell,
      required this.onProfile});
  final DateTime now;
  final String name, status;
  final String? url;
  final int count;
  final IconData icon;
  final VoidCallback onStatus, onBell, onProfile;
  @override
  State<DashboardMasthead> createState() => _MastheadState();
}

class _MastheadState extends State<DashboardMasthead> {
  int replay = 0;
  @override
  Widget build(BuildContext context) {
    final date = widget.now;
    final first = widget.name.trim().split(RegExp(r'\s+')).first;
    final greeting = date.hour < 12
        ? 'Good morning'
        : date.hour < 17
            ? 'Good afternoon'
            : 'Good evening';
    final reduced = MediaQuery.disableAnimationsOf(context);
    final avatar = widget.url;
    final use24 = MediaQuery.alwaysUse24HourFormatOf(context);
    Widget action(String label, Widget child, VoidCallback callback) =>
        IconButton(
            tooltip: label,
            onPressed: callback,
            color: Colors.white,
            style: IconButton.styleFrom(
                backgroundColor: const Color(0x7505122c),
                minimumSize: const Size.square(40),
                tapTargetSize: MaterialTapTargetSize.padded),
            icon: child);
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Stack(children: [
              Positioned.fill(
                  child: HeaderIllustration(hour: date.hour, replay: replay)),
              Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 12, 18),
                  child: DefaultTextStyle(
                      style: const TextStyle(
                          fontFamily: 'PlusJakartaSans',
                          color: Colors.white,
                          fontWeight: FontWeight.w600),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Tooltip(
                                  message: 'Open profile',
                                  child: IconButton(
                                      onPressed: widget.onProfile,
                                      padding: EdgeInsets.zero,
                                      icon: CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              const Color(0xffdceafa),
                                          foregroundColor:
                                              const Color(0xff162b51),
                                          foregroundImage:
                                              avatar == null || avatar.isEmpty
                                                  ? null
                                                  : NetworkImage(avatar),
                                          onForegroundImageError:
                                              avatar == null || avatar.isEmpty
                                                  ? null
                                                  : (_, __) {},
                                          child: Text(first.isEmpty
                                              ? 'A'
                                              : first.characters.first
                                                  .toUpperCase())))),
                              const SizedBox(width: 6),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Text(greeting,
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xffdce9ff))),
                                    Text(first.isEmpty ? 'Attendify' : first,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w800))
                                  ])),
                              action(widget.status, Icon(widget.icon, size: 20),
                                  widget.onStatus),
                              action(
                                  'Notifications · ${widget.count} scheduled',
                                  Badge(
                                      isLabelVisible: widget.count > 0,
                                      backgroundColor: const Color(0xff5ff1ce),
                                      child: const Icon(
                                          Icons.notifications_none_rounded,
                                          size: 22)),
                                  widget.onBell)
                            ]),
                            const SizedBox(height: 46),
                            Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .baseline,
                                                    textBaseline:
                                                        TextBaseline.alphabetic,
                                                    children: [
                                                      Text(
                                                          DateFormat(use24
                                                                  ? 'HH:mm'
                                                                  : 'h:mm')
                                                              .format(date),
                                                          style: const TextStyle(
                                                              fontFamily:
                                                                  'Inter',
                                                              fontSize: 42,
                                                              letterSpacing:
                                                                  -1.8,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700)),
                                                      if (!use24)
                                                        Text(
                                                            '  ${DateFormat('a').format(date)}',
                                                            style:
                                                                const TextStyle(
                                                                    fontSize:
                                                                        14))
                                                    ])),
                                            Text(
                                                DateFormat('EEEE, d MMM')
                                                    .format(date),
                                                style: const TextStyle(
                                                    fontSize: 14))
                                          ])),
                                      if (!reduced)
                                        action(
                                            'Animate landscape',
                                            const Icon(Icons.replay_rounded,
                                                size: 18),
                                            () => setState(() => replay++))
                                    ]))
                          ])))
            ])));
  }
}
