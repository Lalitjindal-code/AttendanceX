import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:attendify/core/utils/remote_doc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_spacing.dart';
import '../../settings/services/feedback_service.dart';
import '../../schedule/services/schedule_request_service.dart';

class TicketChatScreen extends ConsumerStatefulWidget {
  final String ticketId;
  final String ticketType;

  const TicketChatScreen({
    super.key,
    required this.ticketId,
    required this.ticketType,
  });

  @override
  ConsumerState<TicketChatScreen> createState() => _TicketChatScreenState();
}

class _TicketChatScreenState extends ConsumerState<TicketChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _sending = false;
  bool _showScrollToBottom = false;
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _ticket = _getStream();
  int _count = -1;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _controller.addListener(_handleTextChanged);
  }

  void _handleTextChanged() {
    if (mounted) setState(() {});
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.position.extentAfter > 160;
    if (shouldShow != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _controller.removeListener(_handleTextChanged);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TicketChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ticketId != widget.ticketId ||
        oldWidget.ticketType != widget.ticketType) {
      _ticket = _getStream();
      _count = -1;
    }
  }

  void _retry() {
    setState(() {
      _ticket = _getStream();
    });
  }

  void _scrollToBottom({bool immediate = false}) {
    if (mounted && _scrollController.hasClients) {
      final target = _scrollController.position.maxScrollExtent;
      if (immediate || MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(target);
        return;
      }
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> _getStream() {
    final firestore = FirebaseFirestore.instance;
    final collection = switch (widget.ticketType) {
      'feedback' => 'feedbacks',
      'request' ||
      'schedule_request' ||
      'schedule_requests' => 'schedule_requests',
      _ => throw ArgumentError.value(
        widget.ticketType,
        'ticketType',
        'Unknown ticket type',
      ),
    };
    return firestore.collection(collection).doc(widget.ticketId).snapshots();
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      if (widget.ticketType == 'feedback') {
        await ref
            .read(feedbackServiceProvider)
            .sendChatMessage(widget.ticketId, 'user', text);
      } else if (widget.ticketType == 'request' ||
          widget.ticketType == 'schedule_request' ||
          widget.ticketType == 'schedule_requests') {
        await ref
            .read(scheduleRequestServiceProvider)
            .sendChatMessage(widget.ticketId, 'user', text);
      }

      if (mounted) {
        _controller.clear();
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Message not sent. Please check your connection and try again.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  String _formatDateDivider(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('MMM d, yyyy').format(date);
  }

  bool _isSameDay(DateTime? a, DateTime? b) {
    if (a == null || b == null) return false;
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasText = _controller.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.ticketType == 'feedback'
                  ? 'Feedback Chat'
                  : 'Request Chat',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              widget.ticketType == 'feedback'
                  ? 'Attendify Support'
                  : 'Timetable Request Thread',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _ticket,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'Loading conversation…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer.withValues(
                          alpha: 0.5,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.wifi_off_rounded,
                        size: 32,
                        color: colorScheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Could not open this conversation',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Check your internet connection and try again.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final doc = snapshot.data;
          if (doc == null || !doc.exists) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.forum_outlined,
                      size: 48,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Conversation not found',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'This ticket may have been removed.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final data = doc.data()!;
          final isChatClosed = remoteBool(data, 'isChatClosed', false);

          final messages = <Map<String, dynamic>>[];

          // Legacy admin/user messages (schedule_requests)
          final adminMessage = remoteString(data, 'adminMessage', '');
          final userMessage = remoteString(data, 'userMessage', '');
          final timestamp = data['createdAt'] is Timestamp
              ? data['createdAt'] as Timestamp
              : null;

          if (adminMessage.isNotEmpty) {
            messages.add({
              'sender': 'admin',
              'text': adminMessage,
              'timestamp': timestamp,
            });
          }
          if (userMessage.isNotEmpty) {
            messages.add({
              'sender': 'user',
              'text': userMessage,
              'timestamp': timestamp,
            });
          }

          // New chat messages
          final rawMessages = remoteList(data, 'messages');
          for (final rm in rawMessages) {
            messages.add(Map<String, dynamic>.from(rm as Map));
          }

          // Sort messages by timestamp
          messages.sort((a, b) {
            final ta =
                (a['timestamp'] as Timestamp?)?.toDate() ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final tb =
                (b['timestamp'] as Timestamp?)?.toDate() ??
                DateTime.fromMillisecondsSinceEpoch(0);
            return ta.compareTo(tb);
          });

          if (messages.length != _count) {
            final isInitialLoad = _count == -1;
            _count = messages.length;
            if (isInitialLoad ||
                !_scrollController.hasClients ||
                _scrollController.position.extentAfter < 100) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _scrollToBottom(immediate: isInitialLoad),
              );
            }
          }

          return Column(
            children: [
              // Status header strip
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isChatClosed
                      ? colorScheme.errorContainer.withValues(alpha: 0.35)
                      : colorScheme.surfaceContainerLow,
                  border: Border(
                    bottom: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: isChatClosed
                            ? colorScheme.error.withValues(alpha: 0.12)
                            : colorScheme.primary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isChatClosed
                            ? Icons.lock_outline_rounded
                            : Icons.support_agent_rounded,
                        size: 16,
                        color: isChatClosed
                            ? colorScheme.error
                            : colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isChatClosed
                                ? 'Conversation closed'
                                : 'Active support thread',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isChatClosed
                                  ? colorScheme.error
                                  : colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            '${messages.length} ${messages.length == 1 ? 'message' : 'messages'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isChatClosed
                            ? colorScheme.error.withValues(alpha: 0.12)
                            : colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        isChatClosed ? 'Closed' : 'Open',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isChatClosed
                              ? colorScheme.error
                              : colorScheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Message list
              Expanded(
                child: messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer
                                      .withValues(alpha: 0.45),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 32,
                                  color: colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'No messages yet',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                isChatClosed
                                    ? 'This conversation has been closed.'
                                    : 'Send a message below to start chatting with support.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : Stack(
                        children: [
                          ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                            itemCount: messages.length,
                            itemBuilder: (context, index) {
                              final m = messages[index];
                              final isUser = m['sender'] == 'user';
                              final time = (m['timestamp'] as Timestamp?)
                                  ?.toDate();
                              final prevTime = index > 0
                                  ? (messages[index - 1]['timestamp']
                                            as Timestamp?)
                                        ?.toDate()
                                  : null;
                              final showDateHeader =
                                  time != null &&
                                  (index == 0 || !_isSameDay(time, prevTime));
                              final isPrevSameSender =
                                  index > 0 &&
                                  (messages[index - 1]['sender'] == 'user') ==
                                      isUser &&
                                  !showDateHeader;
                              final timeStr = time != null
                                  ? DateFormat('hh:mm a').format(time)
                                  : '';

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (showDateHeader)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.7),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: Text(
                                            _formatDateDivider(time),
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  Padding(
                                    padding: EdgeInsets.only(
                                      top: isPrevSameSender ? 3 : 8,
                                      bottom: 2,
                                    ),
                                    child: Row(
                                      mainAxisAlignment: isUser
                                          ? MainAxisAlignment.end
                                          : MainAxisAlignment.start,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        if (!isUser) ...[
                                          if (!isPrevSameSender)
                                            CircleAvatar(
                                              radius: 13,
                                              backgroundColor:
                                                  colorScheme.primaryContainer,
                                              child: Icon(
                                                Icons.support_agent_rounded,
                                                size: 15,
                                                color: colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                            )
                                          else
                                            const SizedBox(width: 26),
                                          const SizedBox(width: 8),
                                        ],
                                        Flexible(
                                          child: Container(
                                            constraints: BoxConstraints(
                                              maxWidth:
                                                  MediaQuery.of(
                                                    context,
                                                  ).size.width *
                                                  0.74,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isUser
                                                  ? colorScheme.primary
                                                  : colorScheme
                                                        .surfaceContainerHigh,
                                              border: isUser
                                                  ? null
                                                  : Border.all(
                                                      color: colorScheme
                                                          .outlineVariant
                                                          .withValues(
                                                            alpha: 0.45,
                                                          ),
                                                    ),
                                              borderRadius: BorderRadius.only(
                                                topLeft: const Radius.circular(
                                                  18,
                                                ),
                                                topRight: const Radius.circular(
                                                  18,
                                                ),
                                                bottomLeft: Radius.circular(
                                                  isUser ? 18 : 4,
                                                ),
                                                bottomRight: Radius.circular(
                                                  isUser ? 4 : 18,
                                                ),
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.04),
                                                  blurRadius: 6,
                                                  offset: const Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: Column(
                                              crossAxisAlignment: isUser
                                                  ? CrossAxisAlignment.end
                                                  : CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (!isUser &&
                                                    !isPrevSameSender)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          bottom: 3,
                                                        ),
                                                    child: Text(
                                                      'Attendify Support',
                                                      style: theme
                                                          .textTheme
                                                          .labelSmall
                                                          ?.copyWith(
                                                            color: colorScheme
                                                                .primary,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                    ),
                                                  ),
                                                SelectableText(
                                                  m['text']?.toString() ?? '',
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium
                                                      ?.copyWith(
                                                        height: 1.35,
                                                        color: isUser
                                                            ? colorScheme
                                                                  .onPrimary
                                                            : colorScheme
                                                                  .onSurface,
                                                      ),
                                                ),
                                                if (timeStr.isNotEmpty) ...[
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    timeStr,
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          fontSize: 11,
                                                          fontFeatures: const [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                          color: isUser
                                                              ? colorScheme
                                                                    .onPrimary
                                                                    .withValues(
                                                                      alpha:
                                                                          0.78,
                                                                    )
                                                              : colorScheme
                                                                    .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          if (_showScrollToBottom)
                            Positioned(
                              right: 14,
                              bottom: 12,
                              child: FloatingActionButton.small(
                                heroTag: 'scroll_to_bottom_chat',
                                tooltip: 'Jump to latest message',
                                onPressed: _scrollToBottom,
                                child: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),

              // Input Area
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    border: Border(
                      top: BorderSide(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.4,
                        ),
                      ),
                    ),
                  ),
                  child: isChatClosed
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer.withValues(
                              alpha: 0.4,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                size: 16,
                                color: colorScheme.error,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'This ticket has been closed.',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colorScheme.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                readOnly: _sending,
                                maxLines: 5,
                                minLines: 1,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: InputDecoration(
                                  hintText: 'Write a message…',
                                  filled: true,
                                  fillColor: colorScheme.surfaceContainerHigh,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    borderSide: BorderSide.none,
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(24),
                                    borderSide: BorderSide(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.5,
                                      ),
                                      width: 1.2,
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                ),
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 46,
                              height: 46,
                              child: IconButton.filled(
                                tooltip: 'Send message',
                                style: IconButton.styleFrom(
                                  backgroundColor: hasText || _sending
                                      ? colorScheme.primary
                                      : colorScheme.surfaceContainerHighest,
                                  foregroundColor: hasText || _sending
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurfaceVariant,
                                ),
                                icon: _sending
                                    ? SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: colorScheme.onPrimary,
                                        ),
                                      )
                                    : const Icon(Icons.send_rounded, size: 20),
                                onPressed: (_sending || !hasText)
                                    ? null
                                    : _sendMessage,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
