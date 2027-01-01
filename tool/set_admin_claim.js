// Sets the { admin: true } custom claim on one Firebase Auth user,
// preserving any existing custom claims.
//
// PREPARED ONLY — run manually by the project owner when ready to move
// admin access from the verified-email fallback in firestore.rules /
// backend/guard.js to a custom claim. The email fallback stays in place
// until this has been run and verified; do not remove it first.
//
// Usage (from the repo root, after `cd backend && npm ci`):
//   FIREBASE_SERVICE_ACCOUNT='<service-account JSON>' \
//     node tool/set_admin_claim.js <uid>
// or with Application Default Credentials:
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
//     node tool/set_admin_claim.js <uid>
//
// The user must sign out/in (or refresh their ID token) afterwards for
// the new claim to appear in request.auth.token.
'use strict';

let admin;
try {
  admin = require('firebase-admin');
} catch (_) {
  // firebase-admin is a backend/ dependency; resolve it from there when
  // this script is run from the repo root.
  admin = require('../backend/node_modules/firebase-admin');
}

async function main() {
  const uid = process.argv[2];
  if (!uid || process.argv.length !== 3) {
    console.error('Usage: node tool/set_admin_claim.js <uid>');
    process.exitCode = 2;
    return;
  }

  if (process.env.FIREBASE_SERVICE_ACCOUNT) {
    let parsed;
    try {
      parsed = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT);
    } catch (_) {
      throw new Error('FIREBASE_SERVICE_ACCOUNT is not valid JSON');
    }
    admin.initializeApp({ credential: admin.credential.cert(parsed) });
  } else if (process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    admin.initializeApp({ credential: admin.credential.applicationDefault() });
  } else {
    throw new Error(
      'Set FIREBASE_SERVICE_ACCOUNT (JSON) or GOOGLE_APPLICATION_CREDENTIALS (path)',
    );
  }

  const user = await admin.auth().getUser(uid);
  const existing = user.customClaims || {};
  if (existing.admin === true) {
    console.log(`uid ${uid} already has admin:true; nothing to do.`);
    return;
  }
  await admin.auth().setCustomUserClaims(uid, { ...existing, admin: true });
  const updated = await admin.auth().getUser(uid);
  console.log(
    `uid ${uid} claims now: ${JSON.stringify(updated.customClaims || {})}`,
  );
  console.log('Ask the user to sign out/in to refresh their ID token.');
}

main().catch((error) => {
  console.error(error.message || error);
  process.exitCode = 1;
});
