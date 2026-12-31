const assert = require('node:assert/strict');
const host = process.env.FIRESTORE_EMULATOR_HOST;
if (!/^127\.0\.0\.1:\d+$/.test(host || '')) {
  throw Error('Local emulator only: set FIRESTORE_EMULATOR_HOST=127.0.0.1:<port>');
}
const base = `http://${host}/v1/projects/demo-attendify/databases/(default)/documents`;
const encode = (x) => Buffer.from(JSON.stringify(x)).toString('base64url');

function authHeader(uid, { admin = false, email = '', emailVerified = false } = {}) {
  const headers = { 'Content-Type': 'application/json' };
  if (uid) {
    const header = encode({ alg: 'none', typ: 'JWT' });
    const payload = encode({
      sub: uid,
      user_id: uid,
      aud: 'demo-attendify',
      iss: 'https://securetoken.google.com/demo-attendify',
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + 600,
      admin,
      ...(email ? { email, email_verified: emailVerified } : {}),
    });
    headers.Authorization = `Bearer ${header}.${payload}.`;
  }
  return headers;
}

async function check(uid, path, expected, fields, opts = {}) {
  const result = await fetch(`${base}/${path}`, {
    headers: authHeader(uid, opts),
    method: fields ? 'PATCH' : 'GET',
    body: fields ? JSON.stringify({ fields }) : undefined,
  });
  console.log(`${uid ?? 'anon'} ${path} -> ${result.status}`);
  assert.equal(result.status, expected, await result.text());
}


async function checkDelete(uid, path, expected, opts = {}) {
  const result = await fetch(`${base}/${path}`, {
    headers: authHeader(uid, opts),
    method: 'DELETE',
  });
  console.log(`${uid ?? 'anon'} DELETE ${path} -> ${result.status}`);
  assert.equal(result.status, expected, await result.text());
}

async function commit(uid, writes, opts = {}) {
  const result = await fetch(`${base}:commit`, {
    headers: authHeader(uid, opts),
    method: 'POST',
    body: JSON.stringify({ writes }),
  });
  console.log(`${uid ?? 'anon'} :commit (${writes.length} writes) -> ${result.status}`);
  return result;
}

