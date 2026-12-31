const {protect} = require("../guard");
const {createHash} = require("node:crypto");

async function send(req,res,admin,uid) {
  const {title,message,target,idempotencyKey} = req.body || {};
  if (!["all","incomplete"].includes(target) ||
      typeof title !== "string" || !title.trim() || title.length > 100 ||
      typeof message !== "string" || !message.trim() || Buffer.byteLength(message)>2000 ||
      (idempotencyKey !== undefined &&
        (typeof idempotencyKey !== "string" || !/^[A-Za-z0-9_-]{16,80}$/.test(idempotencyKey)))) {
    return res.status(400).json({error:"Invalid notification"});
  }
  const db = admin.firestore();
  const throttle = db.collection("broadcast_limits").doc(uid);
  const digest = createHash("sha256").update(JSON.stringify([title,message,target])).digest("hex");
  const log = db.collection("broadcast_audit").doc();
  const request = idempotencyKey
    ? db.collection("broadcast_requests").doc(`${uid}_${idempotencyKey}`)
    : null;
  let replay;
  const allowed = await db.runTransaction(async tx => {
    if (request) {
      const existing = (await tx.get(request)).data();
      if (existing) {
        if (existing.digest !== digest) return "conflict";
        replay = existing;
        return false;
      }
    }
    const previous = (await tx.get(throttle)).data();
    const now = Date.now();
    if (previous && now - previous.time < (previous.digest === digest ? 300000 : 60000)) return false;
    tx.set(throttle,{time:now,digest});
    tx.set(log,{uid,target,time:now,digest,state:"started"});
    if (request) tx.set(request,{uid,digest,time:now,state:"started"});
    return true;
  });
  if (allowed === "conflict") {
    return res.status(409).json({error:"Idempotency key was used for a different notification"});
  }
  if (!allowed) {
    if (replay?.state === "finished") {
      return res.status(200).json({
        sent:replay.sent, failed:replay.failed, replayed:true,
        message:"Delivered to FCM: "+replay.sent+", failed: "+replay.failed,
      });
    }
    return res.status(429).json({error:"Please wait before sending again"});
  }
  // A failure after the throttle transaction must not leave the audit /
  // idempotency records stuck in "started" (same key would 429 forever).
  let sent=0, failed=0;
  const markFailed = async () => {
    await log.update({sent,failed,state:"failed"}).catch(()=>{});
    if (request) await request.update({sent,failed,state:"failed"}).catch(()=>{});
  };
  try {
  const devices = new Map();
  let pageToken;
  do {
    const page = await admin.auth().listUsers(1000,pageToken);
    pageToken = page.pageToken;
    const ids = page.users.filter(u=>!u.disabled).map(u=>u.uid);
    for (let i=0;i<ids.length;i+=30) {
      let batch = ids.slice(i,i+30);
      if (target === "incomplete") {
        const profiles = await db.getAll(...batch.map(id=>db.collection("users").doc(id)));
        batch = profiles.filter(p=>p.data()?.complete !== true).map(p=>p.id);
      }
      if (!batch.length) continue;
      const snapshot = await db.collection("fcm_devices").where("uid","in",batch).get();
      snapshot.forEach(doc=>{
        const token = doc.data().token;
        // Skip malformed (non-string) tokens: one bad doc must not throw
        // the whole multicast chunk. Keep every doc per token so dead
        // tokens can be cleaned up completely, not one duplicate at a time.
        if (typeof token === "string" && token.length >= 10) {
          if (!devices.has(token)) devices.set(token,[]);
          devices.get(token).push(doc);
        }
      });
    }
  } while(pageToken);
  const tokens = [...devices.keys()];
  // Explicit pre-send cap: an audience too large for one serverless run
  // fails loudly before anything is sent, never a silent partial send.
  const MAX_BROADCAST_TOKENS = 10000;
  if (tokens.length > MAX_BROADCAST_TOKENS) {
    await markFailed();
    return res.status(413).json({error:"Audience too large for one broadcast"});
  }
  for(let i=0;i<tokens.length;i+=500) {
    const chunk=tokens.slice(i,i+500);
    const result=await admin.messaging().sendEachForMulticast({
      tokens:chunk, notification:{title,body:message}
    });
    sent+=result.successCount;
    failed+=result.failureCount;
    await Promise.all(result.responses.map(async (r,index)=>{
      if (["messaging/registration-token-not-registered","messaging/invalid-registration-token"].includes(r.error?.code)) {
        const docs=devices.get(chunk[index]) || [];
        await Promise.all(docs.map(doc =>
          doc.ref.delete({lastUpdateTime:doc.updateTime}).catch(()=>{})));
      }
    }));
  }
  await log.update({sent,failed,state:"finished"});
  if (request) await request.update({sent,failed,state:"finished"});
  return res.status(200).json({sent,failed,message:"Delivered to FCM: "+sent+", failed: "+failed});
  } catch (_) {
    await markFailed();
    return res.status(502).json({error:"Broadcast failed",sent,failed});
  }
}
module.exports = protect("POST",send);
module.exports.send = send;
