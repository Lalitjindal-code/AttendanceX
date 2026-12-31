const admin = require("firebase-admin");
function services() {
  if (!admin.apps.length) {
    const key = process.env.FIREBASE_SERVICE_ACCOUNT;
    if (!key) {
      // Fail fast: silently falling back to ambient ADC can run with the
      // wrong identity or fail opaquely per-request.
      throw new Error("FIREBASE_SERVICE_ACCOUNT is not configured");
    }
    let parsed;
    try { parsed = JSON.parse(key); } catch (_) {
      throw new Error("FIREBASE_SERVICE_ACCOUNT is not valid JSON");
    }
    admin.initializeApp({credential:admin.credential.cert(parsed)});
  }
  return admin;
}

function protect(method, handler, getAdmin = services) {
  return async (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    if (req.method !== method) return res.status(405).end();
    const match = /^Bearer ([^ ]+)$/i.exec(req.headers?.authorization || "");
    if (!match) return res.status(401).end();
    try {
      const sdk = getAdmin();
      const claims = await sdk.auth().verifyIdToken(match[1], true).catch(() => null);
      if (!claims) return res.status(401).end();
      // Keep in sync with admin() in firestore.rules: the admin custom
      // claim, or the owner's verified email until that claim is set.
      // Once the claim exists, remove the email fallback in both places.
      if (!isAdminClaims(claims)) return res.status(403).end();
      return await handler(req, res, sdk, claims.uid);
    } catch (error) {
      console.error("Admin operation failed", error.code || "unknown");
      return res.status(500).json({error:"Operation failed"});
    }
  };
}
function isAdminClaims(claims) {
  return claims.admin === true ||
    (claims.email_verified === true &&
      claims.email === "lalitjindal519@gmail.com");
}

// Any signed-in user, with a fresh authentication (reauth) requirement.
// Used for account self-deletion: a stolen long-lived session must not be
// enough to destroy the account.
function authenticate(method, handler, getAdmin = services) {
  return async (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    if (req.method !== method) return res.status(405).end();
    const match = /^Bearer ([^ ]+)$/i.exec(req.headers?.authorization || "");
    if (!match) return res.status(401).end();
    try {
      const sdk = getAdmin();
      const claims = await sdk.auth().verifyIdToken(match[1], true).catch(() => null);
      if (!claims || !claims.uid) return res.status(401).end();
      const authAgeSeconds = Math.floor(Date.now() / 1000) - (claims.auth_time || 0);
      if (!claims.auth_time || authAgeSeconds > 300 || authAgeSeconds < -60) {
        return res.status(401).json({error: "reauth-required"});
      }
      return await handler(req, res, sdk, claims);
    } catch (error) {
      console.error("Authenticated operation failed", error.code || "unknown");
      return res.status(500).json({error: "Operation failed"});
    }
  };
}
// Any signed-in user, no fresh-auth requirement. Used for low-risk
// self-service writes (FCM device registration) where forcing reauth
// every token refresh would break the flow.
function signedIn(method, handler, getAdmin = services) {
  return async (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    if (req.method !== method) return res.status(405).end();
    const match = /^Bearer ([^ ]+)$/i.exec(req.headers?.authorization || "");
    if (!match) return res.status(401).end();
    try {
      const sdk = getAdmin();
      const claims = await sdk.auth().verifyIdToken(match[1], true).catch(() => null);
      if (!claims || !claims.uid) return res.status(401).end();
      return await handler(req, res, sdk, claims);
    } catch (error) {
      console.error("Signed-in operation failed", error.code || "unknown");
      return res.status(500).json({error: "Operation failed"});
    }
  };
}
module.exports = {protect, authenticate, signedIn, isAdminClaims};