(async () => {
  const rev = 'a'.repeat(64);
  const dev = 'b'.repeat(48);

  // ── Users ──
  await check('a', 'users/a', 200, {
    name: { stringValue: 'Student' },
    email: { stringValue: 'a@example.com' },
    complete: { booleanValue: false },
  }, { email: 'a@example.com', emailVerified: true });
  await check('b', 'users/a', 403);
  await check(null, 'users/a', 403);
  await check('b', 'users/a', 200, null, { admin: true });
  await check('a', 'users/a', 403, { admin: { booleanValue: true } });
  await check('a', 'users/a', 403, { name: { integerValue: '42' } }); // wrong type
  await check('a', 'users/a', 403, { name: { stringValue: 'x'.repeat(121) } }); // oversized
  await check('a', 'users/a', 403, { email: { stringValue: 'spoof@example.com' } }, {
    email: 'a@example.com',
    emailVerified: true,
  }); // email mismatch

  // ── Backup Manifest & Atomic Chunk Quota ──
  const docBase = `projects/demo-attendify/databases/(default)/documents/users/a/backups/latest`;
  const okCommit = await commit('a', [
    {
      update: {
        name: docBase,
        fields: {
          schema: { integerValue: '2' },
          uid: { stringValue: 'a' },
          revision: { stringValue: rev },
          count: { integerValue: '1' },
        },
      },
    },
    {
      update: {
        name: `${docBase}/chunks/${rev}-0`,
        fields: { data: { bytesValue: 'AQID' } },
      },
    },
  ]);
  assert.equal(okCommit.status, 200, await okCommit.text());

  // Cross-user read denied
  await check('b', 'users/a/backups/latest', 403);
  // Chunk index out of quota (>= 64) denied
  await check('a', `users/a/backups/latest/chunks/${rev}-64`, 403, {
    data: { bytesValue: 'AQID' },
  });
  // Chunk index >= count (1) denied
  await check('a', `users/a/backups/latest/chunks/${rev}-1`, 403, {
    data: { bytesValue: 'AQID' },
  });
  // Unexpected field in chunk denied
  await check('a', `users/a/backups/latest/chunks/${rev}-0`, 403, {
    data: { bytesValue: 'AQID' },
    extra: { stringValue: 'nope' },
  });

  // ── FCM Devices (SEC2-02: backend-only registration) ──
  // Direct client create/update is denied; POST /api/devices (Admin SDK)
  // enforces the per-UID cap. Seed a device doc via the emulator's
  // owner bypass to test the client delete path.
  await check('a', `fcm_devices/${dev}`, 403, {
    uid: { stringValue: 'a' },
    token: { stringValue: 'valid-dummy-fcm-token' },
  }); // direct create denied even for owner
  await check('b', `fcm_devices/${dev}`, 403, {
    uid: { stringValue: 'b' },
    token: { stringValue: 'valid-dummy-fcm-token' },
  });
  const seed = await fetch(`${base}/fcm_devices/${dev}`, {
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer owner' },
    method: 'PATCH',
    body: JSON.stringify({ fields: {
      uid: { stringValue: 'a' },
      token: { stringValue: 'valid-dummy-fcm-token' },
    } }),
  });
  assert.equal(seed.status, 200, await seed.text());

  // ── Feedbacks ──
  await check('a', 'feedbacks/one', 200, {
    userId: { stringValue: 'a' },
    name: { stringValue: 'Alice' },
    email: { stringValue: 'No Email Provided' },
    message: { stringValue: 'Great app!' },
    status: { stringValue: 'new' },
  });
  await check('a', 'feedbacks/bad_url', 403, {
    userId: { stringValue: 'a' },
    name: { stringValue: 'Alice' },
    email: { stringValue: 'No Email Provided' },
    message: { stringValue: 'Bad image' },
    imageUrl: { stringValue: 'http://evil.example/x.png' },
    status: { stringValue: 'new' },
  });
  await check('b', 'feedbacks/one', 403);
  // Cloudinary URLs are pinned to Attendify's own cloud (ygcexv3a):
  // another cloud name on the same host is rejected, ours is accepted.
  await check('a', 'feedbacks/foreign_cloud', 403, {
    userId: { stringValue: 'a' },
    name: { stringValue: 'Alice' },
    email: { stringValue: 'No Email Provided' },
    message: { stringValue: 'Foreign cloud image' },
    imageUrl: { stringValue: 'https://res.cloudinary.com/othercloud/image/upload/v1/x.png' },
    status: { stringValue: 'new' },
  });
  await check('a', 'feedbacks/own_cloud', 200, {
    userId: { stringValue: 'a' },
    name: { stringValue: 'Alice' },
    email: { stringValue: 'No Email Provided' },
    message: { stringValue: 'Own cloud image' },
    imageUrl: { stringValue: 'https://res.cloudinary.com/ygcexv3a/image/upload/v1/x.png' },
    status: { stringValue: 'new' },
  });

  // ── Schedule requests ──
  await check('a', 'schedule_requests/one', 200, {
    userId: { stringValue: 'a' },
    userEmail: { stringValue: 'a@example.com' },
    branch: { stringValue: 'CSE' },
    semester: { stringValue: '3' },
    imageUrl: { nullValue: null },
    status: { stringValue: 'pending' },
    adminMessage: { stringValue: '' },
  }, { email: 'a@example.com', emailVerified: true });
  await check('b', 'schedule_requests/one', 403);
  await check('a', 'schedule_requests/spoof', 403, {
    userId: { stringValue: 'a' },
    userEmail: { stringValue: 'victim@example.com' },
    branch: { stringValue: 'CSE' },
    semester: { stringValue: '3' },
    imageUrl: { nullValue: null },
    status: { stringValue: 'pending' },
    adminMessage: { stringValue: '' },
  }, { email: 'a@example.com', emailVerified: true });

  // ── Server timestamps + complete profile (SEC2-03) ──
  await check('a', 'users/a', 403, {
    updatedAt: { timestampValue: '2020-01-01T00:00:00Z' },
  }, { email: 'a@example.com', emailVerified: true }); // backdated
  await check('c', 'users/c', 403, {
    complete: { booleanValue: true },
  }, { email: 'c@example.com', emailVerified: true }); // complete w/o fields

  // ── Backup delete/list + chunk 63 boundary (SEC2-06) ──
  const rev2 = 'c'.repeat(64);
  const commit64 = await commit('a', [
    {
      update: {
        name: docBase,
        fields: {
          schema: { integerValue: '2' },
          uid: { stringValue: 'a' },
          revision: { stringValue: rev2 },
          count: { integerValue: '64' },
        },
      },
    },
    {
      update: {
        name: `${docBase}/chunks/${rev2}-63`,
        fields: { data: { bytesValue: 'AQID' } },
      },
    },
  ]);
  assert.equal(commit64.status, 200, await commit64.text());
  await check('b', 'users/a/backups/latest', 403);

  // ── Global schedules / sent reminders schema (SEC2-05) ──
  await check('a', 'global_schedules/CSE_3', 403, {
    branch: { stringValue: 'CSE' },
  }); // non-admin write
  await check('admin1', 'global_schedules/CSE_3', 200, {
    branch: { stringValue: 'CSE' },
    semester: { stringValue: '3' },
  }, { admin: true });
  await check('admin1', 'sent_reminders/one', 403, {
    title: { stringValue: 'Hi' },
    message: { stringValue: 'Body' },
    target: { stringValue: 'everyone' },
    success: { booleanValue: true },
  }, { admin: true }); // invalid target

  // ── Admin ticket schema: identity/content immutable ──
  const feedbackDoc = {
    userId: { stringValue: 'a' },
    name: { stringValue: 'Alice' },
    email: { stringValue: 'No Email Provided' },
    message: { stringValue: 'Great app!' },
    status: { stringValue: 'resolved' },
    isChatClosed: { booleanValue: true },
  };
  await check('admin1', 'feedbacks/one', 200, feedbackDoc, { admin: true });
  await check('admin1', 'feedbacks/one', 403, {
    ...feedbackDoc,
    userId: { stringValue: 'victim' },
  }, { admin: true }); // admin cannot reassign ticket owner
  await check('admin1', 'feedbacks/one', 403, {
    ...feedbackDoc,
    message: { stringValue: 'rewritten' },
  }, { admin: true }); // admin cannot rewrite user content
  await check('admin1', 'feedbacks/one', 403, {
    ...feedbackDoc,
    status: { stringValue: 'bogus' },
  }, { admin: true }); // status enum
  const requestDoc = {
    userId: { stringValue: 'a' },
    userEmail: { stringValue: 'a@example.com' },
    branch: { stringValue: 'CSE' },
    semester: { stringValue: '3' },
    imageUrl: { nullValue: null },
    status: { stringValue: 'approved' },
    adminMessage: { stringValue: 'Done' },
  };
  await check('admin1', 'schedule_requests/one', 200, requestDoc, { admin: true });
  await check('admin1', 'schedule_requests/one', 403, {
    ...requestDoc,
    adminMessage: { stringValue: 'x'.repeat(2001) },
  }, { admin: true }); // adminMessage bounded
  await check('admin1', 'global_schedules/CSE_3', 403, {
    branch: { stringValue: 'CSE' },
    semester: { stringValue: '3' },
    injected: { stringValue: 'nope' },
  }, { admin: true }); // global schedule schema pinned
  await check('admin1', 'sent_reminders/two', 403, {
    title: { stringValue: 'Hi' },
    message: { stringValue: 'Body' },
    target: { stringValue: 'all' },
    apiUrl: { stringValue: 'https://evil.example/api/remind' },
    success: { booleanValue: true },
  }, { admin: true }); // apiUrl pinned to backend host
  await check('admin1', 'sent_reminders/two', 200, {
    title: { stringValue: 'Hi' },
    message: { stringValue: 'Body' },
    target: { stringValue: 'all' },
    apiUrl: { stringValue: 'https://attendify-backend-one.vercel.app/api/remind' },
    success: { booleanValue: true },
  }, { admin: true });

  // ── Update/delete distinctions (TEST2-11) ──
  await check('a', `fcm_devices/${dev}`, 403, {
    uid: { stringValue: 'a' },
    token: { stringValue: 'rotated-token-1234567890' },
  }); // direct rotation denied; backend endpoint handles it
  await checkDelete('b', `fcm_devices/${dev}`, 403); // cross-user delete
  await checkDelete('a', `fcm_devices/${dev}`, 200); // owner delete
  await checkDelete('a', 'feedbacks/one', 403); // owner cannot delete ticket
  await checkDelete('admin1', 'feedbacks/one', 200, { admin: true });

  console.log('All Firestore emulator security & quota checks passed');
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
