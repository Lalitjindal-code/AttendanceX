import '../../../core/widgets/account_widgets.dart';
import 'package:attendify/core/utils/remote_doc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:attendify/core/constants/app_colors.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_spacing.dart';
import '../../settings/services/feedback_service.dart';
import '../../schedule/services/schedule_request_service.dart';
import 'package:rxdart/rxdart.dart';

class UserSupportScreen extends ConsumerStatefulWidget {
  const UserSupportScreen({super.key});

  @override
  ConsumerState<UserSupportScreen> createState() => _UserSupportScreenState();
}

class _UserSupportScreenState extends ConsumerState<UserSupportScreen> {
  // Combined once in initState: rebuilding must not resubscribe both
  // Firestore listeners. Signed-out services return empty streams, and
  // startWith(null) lets the empty state render instead of loading
  // forever.
  late final Stream<List<QuerySnapshot<Map<String, dynamic>>?>> _tickets =
      Rx.combineLatest2(
        ref
            .read(feedbackServiceProvider)
            .getUserFeedbacks()
            .cast<QuerySnapshot<Map<String, dynamic>>?>()
            .startWith(null),
        ref
            .read(scheduleRequestServiceProvider)
            .watchUserScheduleRequests()
            .cast<QuerySnapshot<Map<String, dynamic>>?>()
            .startWith(null),
        (a, b) => [a, b],
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Support'),
        actions: [
          IconButton(
            tooltip: 'New feedback',
            onPressed: () => context.push('/feedback'),
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: StreamBuilder<List<QuerySnapshot<Map<String, dynamic>>?>>(
        stream: _tickets,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load requests. Check your connection.'),
            );
          }

          final feedbacks = snapshot.data?[0]?.docs ?? [];
          final requests = snapshot.data?[1]?.docs ?? [];

          // Combine and sort by createdAt
          final allTickets = <Map<String, dynamic>>[];

          for (var doc in feedbacks) {
            allTickets.add({
              'id': doc.id,
              'type': 'feedback',
              'data': doc.data(),
            });
          }

          for (var doc in requests) {
            allTickets.add({
              'id': doc.id,
              'type': 'request',
              'data': doc.data(),
            });
          }

          allTickets.sort((a, b) {
            DateTime when(Map<String, dynamic> ticket) {
              final value = (ticket['data'] as Map)['createdAt'];
              return value is Timestamp
                  ? value.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0);
            }

            final ta = when(a);
            final tb = when(b);
            return tb.compareTo(ta); // Descending
          });

          if (allTickets.isEmpty) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const AccountBanner(
                      scene: CardScene.flight,
                      label: 'Support',
                      title: 'No requests yet',
                      detail:
                          'Your feedback and timetable requests will appear here.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => context.push('/feedback'),
                      child: const Text('Send feedback'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: allTickets.length + 1,
            separatorBuilder: (context, index) =>
                const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              if (index == 0) {
                return AccountBanner(
                  scene: CardScene.flight,
                  label: 'Help desk',
                  title:
                      '${allTickets.length} ${allTickets.length == 1 ? "conversation" : "conversations"}',
                  detail: 'Open a request to see replies or send a message.',
                );
              }
              final ticket = allTickets[index - 1];
              final id = ticket['id'] as String;
              final type = ticket['type'] as String;
              final data = ticket['data'] as Map<String, dynamic>;

              final timestampDate = remoteDate(data, 'createdAt');
              final dateStr = timestampDate != null
                  ? DateFormat('MMM dd, yyyy - hh:mm a').format(timestampDate)
                  : '';

              String title = '';
              final String status = remoteString(data, 'status', 'new');
              IconData icon = Icons.support_agent;

              if (type == 'feedback') {
                title =
                    'Feedback: ${data['message']?.toString() ?? 'No message'}';
                icon = Icons.feedback_outlined;
              } else if (type == 'request') {
                final branch = data['branch'] ?? 'Unknown';
                final semester = data['semester'] ?? 'Unknown';
                title = 'Timetable Request: $branch Sem $semester';
                icon = Icons.schedule;
              }

              // Count unread? We can just show total messages
              final messages = remoteList(data, 'messages');
              final replyCount = messages.length;

              final brightness = theme.brightness;
              final statusEnum = switch (status) {
                'resolved' || 'approved' => AttendanceStatus.present,
                'rejected' => AttendanceStatus.absent,
                'new' || 'pending' => AttendanceStatus.medical,
                _ => AttendanceStatus.gt,
              };
              final statusColor = AppColors.statusInk(statusEnum, brightness);
              final statusBg = AppColors.statusContainer(
                statusEnum,
                brightness,
              );
              final statusLabel = remoteStatusLabel(status, 'New');

              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: .55,
                    ),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(icon, color: theme.colorScheme.primary),
                  ),
                  title: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          statusLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dateStr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (replyCount > 0)
                        Text(
                          '$replyCount messages in thread',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    context.push(
                      '/support/chat',
                      extra: {'id': id, 'type': type},
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
