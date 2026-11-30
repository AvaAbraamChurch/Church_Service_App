// End-to-end check of index.ts against the Firestore emulator. Run:
//   firebase emulators:exec --only firestore --project demo-church \
//     "deno run -A supabase/functions/absence-alerts/emulator_check.ts"
// It starts the function itself on 127.0.0.1:8788.
import { cairoDate } from './absence.ts';
import { previousMonth } from './regulars.ts';
import { decodeFields, encodeValue } from './firebase_rest.ts';

const PROJECT = 'demo-church';
const EMU = Deno.env.get('FIRESTORE_EMULATOR_HOST');
if (!EMU) throw new Error('Run inside `firebase emulators:exec --only firestore`.');
const DOCS = `http://${EMU}/v1/projects/${PROJECT}/databases/(default)/documents`;
const FN = 'http://127.0.0.1:8788';
const SECRET = 'test-secret';

let passed = 0;
const failures: string[] = [];
function check(name: string, ok: boolean, detail = '') {
  if (ok) passed++;
  else failures.push(`${name} ${detail}`);
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : ' ' + detail}`);
}

// deno-lint-ignore no-explicit-any
function enc(v: any): any {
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
async function list(collection: string) {
  const r = await fetch(`${DOCS}/${collection}?pageSize=300`, { headers: { Authorization: 'Bearer owner' } });
  const j = await r.json();
  // deno-lint-ignore no-explicit-any
  return (j.documents ?? []).map((d: any) => ({
    id: d.name.slice(d.name.lastIndexOf('/') + 1),
    ...decodeFields(d.fields ?? {}),
  }));
}
async function call(secret: string | null, body = '{}') {
  const r = await fetch(FN, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(secret ? { 'x-cron-secret': secret } : {}) },
    body,
  });
  // deno-lint-ignore no-explicit-any
  return { status: r.status, body: (await r.json()) as any };
}

const server = new Deno.Command(Deno.execPath(), {
  args: ['run', '-A', new URL('./index.ts', import.meta.url).pathname],
  env: {
    DENO_SERVE_ADDRESS: 'tcp:127.0.0.1:8788',
    FIRESTORE_EMULATOR_HOST: EMU,
    FIREBASE_PROJECT_ID: PROJECT,
    FIREBASE_CLIENT_EMAIL: 'x@x',
    FIREBASE_PRIVATE_KEY: 'x',
    ABSENCE_CRON_SECRET: SECRET,
  },
  stdout: 'inherit',
  stderr: 'inherit',
}).spawn();

try {
  for (let i = 0; i < 50; i++) {
    try {
      await fetch(FN, { method: 'OPTIONS' }).then((r) => r.body?.cancel());
      break;
    } catch (_) {
      await new Promise((r) => setTimeout(r, 200));
    }
  }

  const day = (n: number) => `${cairoDate(new Date(Date.now() - n * 86_400_000))}T10:00:00.000`;
  const old = '2026-01-01T00:00:00.000';
  await seed('users/sv1', { userType: 'SV', userClass: 'X', servedClasses: ['أولى', 'ثانى'], gender: 'M', fullName: 'خادم', fcmTokens: ['t1'] });
  // Two Arabic class names of the same length: their alerts must not share an id.
  await seed('users/q1', { userType: 'CH', userClass: 'أولى', gender: 'M', fullName: 'يوسف', createdAt: old });
  await seed('users/q2', { userType: 'CH', userClass: 'أولى', gender: 'M', fullName: 'حاضر١', createdAt: old });
  await seed('users/r1', { userType: 'CH', userClass: 'ثانى', gender: 'M', fullName: 'بولا', createdAt: old });
  await seed('users/r2', { userType: 'CH', userClass: 'ثانى', gender: 'M', fullName: 'حاضر٢', createdAt: old });
  await seed('attendance/q2', { userId: 'q2', date: day(2), status: 'P', attendanceType: 'hymns', userType: 'CH' });
  await seed('attendance/r2', { userId: 'r2', date: day(2), status: 'P', attendanceType: 'hymns', userType: 'CH' });
  await seed('users/sv2', { userType: 'SV', userClass: 'X', gender: 'M', fullName: 'مقفول', notificationPrefs: { absence: false } });
  await seed('users/svF', { userType: 'SV', userClass: 'X', gender: 'F', fullName: 'خادمة' });
  await seed('users/k1', { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'مينا', createdAt: old });
  await seed('users/k2', { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'مارك', createdAt: old });
  await seed('users/k3', { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'بيشوي', createdAt: old });
  await seed('attendance/a1', { userId: 'k1', date: day(15), status: 'P', attendanceType: 'sunday_school', userType: 'CH' });
  await seed('attendance/a2', { userId: 'k2', date: day(22), status: 'P', attendanceType: 'holy_mass', userType: 'CH' });
  await seed('attendance/a3', { userId: 'k3', date: day(1), status: 'P', attendanceType: 'hymns', userType: 'CH' });
  await seed('attendance/old', { userId: 'k3', date: day(60), status: 'P', attendanceType: 'hymns', userType: 'CH' });

  const bad = await call(null);
  check('no secret → 401', bad.status === 401, JSON.stringify(bad));
  const wrong = await call('nope');
  check('wrong secret → 401', wrong.status === 401, JSON.stringify(wrong));

  const first = await call(SECRET);
  check('first run ok', first.status === 200 && first.body.success === true, JSON.stringify(first));
  check('first run notifies sv1 once per family (3)', first.body.notified === 3, JSON.stringify(first.body));
  check('first run pushed to sv1 token', first.body.pushed === 3, JSON.stringify(first.body));

  const notes = (await list('notifications')).filter((n: { id: string }) => n.id.startsWith('absence_'));
  check('three inbox docs, all for sv1', notes.length === 3 && notes.every((x: { userId: string }) => x.userId === 'sv1'),
    JSON.stringify(notes));
  check('same-length Arabic classes get separate alerts',
    notes.some((x: { title: string }) => x.title.endsWith('أولى')) && notes.some((x: { title: string }) => x.title.endsWith('ثانى')),
    JSON.stringify(notes.map((x: { title: string }) => x.title)));
  const n = notes.find((x: { title: string }) => x.title.endsWith(' X')) ?? {};
  check('recipient is sv1', n.userId === 'sv1', JSON.stringify(n));
  check('title', n.title === 'متابعة الغياب – أسرة X', n.title);
  check('body', n.body === 'من ٣ أسابيع+: مارك • من أسبوعين: مينا', n.body);
  check('type', n.type === 'absence_alert', n.type);
  check('data', n.data?.userClass === 'X' && n.data?.userGender === 'M' && typeof n.data?.week === 'string',
    JSON.stringify(n.data));

  const second = await call(SECRET);
  check('second run is idempotent', second.status === 200 && second.body.notified === 0, JSON.stringify(second.body));

  // ---- monthly «المواظبين» report (previous calendar month) ----
  const pm = previousMonth(cairoDate(new Date()));
  const inMonth = (d: number) => `${pm.key}-${String(d).padStart(2, '0')}T10:00:00.000`;
  for (const d of [3, 10, 17, 24]) {
    await seed(`attendance/mm${d}`, { userId: 'k1', date: inMonth(d), status: 'P', attendanceType: 'القداس', userType: 'CH' });
    await seed(`attendance/mh${d}`, { userId: 'k2', date: inMonth(d), status: 'L', attendanceType: 'الحان', userType: 'CH' });
  }
  for (const d of [3, 10, 17]) {
    await seed(`attendance/mb${d}`, { userId: 'k3', date: inMonth(d), status: 'P', attendanceType: 'درس الكتاب', userType: 'CH' });
  }
  const monthly = await call(SECRET, '{"report":"monthly"}');
  check('monthly run ok', monthly.status === 200 && monthly.body.report === 'monthly' && monthly.body.month === pm.key,
    JSON.stringify(monthly));
  const reports = (await list('notifications')).filter((x: { id: string }) => x.id.startsWith('regulars_'));
  const rep = reports.find((x: { title: string }) => x.title.endsWith(' X')) ?? {};
  check('monthly report reaches the family servants (absence switch does not affect it)',
    reports.filter((x: { title: string }) => x.title.endsWith(' X')).map((x: { userId: string }) => x.userId).sort().join() === 'sv1,sv2',
    JSON.stringify(reports.map((x: { userId: string; title: string }) => [x.userId, x.title])));
  check('monthly title', rep.title === `⭐ مواظبين شهر ${pm.name} – أسرة X`, rep.title);
  check('monthly body', rep.body === 'القداس: مينا\nمدارس الأحد: —\nالألحان: مارك\nدرس الكتاب: —', JSON.stringify(rep.body));
  check('monthly type/data', rep.type === 'regulars_report' && rep.data?.month === pm.key, JSON.stringify(rep));
  const again = await call(SECRET, '{"report":"monthly"}');
  check('monthly is idempotent', again.body.notified === 0, JSON.stringify(again.body));
} finally {
  server.kill();
  await server.status;
}

console.log(`\n${passed} passed, ${failures.length} failed`);
if (failures.length) Deno.exit(1);
