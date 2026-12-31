import 'package:attendify/features/admin/services/admin_users_pagination.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('collects pages until next cursor is null', () async {
    final pages = <String?, Map<String, dynamic>>{
      null: {
        'users': [
          {'name': 'A'},
        ],
        'next': 'a',
      },
      'a': {
        'users': [
          {'name': 'B'},
        ],
        'next': null,
      },
    };
    final users = await collectAdminUsers((cursor) async => pages[cursor]!);
    expect(users, hasLength(2));
  });

  test('rejects a repeated cursor instead of looping', () async {
    await expectLater(
      collectAdminUsers((_) async => {'users': const [], 'next': 'same'}),
      throwsFormatException,
    );
  });

  test('rejects malformed users and cursor values', () async {
    await expectLater(
      collectAdminUsers((_) async => {'users': 'nope', 'next': null}),
      throwsFormatException,
    );
    await expectLater(
      collectAdminUsers((_) async => {'users': const [], 'next': 3}),
      throwsFormatException,
    );
  });
}
