const admin = require("firebase-admin");
function services() {
  if (!admin.apps.length) {
    const key = process.env.FIREBASE_SERVICE_ACCOUNT;
    admin.initializeApp(key ? {credential:admin.credential.cert(JSON.parse(key))} : {});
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
      if (claims.admin !== true) return res.status(403).end();
      return await handler(req, res, sdk, claims.uid);
    } catch (error) {
      console.error("Admin operation failed", error.code || "unknown");
      return res.status(500).json({error:"Operation failed"});
    }
  };
}
module.exports = {protect};
