/// Decision for rescuing a pre-account (legacy) local database.
///
/// Before per-account stores existed, everyone used one database. At
/// upgrade, `legacy_owner` recorded who was signed in; if nobody was, it
/// was written as '' and the legacy data became unreachable after the
/// first sign-in. An unclaimed legacy store may be offered to the first
/// signed-in account only when that account has no data of its own yet,
/// and only claimed after the user explicitly accepts the prompt —
/// never automatically. Nothing is ever deleted by claiming or by
/// declining: both stores stay on disk.
enum LegacyClaimDecision { legacy, account, signedOut, claim }

LegacyClaimDecision decideLegacyClaim({
  required String? legacyOwner,
  required String? uid,
  required bool legacyHasData,
  required bool accountHasData,

  /// The user already declined the claim prompt for this account; do not
  /// ask again and never claim on their behalf.
  bool declined = false,
}) {
  if (uid == null) return LegacyClaimDecision.signedOut;
  if (legacyOwner == uid) return LegacyClaimDecision.legacy;
  final unclaimed = legacyOwner == null || legacyOwner.isEmpty;
  if (unclaimed && legacyHasData && !accountHasData && !declined) {
    return LegacyClaimDecision.claim;
  }
  return LegacyClaimDecision.account;
}
