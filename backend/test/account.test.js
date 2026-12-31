const test = require("node:test");
const assert = require("node:assert/strict");
const {authenticate} = require("../guard");
const {deleteAccount, handler} = require("../api/account");

function fakeAdmin({failFirestore = false} = {}) {
  const calls = [];
  const store = {
    fcm_devices: [{uid: "u1"}, {uid: "other"}],
    feedbacks: [{userId: "u1", imageUrl: "https://res.cloudinary.com/demo/image/upload/v1/a.jpg"}],
    schedule_requests: [{userId: "u1"}],
    broadcast_audit: [],
  };
  const db = {
    collection(name) {
      return {
        where(field, _op, value) {
          return {
            limit() {
              return {
                async get() {
                  if (failFirestore) throw new Error("firestore down");
                  const docs = (store[name] || [])
                    .filter((d) => d[field] === value)
                    .map((data) => ({data: () => data, ref: {name, data}}));
                  return {
                    empty: docs.length === 0,
                    size: docs.length,
                    forEach: (fn) => docs.forEach(fn),
                  };
                },
              };
            },
          };
        },
        doc(id) {
          return {
            id,
            async delete() {
              calls.push(`delete:${name}/${id}`);
            },
          };
        },
      };
    },
    batch() {
      const ops = [];
      return {
        delete(ref) {
          ops.push(ref);
        },
        async commit() {
          for (const ref of ops) {
            calls.push(`batch-delete:${ref.name}`);
            store[ref.name] = store[ref.name].filter((d) => d !== ref.data);
          }
        },
      };
    },
    async recursiveDelete(ref) {
      calls.push(`recursiveDelete:users/${ref.id}`);
    },
  };
  return {
    calls,
    store,
    firestore: () => db,
    auth: () => ({
      async deleteUser(uid) {
        calls.push(`deleteUser:${uid}`);
      },
    }),
  };
}

test("deleteAccount removes owned data and Auth user last", async () => {
  const admin = fakeAdmin();
  const result = await deleteAccount(admin, "u1");
  assert.equal(result.deleted, true);
  assert.equal(result.counts.fcmDevices, 1);
  assert.equal(result.counts.feedbacks, 1);
  assert.equal(result.counts.scheduleRequests, 1);
  assert.equal(result.retainedImages, 1);
  assert.equal(admin.store.fcm_devices.length, 1);
  assert.equal(admin.store.fcm_devices[0].uid, "other");
  assert.equal(admin.calls.at(-1), "deleteUser:u1");
  assert.ok(admin.calls.includes("recursiveDelete:users/u1"));
});

test("deleteAccount is idempotent on empty data", async () => {
  const admin = fakeAdmin();
  await deleteAccount(admin, "u1");
  const again = await deleteAccount(admin, "u1");
  assert.equal(again.deleted, true);
  assert.equal(again.counts.fcmDevices, 0);
});

test("firestore failure keeps Auth user for retry", async () => {
  const admin = fakeAdmin({failFirestore: true});
  await assert.rejects(() => deleteAccount(admin, "u1"));
  assert.ok(!admin.calls.some((c) => c.startsWith("deleteUser")));
});

test("handler blocks admin self-deletion", async () => {
  const admin = fakeAdmin();
  const res = {
    status(n) { this.code = n; return this; },
    json(body) { this.body = body; return this; },
  };
  await handler({}, res, admin, {uid: "boss", admin: true});
  assert.equal(res.code, 403);
  assert.equal(admin.calls.length, 0);
});

test("authenticate requires fresh auth_time", async () => {
  const now = Math.floor(Date.now() / 1000);
  for (const [claims, expected] of [
    [{uid: "u1", auth_time: now}, 200],
    [{uid: "u1", auth_time: now - 301}, 401],
    [{uid: "u1"}, 401],
    [null, 401],
  ]) {
    const sdk = {auth: () => ({verifyIdToken: async () => claims})};
    const route = authenticate(
      "DELETE",
      (_req, res) => res.status(200).end(),
      () => sdk,
    );
    const res = {
      setHeader() {},
      status(n) { this.code = n; return this; },
      json() { return this; },
      end() {},
    };
    await route(
      {method: "DELETE", headers: {authorization: "Bearer token"}},
      res,
    );
    assert.equal(res.code, expected);
  }
});

test("authenticate rejects wrong method", async () => {
  const route = authenticate("DELETE", (_req, res) => res.status(200).end(), () => ({}));
  const res = {
    setHeader() {},
    status(n) { this.code = n; return this; },
    end() {},
  };
  await route({method: "GET", headers: {}}, res);
  assert.equal(res.code, 405);
});

test("foreign-cloud images are retained, never sent signed destroy", async () => {
  const admin = fakeAdmin();
  const oldFetch = global.fetch;
  const oldKey = process.env.CLOUDINARY_API_KEY;
  const oldSecret = process.env.CLOUDINARY_API_SECRET;
  let fetchCalls = 0;
  global.fetch = async () => { fetchCalls++; throw new Error("must not be called"); };
  process.env.CLOUDINARY_API_KEY = "test-key";
  process.env.CLOUDINARY_API_SECRET = "test-secret";
  try {
    const result = await deleteAccount(admin, "u1");
    assert.equal(result.retainedImages, 1);
    assert.equal(fetchCalls, 0);
  } finally {
    global.fetch = oldFetch;
    if (oldKey === undefined) delete process.env.CLOUDINARY_API_KEY; else process.env.CLOUDINARY_API_KEY = oldKey;
    if (oldSecret === undefined) delete process.env.CLOUDINARY_API_SECRET; else process.env.CLOUDINARY_API_SECRET = oldSecret;
  }
});
