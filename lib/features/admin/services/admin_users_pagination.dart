typedef AdminUsersPageFetcher =
    Future<Map<String, dynamic>> Function(String? cursor);

/// Collects every page, stopping on a repeated cursor or a hard page cap so a
/// malformed backend response cannot loop forever.
Future<List<dynamic>> collectAdminUsers(
  AdminUsersPageFetcher fetchPage, {
  int maxPages = 100,
}) async {
  final users = <dynamic>[];
  final seenCursors = <String>{};
  String? cursor;
  for (var page = 0; page < maxPages; page++) {
    final data = await fetchPage(cursor);
    final pageUsers = data['users'];
    if (pageUsers is! List) {
      throw const FormatException('User list response is malformed');
    }
    users.addAll(pageUsers);
    final next = data['next'];
    if (next == null) return users;
    if (next is! String || next.isEmpty || !seenCursors.add(next)) {
      throw const FormatException('User list cursor is malformed');
    }
    cursor = next;
  }
  throw const FormatException('User list has too many pages');
}
