import '../../../core/widgets/account_widgets.dart';
import 'package:attendify/core/utils/remote_doc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:attendify/core/constants/app_colors.dart';
import 'package:attendify/core/enums/attendance_status.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_spacing.dart';
import '../../settings/services/feedback_service.dart';

class AdminFeedbacksScreen extends ConsumerStatefulWidget {
  const AdminFeedbacksScreen({super.key});

  @override
  ConsumerState<AdminFeedbacksScreen> createState() =>
      _AdminFeedbacksScreenState();
}

class _AdminFeedbacksScreenState extends ConsumerState<AdminFeedbacksScreen> {
  // Cached once: creating the stream in build resubscribes (and flashes
  // the loading state) on every rebuild.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _feedbacks = ref
      .read(feedbackServiceProvider)
      .watchAllFeedbacks();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('User feedback')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _feedbacks,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not load submissions. Check your connection.'),
            );
          }

          final docs = snapshot.data?.docs.toList() ?? [];

          // Local sorting to avoid missing index errors
          docs.sort((a, b) {
            final ta =
                remoteDate(a.data(), 'createdAt') ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final tb =
                remoteDate(b.data(), 'createdAt') ??
                DateTime.fromMillisecondsSinceEpoch(0);
            return tb.compareTo(ta); // Descending
          });

          if (docs.isEmpty) {
            return Center(
              child: Text(
                'No feedback yet.',
                style: theme.textTheme.titleMedium,
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.md),
            itemCount: docs.length + 1,
            separatorBuilder: (context, index) =>
                const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) {
              if (index == 0) {
                return AccountBanner(
                  scene: CardScene.flight,
                  label: 'Feedback',
                  title: '${docs.length} submissions',
                  detail: 'Open feedback to review attachments and reply.',
                );
              }
              final doc = docs[index - 1];
              final data = doc.data();
              return _AdminFeedbackCard(
                key: ValueKey(doc.id),
                doc: doc,
                data: data,
                theme: theme,
              );
            },
          );
        },
      ),
    );
  }
}

class _AdminFeedbackCard extends ConsumerStatefulWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final Map<String, dynamic> data;
  final ThemeData theme;

  const _AdminFeedbackCard({
    super.key,
    required this.doc,
    required this.data,
    required this.theme,
  });

  @override
  ConsumerState<_AdminFeedbackCard> createState() => _AdminFeedbackCardState();
}

class _AdminFeedbackCardState extends ConsumerState<_AdminFeedbackCard> {
  final TextEditingController _controller = TextEditingController();
  bool _sending = false;
  Future<void> _reply() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(feedbackServiceProvider)
          .sendChatMessage(widget.doc.id, 'admin', text);
      if (mounted) {
        _controller.clear();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reply failed. Your draft is saved here.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'res.cloudinary.com' ||
        uri.pathSegments.isEmpty ||
        uri.pathSegments.first != 'ygcexv3a') {
      return;
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final data = widget.data;
    final theme = widget.theme;

    final name = remoteString(data, 'name', 'Anonymous');
    final email = remoteString(data, 'email', 'No Email');
    final message = remoteString(data, 'message', '');
    final imageUrl = remoteString(data, 'imageUrl', '');
    final status = remoteString(data, 'status', 'new');
    final isChatClosed = remoteBool(data, 'isChatClosed', false);
    final timestampDate = remoteDate(data, 'createdAt');

    final dateStr = timestampDate != null
        ? DateFormat('MMM dd, yyyy - hh:mm a').format(timestampDate)
        : '';

    // Normalize messages
    final List<Map<String, dynamic>> messages = remoteMessages(data);

    // Sort messages by timestamp
    messages.sort((a, b) {
      final ta = remoteMessageTime(a);
      final tb = remoteMessageTime(b);
      return ta.compareTo(tb);
    });

    final brightness = theme.brightness;
    final statusEnum = switch (status) {
      'resolved' => AttendanceStatus.present,
      'new' => AttendanceStatus.medical,
      _ => AttendanceStatus.gt,
    };
    final statusInk = AppColors.statusInk(statusEnum, brightness);
    final statusBg = AppColors.statusContainer(statusEnum, brightness);
    final statusLabel = remoteStatusLabel(status, 'New');

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: .55),
        ),
      ),
      child: ExpansionTile(
        title: Text(
          name,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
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
                        color: statusInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (dateStr.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  dateStr,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(message, style: const TextStyle(fontSize: 14)),
            ),
          ),
          if (imageUrl.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.image),
              title: const Text('View Attachment'),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => _launchUrl(imageUrl),
            ),
          const SizedBox(height: AppSpacing.md),
          if (messages.isNotEmpty)
            Container(
              color: theme.colorScheme.surfaceContainerLow,
              padding: const EdgeInsets.all(8),
              child: Column(
                children: messages.map((m) {
                  final isAdmin = m['sender'] == 'admin';
                  return Align(
                    alignment: isAdmin
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isAdmin
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(12),
                          topRight: const Radius.circular(12),
                          bottomLeft: Radius.circular(isAdmin ? 12 : 0),
                          bottomRight: Radius.circular(isAdmin ? 0 : 12),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: isAdmin
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          Text(
                            isAdmin ? 'You' : 'User',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isAdmin
                                  ? theme.colorScheme.onPrimaryContainer
                                        .withValues(alpha: 0.6)
                                  : theme.colorScheme.onSecondaryContainer
                                        .withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            m['text']?.toString() ?? '',
                            style: TextStyle(
                              color: isAdmin
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          if (!isChatClosed)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _controller,
                    readOnly: _sending,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Type reply...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        onPressed: _sending ? null : _reply,
                        icon: const Icon(Icons.send),
                        label: const Text('Send'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          ref
                              .read(feedbackServiceProvider)
                              .closeChatSession(doc.id);
                        },
                        icon: const Icon(Icons.lock),
                        label: const Text('Close Session'),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  Text(
                    'Session Closed',
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
