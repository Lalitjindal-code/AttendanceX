const {protect} = require("../guard");

async function listUsers(req,res,admin) {
  const cursor = req.query?.after;
  if (cursor !== undefined && (typeof cursor !== "string" || !cursor || cursor.length > 128 || cursor.includes("/"))) {
    return res.status(400).end();
  }
  let query = admin.firestore().collection("users").orderBy(admin.firestore.FieldPath.documentId());
  if (cursor) query = query.startAfter(cursor);
  const {docs} = await query.limit(101).get();
  const users = docs.slice(0,100).map(doc => {
    const {name,email,branch,semester,updatedAt} = doc.data();
    return {id:doc.id,name,email,branch,semester,updatedAt:updatedAt?.toDate?.()?.toISOString() || null};
  });
  return res.status(200).json({users, next:docs.length > 100 ? users[99].id : null});
}

module.exports = protect("GET", listUsers);
module.exports.listUsers = listUsers;
