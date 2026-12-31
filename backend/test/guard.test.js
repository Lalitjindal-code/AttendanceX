const test = require("node:test");
const assert = require("node:assert/strict");
const {protect} = require("../guard");
for (const [header,claims,expected] of [
  ["",null,401],["Bearer test",null,401],["Bearer test",{admin:false},403],
  ["Bearer test",{admin:"true"},403],["Bearer test",{admin:true},200],
  ["Bearer t",{email:"lalitjindal519@gmail.com",email_verified:true},200],
  ["Bearer t",{email:"lalitjindal519@gmail.com",email_verified:false},403],
  ["Bearer t",{email:"someone@example.com",email_verified:true},403]
]) test("access "+JSON.stringify(claims)+" "+header,async()=>{
  const sdk={auth:()=>({verifyIdToken:async()=>claims})};
  const route=protect("GET",(_req,res)=>res.status(200).end(),()=>sdk);
  const res={setHeader(){},status(n){this.code=n;return this},end(){}};
  await route({method:"GET",headers:{authorization:header}},res);
  assert.equal(res.code,expected);
});
