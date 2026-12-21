const {protect} = require("../guard");
const {createHash} = require("node:crypto");

async function send(req,res,admin,uid) {
  const {title,message,target} = req.body || {};
  if (!["all","incomplete"].includes(target) ||
      typeof title !== "string" || !title.trim() || title.length > 100 ||
      typeof message !== "string" || !message.trim() || Buffer.byteLength(message)>2000) {
    return res.status(400).json({error:"Invalid notification"});
  }
  const db = admin.firestore();
  const throttle = db.collection("broadcast_limits").doc(uid);
  const digest = createHash("sha256").update(JSON.stringify([title,message,target])).digest("hex");
  const log = db.collection("broadcast_audit").doc();
  const allowed = await db.runTransaction(async tx => {
    const previous = (await tx.get(throttle)).data();
    const now = Date.now();
    if (previous && now - previous.time < (previous.digest === digest ? 300000 : 60000)) return false;
    tx.set(throttle,{time:now,digest});
    tx.set(log,{uid,target,time:now,digest,state:"started"});
    return true;
  });
  if (!allowed) return res.status(429).json({error:"Please wait before sending again"});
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
        if (token) devices.set(token,doc);
      });
    }
  } while(pageToken);
  const tokens = [...devices.keys()];
  let sent=0, failed=0;
  for(let i=0;i<tokens.length;i+=500) {
    const chunk=tokens.slice(i,i+500);
    const result=await admin.messaging().sendEachForMulticast({
      tokens:chunk, notification:{title,body:message}
    });
    sent+=result.successCount;
    failed+=result.failureCount;
    await Promise.all(result.responses.map(async (r,index)=>{
      if (["messaging/registration-token-not-registered","messaging/invalid-registration-token"].includes(r.error?.code)) {
        const doc=devices.get(chunk[index]);
        await doc.ref.delete({lastUpdateTime:doc.updateTime}).catch(()=>{});
      }
    }));
  }
  await log.update({sent,failed,state:"finished"});
  return res.status(200).json({sent,failed,message:"Delivered to FCM: "+sent+", failed: "+failed});
}
module.exports = protect("POST",send);
module.exports.send = send;
