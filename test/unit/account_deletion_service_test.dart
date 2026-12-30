import 'dart:convert';

import 'package:attendify/features/auth/services/account_deletion_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  AccountDeletionService service(
    Future<http.Response> Function(http.Request) handler, {
    String? token = 'token',
  }) {
    return AccountDeletionService(
      client: MockClient(handler),
      tokenProvider: () async => token,
      endpoint: Uri.parse('https://example.test/api/account'),
    );
  }

  test('deleted outcome parses retained images', () async {
    final result = await service((request) async {
      expect(request.method, 'DELETE');
      expect(request.headers['Authorization'], 'Bearer token');
      return http.Response(
        jsonEncode({'deleted': true, 'retainedImages': 2}),
        200,
      );
    }).deleteAccount();
    expect(result.outcome, AccountDeletionOutcome.deleted);
    expect(result.retainedImages, 2);
  });

  test('401 maps to reauthRequired, 403 to forbidden, 500 to failed',
      () async {
    for (final (status, outcome) in [
      (401, AccountDeletionOutcome.reauthRequired),
      (403, AccountDeletionOutcome.forbidden),
      (500, AccountDeletionOutcome.failed),
    ]) {
      final result = await service(
        (_) async => http.Response('{}', status),
      ).deleteAccount();
      expect(result.outcome, outcome);
    }
  });

  test('missing token and network error are handled', () async {
    final noToken = await service(
      (_) async => http.Response('{}', 200),
      token: null,
    ).deleteAccount();
    expect(noToken.outcome, AccountDeletionOutcome.reauthRequired);

    final offline = await service(
      (_) async => throw http.ClientException('offline'),
    ).deleteAccount();
    expect(offline.outcome, AccountDeletionOutcome.failed);
  });
}
