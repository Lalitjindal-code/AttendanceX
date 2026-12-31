const {signedIn} = require("../guard");

// SEC2-02: FCM device registration goes through the backend so a per-UID
// cap can actually be enforced. Firestore rules cannot count a user's
// existing documents, so direct client writes allowed unlimited
// fcm_devices docs (quota abuse + token squatting). The backend verifies
// the caller's ID token, rejects device IDs owned by someone else, prunes
// the oldest devices beyond the cap, and writes with the Admin SDK.
// Firestore rules deny direct client create/update; deploy order matters:
// backend first, then the app update, then the rules (see NEXT_STEPS).
const MAX_DEVICES_PER_USER = 5;
const DEVICE_ID = /^[a-f0-9]{48}$/;

async function registerDevice(admin, uid, deviceId, token) {
  if (typeof deviceId !== "string" || !DEVICE_ID.test(deviceId)) {
    return {error: "invalid-device", status: 400};
  }
  if (typeof token !== "string" || token.length < 10 || token.length > 4096) {
    return {error: "invalid-token", status: 400};
  }
  const db = admin.firestore();
  const collection = db.collection("fcm_devices");
  const existing = await collection.doc(deviceId).get();
  if (existing.exists && existing.data()?.uid !== uid) {
    // Device ID already owned by another account: refuse to take it over.
    return {error: "device-owned-by-other", status: 409};
  }
  const mine = await collection.where("uid", "==", uid).get();
  const docs = [];
  mine.forEach((doc) => docs.push(doc));
  const isNew = !docs.some((doc) => doc.id === deviceId);
  let pruned = 0;
  if (isNew && docs.length >= MAX_DEVICES_PER_USER) {
    const oldestFirst = [...docs].sort((a, b) => {
      const at = a.data()?.updatedAt?.toMillis?.() ?? 0;
      const bt = b.data()?.updatedAt?.toMillis?.() ?? 0;
      return at - bt;
    });
    const excess = docs.length - MAX_DEVICES_PER_USER + 1;
    for (const doc of oldestFirst.slice(0, excess)) {
      await doc.ref.delete();
      pruned++;
    }
  }
  const FieldValue = admin.firestore.FieldValue;
  await collection.doc(deviceId).set({
    uid,
    token,
    updatedAt: FieldValue ? FieldValue.serverTimestamp() : new Date(),
  });
  return {registered: true, pruned};
}

async function handler(req, res, admin, claims) {
  const body = typeof req.body === "string"
    ? JSON.parse(req.body || "{}")
    : (req.body || {});
  const result = await registerDevice(
    admin, claims.uid, body.deviceId, body.token);
  if (result.error) return res.status(result.status).json({error: result.error});
  return res.status(200).json(result);
}

module.exports = signedIn("POST", handler);
module.exports.registerDevice = registerDevice;
module.exports.handler = handler;
module.exports.MAX_DEVICES_PER_USER = MAX_DEVICES_PER_USER;
