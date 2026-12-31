import 'package:attendify/database/legacy_claim.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('decideLegacyClaim', () {
    test('signed out never claims', () {
      expect(
        decideLegacyClaim(
          legacyOwner: '',
          uid: null,
          legacyHasData: true,
          accountHasData: false,
        ),
        LegacyClaimDecision.signedOut,
      );
    });

    test('recorded owner keeps legacy store', () {
      expect(
        decideLegacyClaim(
          legacyOwner: 'u1',
          uid: 'u1',
          legacyHasData: false,
          accountHasData: true,
        ),
        LegacyClaimDecision.legacy,
      );
    });

    test('unclaimed legacy data is claimed by empty account', () {
      for (final owner in [null, '']) {
        expect(
          decideLegacyClaim(
            legacyOwner: owner,
            uid: 'u1',
            legacyHasData: true,
            accountHasData: false,
          ),
          LegacyClaimDecision.claim,
        );
      }
    });

    test('declined prompt never claims again for that account', () {
      expect(
        decideLegacyClaim(
          legacyOwner: '',
          uid: 'u1',
          legacyHasData: true,
          accountHasData: false,
          declined: true,
        ),
        LegacyClaimDecision.account,
      );
    });

    test('no claim when account already has data', () {
      expect(
        decideLegacyClaim(
          legacyOwner: '',
          uid: 'u1',
          legacyHasData: true,
          accountHasData: true,
        ),
        LegacyClaimDecision.account,
      );
    });

    test('no claim when legacy is empty or owned by someone else', () {
      expect(
        decideLegacyClaim(
          legacyOwner: '',
          uid: 'u1',
          legacyHasData: false,
          accountHasData: false,
        ),
        LegacyClaimDecision.account,
      );
      expect(
        decideLegacyClaim(
          legacyOwner: 'other',
          uid: 'u1',
          legacyHasData: true,
          accountHasData: false,
        ),
        LegacyClaimDecision.account,
      );
    });
  });
}
