import '../../../core/constants/app_colors.dart';
import 'package:attendify/core/utils/remote_doc.dart';
import '../../../core/enums/attendance_status.dart';
import '../../../core/widgets/app_dialog.dart';
import '../../../core/widgets/account_widgets.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:math';
import 'package:intl/intl.dart';

class AdminRemindersScreen extends StatefulWidget {
  const AdminRemindersScreen({super.key});

  @override
  State<AdminRemindersScreen> createState() => _AdminRemindersScreenState();
}

class _AdminRemindersScreenState extends State<AdminRemindersScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _messageController = TextEditingController();
  final _titleController = TextEditingController();
  String _selectedTarget = 'all';
  bool _isSending = false;
  String? _idempotencyKey;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _history =
      FirebaseFirestore.instance
          .collection('sent_reminders')
          .orderBy('sentAt', descending: true)
          .snapshots();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _messageController.dispose();
    _titleController.dispose();

    super.dispose();
  }

  Future<void> _sendReminders() async {
    if (_isSending) return;
    const apiUrl = 'https://attendify-backend-one.vercel.app/api/remind';
    final customMessage = _messageController.text.trim();
    final customTitle = _titleController.text.trim();

    if (customMessage.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Message cannot be empty')));
      return;
    }

    final target = _selectedTarget;
    final approved = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: appDialogTitle(
          c,
          icon: Icons.campaign_outlined,
          title: 'Send notification?',
        ),
        content: Text(
          '${target == "all" ? "All users" : "Users with incomplete profiles"}\n\n$customTitle\n$customMessage',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    _idempotencyKey ??=
        '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 32)}';
    setState(() => _isSending = true);
    bool success = false;
    String responseMessage = '';

    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) throw StateError('Sign in again');
      final response = await http
          .post(
            Uri.parse(apiUrl),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'title': customTitle.isNotEmpty ? customTitle : 'Reminder',
              'message': customMessage,
              'target': target,
              'idempotencyKey': _idempotencyKey,
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        success = true;
        responseMessage = decoded is Map && decoded['message'] is String
            ? decoded['message'] as String
            : 'Reminders sent successfully!';
      } else {
        responseMessage = 'Failed: ${response.statusCode} - ${response.body}';
      }
    } catch (e) {
      responseMessage = 'Error: $e';
    } finally {
      // Save history to Firestore
      try {
        await FirebaseFirestore.instance
            .collection('sent_reminders')
            .add({
              'title': customTitle.isNotEmpty ? customTitle : 'Reminder',
              'message': customMessage,
              'target': target,
              'apiUrl': apiUrl,
              'sentAt': FieldValue.serverTimestamp(),
              'success': success,
              'response': responseMessage,
            })
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('Failed to save history: $e');
      }

      if (mounted) {
        setState(() => _isSending = false);
        final statusEnum = success
            ? AttendanceStatus.present
            : AttendanceStatus.absent;
        final brightness = Theme.of(context).brightness;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              responseMessage,
              style: TextStyle(
                color: AppColors.statusInk(statusEnum, brightness),
              ),
            ),
            backgroundColor: AppColors.statusContainer(statusEnum, brightness),
            behavior: SnackBarBehavior.floating,
          ),
        );
        if (success) {
          _idempotencyKey = null;
          _messageController.clear();
          _titleController.clear();
          _tabController.animateTo(1); // Switch to history tab on success
        }
      }
    }
  }

  Widget _buildSendSection() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AccountBanner(
            scene: CardScene.beacon,
            label: 'Broadcast',
            title: 'Compose notification',
            detail:
                'Review the audience and preview the message before sending.',
          ),
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: Theme.of(
                  context,
                ).colorScheme.outlineVariant.withValues(alpha: .55),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    enabled: !_isSending,
                    controller: _titleController,
                    decoration: InputDecoration(
                      labelText: 'Notification Title (Optional)',
                      hintText: 'e.g., Action Required',
                      prefixIcon: const Icon(Icons.title),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    enabled: !_isSending,
                    controller: _messageController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Message',
                      hintText:
                          'e.g., Please complete your profile as soon as possible.',
                      prefixIcon: const Icon(Icons.message),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedTarget,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Target Audience',
                      prefixIcon: const Icon(Icons.group),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      filled: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All Users')),
                      DropdownMenuItem(
                        value: 'incomplete',
                        child: Text(
                          'Users with Incomplete Profiles',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: _isSending
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _selectedTarget = value);
                            }
                          },
                  ),
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 54,
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isSending ? null : _sendReminders,
                      icon: _isSending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded),
                      label: Text(
                        _isSending
                            ? 'Sending Notification...'
                            : 'Send Notification',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistorySection() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _history,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Could not load notification history.'),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 64,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
                const SizedBox(height: 16),
                Text(
                  'No message history found.',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16.0),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data();
            final title = remoteString(data, 'title', 'Reminder');
            final message = remoteString(data, 'message', '');
            final target = remoteString(data, 'target', 'all');
            final success = remoteBool(data, 'success', false);
            final response = remoteString(data, 'response', '');
            final timestampDate = remoteDate(data, 'sentAt');
            final dateStr = timestampDate != null
                ? DateFormat('MMM dd, yyyy • hh:mm a').format(timestampDate)
                : 'Unknown date';

            final brightness = Theme.of(context).brightness;
            final statusEnum = success
                ? AttendanceStatus.present
                : AttendanceStatus.absent;
            final statusInk = AppColors.statusInk(statusEnum, brightness);
            final statusBg = AppColors.statusContainer(statusEnum, brightness);

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                  color: Theme.of(
                    context,
                  ).colorScheme.outlineVariant.withValues(alpha: .55),
                ),
              ),
              elevation: 0,
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                leading: CircleAvatar(
                  backgroundColor: statusBg,
                  child: Icon(
                    success ? Icons.check_circle_rounded : Icons.error_rounded,
                    color: statusInk,
                  ),
                ),
                title: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  dateStr,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (message.isNotEmpty) ...[
                          Text(
                            'Message:',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            message,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                        ],
                        Text(
                          'Target:',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          target == 'all' ? 'All Users' : 'Incomplete Profiles',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Response:',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          response,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: statusInk),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification Center'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.send_rounded), text: 'Send'),
            Tab(icon: Icon(Icons.history_rounded), text: 'History'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_buildSendSection(), _buildHistorySection()],
      ),
    );
  }
}
