const test = require('node:test');
const assert = require('node:assert/strict');
const {listUsers} = require('../api/users');

const response = () => ({
  status(n) { this.code = n; return this; },
  json(body) { this.body = body; return this; },
  end() { return this; },
});

function fakeAdmin(count) {
  const docs = Array.from({length: count}, (_, i) => ({
    id: `u${String(i).padStart(3, '0')}`,
    data: () => ({name: `User ${i}`, email: `u${i}@example.com`, branch: 'CSE', semester: 3}),
  }));
  const audit = [];
  const firestore = () => ({
    collection: name => name === 'admin_access_log'
      ? ({add: async entry => { audit.push(entry); }})
      : ({
      orderBy: () => ({
        startAfter: cursor => ({
          limit: n => ({get: async () => ({docs: docs.filter(d => d.id > cursor).slice(0, n)})}),
        }),
        limit: n => ({get: async () => ({docs: docs.slice(0, n)})}),
      }),
    }),
  });
  firestore.audit = audit;
  firestore.FieldPath = {documentId: () => '__name__'};
  return {firestore};
}

test('rejects unsafe cursors without querying', async () => {
  for (const after of ['', 'a/b', 'x'.repeat(129), 42]) {
    const res = response();
    await listUsers({query: {after}}, res, {});
    assert.equal(res.code, 400);
  }
});

test('paginates at 100 and returns next cursor', async () => {
  const admin = fakeAdmin(205);
  const first = response();
  await listUsers({query: {}}, first, admin);
  assert.equal(first.body.users.length, 100);
  assert.equal(first.body.next, 'u099');
  const second = response();
  await listUsers({query: {after: first.body.next}}, second, admin);
  assert.equal(second.body.users[0].id, 'u100');
  assert.equal(second.body.next, 'u199');
  const third = response();
  await listUsers({query: {after: second.body.next}}, third, admin);
  assert.equal(third.body.users.length, 5);
  assert.equal(third.body.next, null);
});

test('only exposes directory fields', async () => {
  const res = response();
  await listUsers({query: {}}, res, fakeAdmin(1));
  assert.deepEqual(Object.keys(res.body.users[0]).sort(),
    ['branch', 'email', 'id', 'name', 'semester', 'updatedAt']);
});

test('writes audit log entry for directory export', async () => {
  const admin = fakeAdmin(3);
  const res = response();
  await listUsers({query: {}}, res, admin, 'admin-uid');
  assert.equal(res.code, 200);
  assert.equal(admin.firestore.audit.length, 1);
  assert.equal(admin.firestore.audit[0].uid, 'admin-uid');
  assert.equal(admin.firestore.audit[0].count, 3);
});
