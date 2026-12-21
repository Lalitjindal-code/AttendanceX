const assert=require('node:assert/strict');
const host=process.env.FIRESTORE_EMULATOR_HOST;
if (!/^127\.0\.0\.1:\d+$/.test(host)) throw Error('Local emulator only');
const base='http://'+host+'/v1/projects/demo-attendify/databases/(default)/documents/';
const encode=x=>Buffer.from(JSON.stringify(x)).toString('base64url');
async function check(uid,path,expected,fields,admin=false) {
 const headers={'Content-Type':'application/json'};
 if(uid) headers.Authorization='Bearer '+encode({alg:'none',typ:'JWT'})+'.'+encode({sub:uid,user_id:uid,aud:'demo-attendify',iss:'https://securetoken.google.com/demo-attendify',iat:Math.floor(Date.now()/1000),exp:Math.floor(Date.now()/1000)+600,admin})+'.';
 const result=await fetch(base+path,{headers,method:fields?'PATCH':'GET',body:fields?JSON.stringify({fields}):undefined});
 console.log(uid,path,result.status);
 assert.equal(result.status,expected,await result.text());
}
(async()=>{
 const user={name:{stringValue:'Student'}};
 await check('a','users/a',200,user);
 await check('b','users/a',403);
 await check(null,'users/a',403);
 await check('b','users/a',200,null,true);
 await check('a','users/a',403,{admin:{booleanValue:true}});
 await check('a','users/a/backups/latest',200,{schema:{integerValue:'2'},uid:{stringValue:'a'},revision:{stringValue:'a'.repeat(64)},count:{integerValue:'1'}});
 await check('b','users/a/backups/latest',403);
 await check('a','users/a/backups/latest/chunks/'+'a'.repeat(64)+'-0',200,{data:{bytesValue:'AQID'}});
 await check('a','fcm_devices/'+'a'.repeat(48),200,{uid:{stringValue:'a'},token:{stringValue:'dummy'}});
 await check('b','fcm_devices/'+'a'.repeat(48),403,{uid:{stringValue:'b'},token:{stringValue:'dummy'}});
 await check('a','feedbacks/one',200,{userId:{stringValue:'a'},status:{stringValue:'new'}});
 await check('b','feedbacks/one',403);
 console.log('12 emulator checks passed');
})().catch(e=>{console.error(e);process.exitCode=1});
