import '../../../core/widgets/account_widgets.dart';
import '../services/admin_users_pagination.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  late Future<List<dynamic>> _usersFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _usersFuture = _fetchUsers();
  }

  Future<List<dynamic>> _fetchUsers() async {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) throw StateError('Sign in again');
    return collectAdminUsers((cursor) async {
      final response = await http
          .get(
            Uri.https('attendify-backend-one.vercel.app', '/api/users', {
              if (cursor != null) 'after': cursor,
            }),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw StateError('User list unavailable');
      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) {
        throw const FormatException('User list response is malformed');
      }
      return data;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Users'),
        actions: [
          IconButton(
            tooltip: 'Refresh users',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _usersFuture = _fetchUsers();
              });
            },
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _usersFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Could not load users. Tap refresh to retry.'),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final users = snapshot.data ?? [];
          if (users.isEmpty) {
            return const Center(child: Text('No users found.'));
          }

          final matches = users
              .where(
                (u) => [
                  u['name'],
                  u['email'],
                  u['branch'],
                  u['semester'],
                ].join(' ').toLowerCase().contains(_query),
              )
              .toList();
          return ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            itemCount: matches.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      AccountBanner(
                        scene: CardScene.campus,
                        label: 'Directory',
                        title: '${users.length} registered',
                        detail: _query.isEmpty
                            ? 'Search by name, email, branch or semester.'
                            : '${matches.length} matches',
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Search users',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (v) =>
                            setState(() => _query = v.toLowerCase().trim()),
                      ),
                    ],
                  ),
                );
              }
              final data = matches[index - 1];
              final name = data['name'] ?? 'Unknown';
              final email = data['email'] ?? 'No email';
              final branch = data['branch'] ?? '-';
              final semester = data['semester'] ?? '-';

              final t = Theme.of(context);
              final c = t.colorScheme;
              return Card(
                elevation: 0,
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(
                    color: c.outlineVariant.withValues(alpha: .55),
                  ),
                ),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: c.primaryContainer,
                    child: Text(
                      name.toString().isNotEmpty
                          ? name.toString().characters.first.toUpperCase()
                          : '?',
                      style: TextStyle(
                        color: c.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(
                    name,
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 3),
                      Text(
                        email,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$branch  ·  Sem $semester',
                        style: t.textTheme.labelSmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
