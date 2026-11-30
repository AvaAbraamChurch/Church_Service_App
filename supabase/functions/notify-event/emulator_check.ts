// End-to-end check of index.ts against the Firestore emulator (no Supabase,
// no real Firebase). Run:
//   firebase emulators:exec --only firestore --project demo-church \
//     "deno run -A supabase/functions/notify-event/emulator_check.ts"
// It starts the function itself on 127.0.0.1:8787. Auth emulator mode is
// simulated: with FIREBASE_AUTH_EMULATOR_HOST set, firebase_rest.ts accepts
// unsigned tokens whose `aud` is the project id.
import { decodeFields, encodeValue } from './firebase_rest.ts';

const PROJECT = 'demo-church';
const EMU = Deno.env.get('FIRESTORE_EMULATOR_HOST');
if (!EMU) throw new Error('Run inside `firebase emulators:exec --only firestore`.');
const DOCS = `http://${EMU}/v1/projects/${PROJECT}/databases/(default)/documents`;
const FN = 'http://127.0.0.1:8787';

// ── tiny helpers ───────────────────────────────────────────────────────────
let passed = 0;
const failures: string[] = [];
function check(name: string, ok: boolean, detail = '') {
  if (ok) passed++;
  else failures.push(`${name} ${detail}`);
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : ' ' + detail}`);
}

// deno-lint-ignore no-explicit-any
function enc(v: any): any {
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(enc) } };
  if (v && typeof v === 'object') {
    // deno-lint-ignore no-explicit-any
    const f: Record<string, any> = {};
    for (const [k, x] of Object.entries(v)) f[k] = enc(x);
    return { mapValue: { fields: f } };
  }
  return encodeValue(v);
}
// deno-lint-ignore no-explicit-any
async function seed(path: string, data: Record<string, any>) {
  // deno-lint-ignore no-explicit-any
  const fields: Record<string, any> = {};
  for (const [k, v] of Object.entries(data)) fields[k] = enc(v);
  const r = await fetch(`${DOCS}/${path}`, {
    method: 'PATCH',
    headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' },
    body: JSON.stringify({ fields }),
  });
  if (!r.ok) throw new Error(`seed ${path}: ${r.status} ${await r.text()}`);
}
async function read(path: string) {
  const r = await fetch(`${DOCS}/${path}`, { headers: { Authorization: 'Bearer owner' } });
  if (r.status === 404) return null;
  return decodeFields((await r.json()).fields ?? {});
}
const b64 = (o: unknown) => btoa(JSON.stringify(o)).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
const token = (uid: string) => `${b64({ alg: 'none' })}.${b64({ aud: PROJECT, sub: uid })}.x`;

async function call(uid: string | null, body: Record<string, unknown>) {
  const r = await fetch(FN, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(uid ? { Authorization: `Bearer ${token(uid)}` } : {}) },
    body: JSON.stringify(body),
  });
  // deno-lint-ignore no-explicit-any
  return { status: r.status, body: (await r.json()) as any };
}

// ── start the function ─────────────────────────────────────────────────────
const server = new Deno.Command(Deno.execPath(), {
  args: ['run', '-A', new URL('./index.ts', import.meta.url).pathname],
  env: {
    DENO_SERVE_ADDRESS: 'tcp:127.0.0.1:8787',
    FIRESTORE_EMULATOR_HOST: EMU,
    FIREBASE_AUTH_EMULATOR_HOST: '127.0.0.1:9099',
    FIREBASE_PROJECT_ID: PROJECT,
    FIREBASE_CLIENT_EMAIL: 'x@x',
    FIREBASE_PRIVATE_KEY: 'x',
  },
  stdout: 'inherit',
  stderr: 'inherit',
}).spawn();
for (let i = 0; i < 100; i++) {
  try {
    await fetch(FN, { method: 'OPTIONS' });
    break;
  } catch (_) {
    await new Promise((r) => setTimeout(r, 100));
  }
}

try {
  const u = (type: string, cls: string, gender: string, name: string, extra = {}) =>
    ({ userType: type, userClass: cls, gender, fullName: name, fcmToken: `tok-${name}`, ...extra });
  await seed('users/k1', u('CH', 'X', 'M', 'Mina'));
  await seed('users/k2', u('CH', 'X', 'M', 'Kero'));
  await seed('users/k3', u('CH', 'Y', 'F', 'Mariam'));
  await seed('users/s1', u('SV', 'X', 'M', 'Sami'));
  await seed('users/s2', u('SV', 'Z', 'M', 'Multi', { servedClasses: ['X'] }));
  await seed('users/s3', u('SV', 'X', 'F', 'Girls'));
  await seed('users/s4', u('SV', 'X', 'M', 'Quiet', { isActive: false }));
  await seed('users/k9', u('CH', 'X', 'M', 'NoCoupons', { notificationPrefs: { coupons: false } }));

  const inbox = async (key: string, uid: string) => await read(`notifications/${key}_${uid}`);

  // 1:1 chat
  await seed('messages/m1', { senderId: 'k1', receiverId: 's1', text: 'hi' });
  let r = await call('k1', { event: 'message.sent', path: 'messages/m1' });
  check('chat: sender notifies receiver', r.status === 200 && r.body.notified === 1, JSON.stringify(r));
  const n = await inbox('msg_m1', 's1');
  check('chat: inbox doc written', n?.userId === 's1' && n?.type === 'chat_message' && n?.isRead === false &&
    typeof n?.timestamp === 'string', JSON.stringify(n));
  r = await call('k1', { event: 'message.sent', path: 'messages/m1' });
  check('chat: retry does not notify twice', r.status === 200 && r.body.notified === 0, JSON.stringify(r));
  r = await call('k2', { event: 'message.sent', path: 'messages/m1' });
  check('chat: someone else cannot announce it', r.status === 403, JSON.stringify(r));
  r = await call(null, { event: 'message.sent', path: 'messages/m1' });
  check('no token → 401', r.status === 401);
  r = await call('k1', { event: 'message.sent', path: 'messages/nope' });
  check('missing doc → 404', r.status === 404);

  // recitation → family servants (home + extra class, same gender, active)
  await seed('hymnRecitations/h_k1', { childId: 'k1', childName: 'Mina', hymnTitle: 'Khen', userClass: 'X',
    userGender: 'M', status: 'pending', reviewedBy: '', createdAt: new Date('2026-11-24T10:00:00Z') });
  r = await call('k1', { event: 'recitation.submitted', path: 'hymnRecitations/h_k1' });
  const key = 'rec_h_k1_2026-11-24T10:00:00Z';
  const got = await Promise.all(['s1', 's2', 's3', 's4'].map(async (s) => (await read(
    `notifications/${key}_${s}`.replace(/[^\w\-\/:.@]/g, '_'))) != null));
  check('recitation: family servants only', r.body.notified === 2 && got.join() === 'true,true,false,false',
    JSON.stringify({ r, got }));

  // lesson → children of the class (servant via servedClasses may publish)
  await seed('weeklyLessons/l1', { className: 'X', title: 'Joseph', status: 'published' });
  r = await call('s2', { event: 'lesson.published', path: 'weeklyLessons/l1' });
  check('lesson: class children', r.status === 200 && r.body.notified === 3, JSON.stringify(r));

  // coupons respect the child's preference
  await seed('pointsTransactions/t1', { userId: 'k9', points: 5, reason: 'x', newBalance: 9, adjustedBy: 's1' });
  r = await call('s1', { event: 'coupon.adjusted', path: 'pointsTransactions/t1' });
  check('coupons: opted-out child not notified', r.status === 200 && r.body.notified === 0, JSON.stringify(r));

  // liturgy → all children
  await seed('liturgyNotes/n1', { title: 'Lamb', createdBy: 's1', tag: 'x' });
  r = await call('s1', { event: 'liturgy.created', path: 'liturgyNotes/n1' });
  check('liturgy: all active children', r.status === 200 && r.body.notified === 4, JSON.stringify(r));

  // store order with no store admin → falls back to family servants
  await seed('orders/o1', { userId: 'k1', userName: 'Mina', total: 30, status: 'PENDING',
    metadata: { userClass: 'X', userGender: 'M' } });
  r = await call('k1', { event: 'order.created', path: 'orders/o1' });
  check('order: falls back to family servants', r.status === 200 && r.body.notified === 2, JSON.stringify(r));
} finally {
  server.kill();
  await server.status;
}
console.log(`\n${passed} passed, ${failures.length} failed`);
if (failures.length) Deno.exit(1);
