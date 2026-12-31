const {protect} = require("../guard");

async function listUsers(req,res,admin,uid) {
  const cursor = req.query?.after;
  if (cursor !== undefined && (typeof cursor !== "string" || !cursor || cursor.length > 128 || cursor.includes("/"))) {
    return res.status(400).end();
  }
  let query = admin.firestore().collection("users").orderBy(admin.firestore.FieldPath.documentId());
  if (cursor) query = query.startAfter(cursor);
  const {docs} = await query.limit(101).get();
  const users = docs.slice(0,100).map(doc => {
    const {name,email,branch,semester,updatedAt} = doc.data();
    const str = v => (typeof v === "string" ? v : null);
    return {id:doc.id,name:str(name),email:str(email),branch:str(branch),
      semester:(typeof semester === "string" || typeof semester === "number") ? semester : null,
      updatedAt:updatedAt?.toDate?.()?.toISOString() || null};
  });
  // Audit trail for bulk PII export (admin_access_log is client-denied by
  // default rules; only the Admin SDK writes it).
  try {
    await admin.firestore().collection("admin_access_log").add({
      uid: uid || null, action: "list_users", cursor: cursor || null,
      count: users.length, time: Date.now(),
    });
  } catch (_) { /* export must not fail on audit write */ }
  return res.status(200).json({users, next:docs.length > 100 ? users[99].id : null});
}

module.exports = protect("GET", listUsers);
module.exports.listUsers = listUsers;
