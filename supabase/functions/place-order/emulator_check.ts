// End-to-end check of index.ts against the Firestore emulator (no Supabase,
// no real Firebase). Run:
//   firebase emulators:exec --only firestore --project demo-church \
//     "deno run -A supabase/functions/place-order/emulator_check.ts"
// It starts the function itself on 127.0.0.1:8788. Auth emulator mode is
// simulated: with FIREBASE_AUTH_EMULATOR_HOST set, firebase_rest.ts accepts
// unsigned tokens whose `aud` is the project id.
import { decodeFields, encodeValue } from './firebase_rest.ts';

const PROJECT = 'demo-church';
const EMU = Deno.env.get('FIRESTORE_EMULATOR_HOST');
if (!EMU) throw new Error('Run inside `firebase emulators:exec --only firestore`.');
const DOCS = `http://${EMU}/v1/projects/${PROJECT}/databases/(default)/documents`;
const FN = 'http://127.0.0.1:8788';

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
    DENO_SERVE_ADDRESS: 'tcp:127.0.0.1:8788',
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

// deno-lint-ignore no-explicit-any
async function list(collection: string): Promise<any[]> {
  const r = await fetch(`${DOCS}/${collection}?pageSize=200`, { headers: { Authorization: 'Bearer owner' } });
  const j = await r.json();
  // deno-lint-ignore no-explicit-any
  return (j.documents ?? []).map((d: any) => ({ id: d.name.split('/').pop(), ...decodeFields(d.fields ?? {}) }));
}

try {
  await seed('users/kid', { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'مينا', couponPoints: 200, phoneNumber: '0100' });
  await seed('users/poor', { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'فقير', couponPoints: 10 });
  await seed('users/sv', { userType: 'SV', userClass: 'X', gender: 'M', fullName: 'خادم', couponPoints: 0 });
  await seed('products/pen', { title: 'قلم', price: 50, stock: 5, isActive: true, discount: 10, classIds: [], imageUrls: [] });
  await seed('products/y', { title: 'لأسرة تانية', price: 10, stock: 5, isActive: true, classIds: ['Y'], imageUrls: [] });

  const noAuth = await call(null, { items: [{ productId: 'pen', quantity: 1 }] });
  check('no token → 401', noAuth.status === 401, JSON.stringify(noAuth.body));

  const ok = await call('kid', { items: [{ productId: 'pen', quantity: 2 }], notes: 'لو سمحت' });
  check('child order succeeds', ok.status === 200 && ok.body.success === true, JSON.stringify(ok.body));
  check('charged ceil(2 × 45) = 90', ok.body.pointsCost === 90 && ok.body.newBalance === 110, JSON.stringify(ok.body));
  const kid = await read('users/kid');
  check('coupons deducted on the user', kid?.couponPoints === 110, JSON.stringify(kid));
  const pen = await read('products/pen');
  check('stock lowered 5 → 3', pen?.stock === 3, JSON.stringify(pen));
  const order = await read(`orders/${ok.body.orderId}`);
  check('order written PENDING with server prices', order?.status === 'PENDING' && order?.total === 90 &&
    order?.subtotal === 100 && order?.items?.[0]?.discountedPrice === 45 && order?.notes === 'لو سمحت', JSON.stringify(order));
  check('order metadata stamped + paidWithPoints', order?.metadata?.userClass === 'X' && order?.metadata?.userGender === 'M' &&
    order?.metadata?.paidWithPoints === true && order?.metadata?.pointsDeducted === 90, JSON.stringify(order?.metadata));
  check('order has createdAt timestamp', typeof order?.createdAt === 'string', JSON.stringify(order?.createdAt));
  const tx = (await list('pointsTransactions')).filter((t) => t.orderId === ok.body.orderId);
  check('DEDUCTION transaction logged', tx.length === 1 && tx[0].points === -90 && tx[0].type === 'DEDUCTION' &&
    tx[0].previousBalance === 200 && tx[0].newBalance === 110, JSON.stringify(tx));

  const limit = await call('kid', { items: [{ productId: 'pen', quantity: 1 }] });
  check('3rd item this month → monthly_limit', limit.status === 409 && limit.body.error === 'monthly_limit' &&
    limit.body.remaining === 0, JSON.stringify(limit.body));

  const poor = await call('poor', { items: [{ productId: 'pen', quantity: 1 }] });
  check('not enough coupons → insufficient_points', poor.status === 409 && poor.body.error === 'insufficient_points' &&
    poor.body.needed === 45 && poor.body.available === 10, JSON.stringify(poor.body));
  check('…and nothing changed', (await read('products/pen'))?.stock === 3 && (await read('users/poor'))?.couponPoints === 10);

  const other = await call('poor', { items: [{ productId: 'y', quantity: 1 }] });
  check('other family product → product_unavailable', other.body.error === 'product_unavailable', JSON.stringify(other.body));

  const tooMany = await call('sv', { items: [{ productId: 'pen', quantity: 4 }] });
  check('more than stock → out_of_stock', tooMany.status === 409 && tooMany.body.error === 'out_of_stock' &&
    tooMany.body.available === 3, JSON.stringify(tooMany.body));

  const staff = await call('sv', { items: [{ productId: 'pen', quantity: 3 }] });
  check('servant order: no coupons, stock lowered', staff.status === 200 && staff.body.pointsCost === 0 &&
    (await read('users/sv'))?.couponPoints === 0 && (await read('products/pen'))?.stock === 0, JSON.stringify(staff.body));
  const sOrder = await read(`orders/${staff.body.orderId}`);
  check('servant order not marked paidWithPoints', sOrder?.metadata?.paidWithPoints === undefined, JSON.stringify(sOrder?.metadata));
} finally {
  server.kill();
  await server.status.catch(() => {});
}

console.log(`\n${passed} passed, ${failures.length} failed`);
if (failures.length) {
  console.log(failures.join('\n'));
  Deno.exit(1);
}
