const test = require('node:test');
const assert = require('node:assert/strict');
const {send} = require('../api/remind');
const response = () => ({ status(n){this.code=n;return this}, json(body){this.body=body} });
test('invalid or missing audience never broadcasts',async()=>{
  for(const target of [undefined,'','everyone']){
    const res=response();
    await send({body:{title:'A',message:'B',target}},res,{},'admin');
    assert.equal(res.code,400);
  }
});
test('paginate, deduplicate, split sends and throttle repeats',async()=>{
  const sizes=[];
  let throttle;
  const db={
    runTransaction:fn=>fn({
      get:async()=>({data:()=>throttle}),
      set:(ref,value)=>{if(ref.name==='broadcast_limits')throttle=value}
    }),
    collection:name=>({
      doc:()=>({name,update:async()=>{}}),
      where:(_k,_op,ids)=>({get:async()=>ids.map(uid=>({data:()=>({token:'token-'+uid.padStart(10,'0')})}))})
    })
  };
  const fake={
    firestore:()=>db,
    auth:()=>({listUsers:async(_size,token)=>token ?
      {users:[{uid:'1'},{uid:'1001'}]} :
      {users:Array.from({length:1000},(_,i)=>({uid:String(i)})),pageToken:'next'}}),
    messaging:()=>({sendEachForMulticast:async({tokens})=>{
      sizes.push(tokens.length);
      return {successCount:tokens.length,failureCount:0,responses:[]};
    }})
  };
  const res=response();
  const req={body:{target:'all',title:'A',message:'B'}};
  await send(req,res,fake,'owner');
  assert.equal(res.body.sent,1001);
  assert.deepEqual(sizes,[500,500,1]);
  await send(req,res,fake,'owner');
  assert.equal(res.code,429);
});

test('idempotency key replays finished result without resending', async () => {
  let sends = 0;
  let request;
  let throttle;
  const db = {
    runTransaction: fn => fn({
      get: async ref => ({data: () => ref.name === 'broadcast_requests' ? request : throttle}),
      set: (ref, value) => {
        if (ref.name === 'broadcast_requests') request = value;
        if (ref.name === 'broadcast_limits') throttle = value;
      },
    }),
    collection: name => ({
      doc: () => ({
        name,
        update: async value => { if (name === 'broadcast_requests') request = {...request, ...value}; },
      }),
      where: (_k, _op, ids) => ({get: async () => ids.map(uid => ({data: () => ({token: 'token-1234567890'})}))}),
    }),
  };
  const fake = {
    firestore: () => db,
    auth: () => ({listUsers: async () => ({users: [{uid: '1'}]})}),
    messaging: () => ({sendEachForMulticast: async ({tokens}) => {
      sends++;
      return {successCount: tokens.length, failureCount: 0, responses: []};
    }}),
  };
  const req = {body: {target: 'all', title: 'A', message: 'B', idempotencyKey: 'request_key_123456'}};
  const first = response();
  await send(req, first, fake, 'owner');
  assert.equal(first.body.sent, 1);
  const second = response();
  await send(req, second, fake, 'owner');
  assert.equal(second.body.replayed, true);
  assert.equal(sends, 1);
  const conflict = response();
  await send({body: {...req.body, message: 'C'}}, conflict, fake, 'owner');
  assert.equal(conflict.code, 409);
});

test('malformed tokens skipped, dead token deletes all duplicate docs', async () => {
  const deleted = [];
  const mkDoc = (token, id) => ({
    data: () => ({token}),
    updateTime: 't',
    ref: {delete: async () => { deleted.push(id); }},
  });
  const docs = [mkDoc('valid-token-123', 'd1'), mkDoc('valid-token-123', 'd2'),
    mkDoc(42, 'bad'), mkDoc(null, 'bad2')];
  let throttle;
  const db = {
    runTransaction: fn => fn({
      get: async () => ({data: () => throttle}),
      set: (ref, value) => { if (ref.name === 'broadcast_limits') throttle = value; },
    }),
    collection: name => ({
      doc: () => ({name, update: async () => {}}),
      where: () => ({get: async () => docs}),
    }),
  };
  const fake = {
    firestore: () => db,
    auth: () => ({listUsers: async () => ({users: [{uid: '1'}]})}),
    messaging: () => ({sendEachForMulticast: async ({tokens}) => ({
      successCount: 0, failureCount: tokens.length,
      responses: tokens.map(() => ({error: {code: 'messaging/registration-token-not-registered'}})),
    })}),
  };
  const res = response();
  await send({body: {target: 'all', title: 'A', message: 'B'}}, res, fake, 'owner');
  assert.equal(res.body.failed, 1);
  assert.deepEqual(deleted.sort(), ['d1', 'd2']);
});

test('multicast failure marks audit/request failed, returns 502', async () => {
  let throttle; let request; const updates = [];
  const db = {
    runTransaction: fn => fn({
      get: async ref => ({data: () => ref.name === 'broadcast_requests' ? request : throttle}),
      set: (ref, value) => {
        if (ref.name === 'broadcast_requests') request = value;
        if (ref.name === 'broadcast_limits') throttle = value;
      },
    }),
    collection: name => ({
      doc: () => ({name, update: async v => { updates.push([name, v.state]); if (name === 'broadcast_requests') request = {...request, ...v}; }}),
      where: () => ({get: async () => [{data: () => ({token: 'valid-token-123'})}]}),
    }),
  };
  const fake = {
    firestore: () => db,
    auth: () => ({listUsers: async () => ({users: [{uid: '1'}]})}),
    messaging: () => ({sendEachForMulticast: async () => { throw new Error('fcm down'); }}),
  };
  const res = response();
  await send({body: {target: 'all', title: 'A', message: 'B', idempotencyKey: 'request_key_123456'}}, res, fake, 'owner');
  assert.equal(res.code, 502);
  assert.equal(request.state, 'failed');
  assert.ok(updates.some(([n, s]) => n === 'broadcast_audit' && s === 'failed'));
});
