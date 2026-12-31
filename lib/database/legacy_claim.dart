/// Decision for rescuing a pre-account (legacy) local database.
///
/// Before per-account stores existed, everyone used one database. At
/// upgrade, `legacy_owner` recorded who was signed in; if nobody was, it
/// was written as '' and the legacy data became unreachable after the
/// first sign-in. An unclaimed legacy store may be claimed by the first
/// signed-in account only when that account has no data of its own yet.
/// Nothing is ever deleted by claiming: the account store stays on disk.
enum LegacyClaimDecision { legacy, account, signedOut, claim }

LegacyClaimDecision decideLegacyClaim({
  required String? legacyOwner,
  required String? uid,
  required bool legacyHasData,
  required bool accountHasData,
}) {
  if (uid == null) return LegacyClaimDecision.signedOut;
  if (legacyOwner == uid) return LegacyClaimDecision.legacy;
  final unclaimed = legacyOwner == null || legacyOwner.isEmpty;
  if (unclaimed && legacyHasData && !accountHasData) {
    return LegacyClaimDecision.claim;
  }
  return LegacyClaimDecision.account;
}
