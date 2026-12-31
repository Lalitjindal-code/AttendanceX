const test = require("node:test");
const assert = require("node:assert/strict");
const {registerDevice, MAX_DEVICES_PER_USER} = require("../api/devices");

const id = (n) => n.toString(16).padStart(48, "0");

function fakeAdmin(seed = {}) {
  const store = new Map(Object.entries(seed));
  const collection = {
    doc(deviceId) {
      return {
        id: deviceId,
        async get() {
          return {
            exists: store.has(deviceId),
            data: () => store.get(deviceId),
          };
        },
        async set(data) {
          store.set(deviceId, data);
        },
        async delete() {
          store.delete(deviceId);
        },
      };
    },
    where(field, _op, value) {
      return {
        async get() {
          const docs = [...store.entries()]
            .filter(([, data]) => data[field] === value)
            .map(([docId, data]) => ({
              id: docId,
              data: () => data,
              ref: {delete: async () => store.delete(docId)},
            }));
          return {forEach: (fn) => docs.forEach(fn), size: docs.length};
        },
      };
    },
  };
  const firestore = () => ({collection: () => collection});
  firestore.FieldValue = {serverTimestamp: () => ({toMillis: () => Date.now()})};
  return {store, firestore};
}

test("registerDevice stores a new device for the caller", async () => {
  const admin = fakeAdmin();
  const result = await registerDevice(admin, "u1", id(1), "token-1234567890");
  assert.equal(result.registered, true);
  assert.equal(admin.store.get(id(1)).uid, "u1");
});

test("registerDevice rejects invalid device id and token", async () => {
  const admin = fakeAdmin();
  assert.equal((await registerDevice(admin, "u1", "nope", "token-1234567890")).status, 400);
  assert.equal((await registerDevice(admin, "u1", id(1), "short")).status, 400);
  assert.equal(admin.store.size, 0);
});

test("registerDevice refuses to take over another user's device", async () => {
  const admin = fakeAdmin({[id(1)]: {uid: "other", token: "token-1234567890"}});
  const result = await registerDevice(admin, "u1", id(1), "token-abcdefghij");
  assert.equal(result.status, 409);
  assert.equal(admin.store.get(id(1)).uid, "other");
});

test("registerDevice prunes oldest devices beyond the per-UID cap", async () => {
  const seed = {};
  for (let i = 1; i <= MAX_DEVICES_PER_USER; i++) {
    seed[id(i)] = {
      uid: "u1",
      token: "token-1234567890",
      updatedAt: {toMillis: () => i * 1000},
    };
  }
  seed[id(99)] = {uid: "other", token: "token-1234567890"};
  const admin = fakeAdmin(seed);
  const result = await registerDevice(admin, "u1", id(50), "token-abcdefghij");
  assert.equal(result.registered, true);
  assert.equal(result.pruned, 1);
  assert.equal(admin.store.has(id(1)), false); // oldest pruned
  assert.equal(admin.store.has(id(50)), true);
  assert.equal(admin.store.has(id(99)), true); // other user untouched
  const mine = [...admin.store.values()].filter((d) => d.uid === "u1");
  assert.equal(mine.length, MAX_DEVICES_PER_USER);
});

test("registerDevice token rotation does not prune", async () => {
  const seed = {};
  for (let i = 1; i <= MAX_DEVICES_PER_USER; i++) {
    seed[id(i)] = {uid: "u1", token: "old-token-123456", updatedAt: {toMillis: () => i}};
  }
  const admin = fakeAdmin(seed);
  const result = await registerDevice(admin, "u1", id(3), "new-token-123456");
  assert.equal(result.pruned, 0);
  assert.equal(admin.store.get(id(3)).token, "new-token-123456");
  assert.equal(admin.store.size, MAX_DEVICES_PER_USER);
});
