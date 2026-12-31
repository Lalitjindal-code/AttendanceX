const {authenticate, isAdminClaims} = require("../guard");

// Deletes every cloud record owned by the caller, then the Auth user last
// so a failed run can simply be retried with a fresh token. Idempotent:
// already-empty collections are fine. Cloudinary images uploaded through
// the unsigned preset cannot be destroyed without an API secret; when
// CLOUDINARY_API_SECRET is not configured they are counted and reported
// as retained instead of being silently forgotten.
async function deleteQuery(db, collection, field, uid, collect) {
  let deleted = 0;
  for (;;) {
    const snapshot = await db
      .collection(collection)
      .where(field, "==", uid)
      .limit(500)
      .get();
    if (snapshot.empty) return deleted;
    const batch = db.batch();
    snapshot.forEach((doc) => {
      if (collect) collect(doc.data());
      batch.delete(doc.ref);
    });
    await batch.commit();
    deleted += snapshot.size;
    if (snapshot.size < 500) return deleted;
  }
}

async function deleteAccount(admin, uid) {
  const db = admin.firestore();
  const imageUrls = [];
  const collectImage = (data) => {
    if (typeof data?.imageUrl === "string" && data.imageUrl) {
      imageUrls.push(data.imageUrl);
    }
  };
  const counts = {};
  counts.fcmDevices = await deleteQuery(db, "fcm_devices", "uid", uid);
  counts.feedbacks = await deleteQuery(
    db, "feedbacks", "userId", uid, collectImage,
  );
  counts.scheduleRequests = await deleteQuery(
    db, "schedule_requests", "userId", uid, collectImage,
  );
  counts.broadcastAudit = await deleteQuery(
    db, "broadcast_audit", "uid", uid,
  );
  await db.recursiveDelete(db.collection("users").doc(uid));
  await db.collection("broadcast_limits").doc(uid).delete();

  let retainedImages = imageUrls.length;
  if (process.env.CLOUDINARY_API_SECRET && process.env.CLOUDINARY_API_KEY && imageUrls.length) {
    retainedImages = await destroyCloudinaryImages(imageUrls);
  }

  await admin.auth().deleteUser(uid);
  return {deleted: true, counts, retainedImages};
}

async function destroyCloudinaryImages(imageUrls) {
  const {createHash} = require("node:crypto");
  let retained = 0;
  for (const url of imageUrls) {
    try {
      const parsed = new URL(url);
      // Never send a signed destroy to a foreign cloud: only our pinned
      // tenant (same pin as firestore.rules) may receive credentials.
      if (parsed.protocol !== "https:" ||
          parsed.hostname !== "res.cloudinary.com" ||
          !parsed.pathname.startsWith("/ygcexv3a/")) {
        retained++;
        continue;
      }
      const parts = parsed.pathname.split("/").filter(Boolean);
      // /<cloud>/image/upload/v<version>/<public_id>.<ext>
      const uploadIndex = parts.indexOf("upload");
      if (uploadIndex < 1) throw new Error("unexpected image url");
      const cloud = parts[0];
      const rest = parts.slice(uploadIndex + 1);
      if (rest[0]?.startsWith("v")) rest.shift();
      const publicId = rest.join("/").replace(/\.[^.]+$/, "");
      const timestamp = Math.floor(Date.now() / 1000);
      const signature = createHash("sha1")
        .update(
          `public_id=${publicId}&timestamp=${timestamp}` +
            process.env.CLOUDINARY_API_SECRET,
        )
        .digest("hex");
      const body = new URLSearchParams({
        public_id: publicId,
        timestamp: String(timestamp),
        api_key: process.env.CLOUDINARY_API_KEY || "",
        signature,
      });
      const response = await fetch(
        `https://api.cloudinary.com/v1_1/${cloud}/image/destroy`,
        {method: "POST", body, signal: AbortSignal.timeout(10000)},
      );
      const result = await response.json().catch(() => ({}));
      if (result.result !== "ok" && result.result !== "not found") {
        retained++;
      }
    } catch (_) {
      retained++;
    }
  }
  return retained;
}

async function handler(req, res, admin, claims) {
  if (isAdminClaims(claims)) {
    // Prevent the owner/admin locking themselves out from the app.
    return res.status(403).json({error: "Admin account cannot self-delete"});
  }
  const result = await deleteAccount(admin, claims.uid);
  return res.status(200).json(result);
}

module.exports = authenticate("DELETE", handler);
module.exports.deleteAccount = deleteAccount;
module.exports.handler = handler;
