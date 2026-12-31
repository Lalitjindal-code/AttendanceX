import 'dart:convert';

import 'package:http/http.dart' as http;

enum AccountDeletionOutcome { deleted, reauthRequired, forbidden, failed }

class AccountDeletionResult {
  const AccountDeletionResult(this.outcome, {this.retainedImages = 0});

  final AccountDeletionOutcome outcome;

  /// Uploaded images the backend could not destroy (no Cloudinary secret
  /// configured). Surfaced honestly instead of pretending full deletion.
  final int retainedImages;
}

/// Calls the backend account-deletion endpoint. The backend verifies a
/// fresh ID token, deletes cloud data, and deletes the Auth user last.
class AccountDeletionService {
  AccountDeletionService({
    http.Client? client,
    required Future<String?> Function() tokenProvider,
    Uri? endpoint,
  }) : _client = client ?? http.Client(),
       _tokenProvider = tokenProvider,
       _endpoint =
           endpoint ??
           Uri.https('attendify-backend-one.vercel.app', '/api/account');

  final http.Client _client;
  final Future<String?> Function() _tokenProvider;
  final Uri _endpoint;

  Future<AccountDeletionResult> deleteAccount() async {
    final token = await _tokenProvider();
    if (token == null || token.isEmpty) {
      return const AccountDeletionResult(AccountDeletionOutcome.reauthRequired);
    }
    try {
      final response = await _client
          .delete(_endpoint, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        var retained = 0;
        try {
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          retained = (body['retainedImages'] as num?)?.toInt() ?? 0;
        } catch (_) {}
        return AccountDeletionResult(
          AccountDeletionOutcome.deleted,
          retainedImages: retained,
        );
      }
      if (response.statusCode == 401) {
        return const AccountDeletionResult(
          AccountDeletionOutcome.reauthRequired,
        );
      }
      if (response.statusCode == 403) {
        return const AccountDeletionResult(AccountDeletionOutcome.forbidden);
      }
      return const AccountDeletionResult(AccountDeletionOutcome.failed);
    } catch (_) {
      return const AccountDeletionResult(AccountDeletionOutcome.failed);
    }
  }
}
