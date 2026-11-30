// End-to-end check of index.ts against the Firestore emulator (no Supabase,
// no real Firebase). Run:
//   firebase emulators:exec --only firestore --project demo-church \
//     "deno run -A supabase/functions/nogm-quiz/emulator_check.ts"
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
  // ── seed ────────────────────────────────────────────────────────────────
  const hour = 3600_000;
  const open = new Date(Date.now() - hour);
  const closes = new Date(Date.now() + hour);
  const user = (type: string, cls: string, gender: string, name: string) =>
    ({ userType: type, userClass: cls, gender, fullName: name });
  await seed('users/c1', user('CH', 'X', 'M', 'Child One'));
  await seed('users/c2', user('CH', 'X', 'M', 'Child Two'));
  await seed('users/c3', user('CH', 'Y', 'M', 'Other Class'));
  await seed('users/c4', user('CH', '', 'M', 'No Family'));
  await seed('users/sv1', user('SV', 'X', 'M', 'Servant'));
  await seed('nogmSeasons/2026', { isActive: true, starTarget: 30, eidAttendanceEnabled: false });
  const quiz = (extra: Record<string, unknown> = {}) => ({
    seasonId: '2026',
    title: 'Q',
    targetClasses: ['X'],
    questions: [{ type: 'single' }, { type: 'single' }],
    opensAt: open,
    closesAt: closes,
    durationSec: 60,
    baseStars: 20,
    baseCoupons: 10,
    firstBonusPercent: 20,
    ...extra,
  });
  for (const id of ['q1', 'q2', 'qshort', 'qclosed', 'qall']) {
    await seed(`nogmQuizzes/${id}`, quiz(
      id === 'qshort' ? { durationSec: 1 }
        : id === 'qclosed' ? { closesAt: new Date(Date.now() - 60_000) }
        : id === 'qall' ? { targetClasses: [] }
        : {},
    ));
    await seed(`nogmQuizzes/${id}/private/key`, { answers: ['0', '1'] });
  }
  const perfect = ['0', '1'];

  // ── auth / validation ───────────────────────────────────────────────────
  check('no token → 401', (await call(null, { action: 'start', quizId: 'q1' })).status === 401);
  check('unknown quiz → 404 quiz_not_found', (await call('c1', { action: 'start', quizId: 'nope' })).body.error === 'quiz_not_found');
  check('other class → 403 class_not_allowed', (await call('c3', { action: 'start', quizId: 'q1' })).body.error === 'class_not_allowed');
  check('incomplete family → 403 family_incomplete', (await call('c4', { action: 'start', quizId: 'qall' })).body.error === 'family_incomplete');
  check('closed quiz → 403 quiz_closed', (await call('c1', { action: 'start', quizId: 'qclosed' })).body.error === 'quiz_closed');

  // ── timer ──────────────────────────────────────────────────────────────
  const early = await call('c1', { action: 'submit', quizId: 'q1', answers: perfect });
  check('submit before start → 409 not_started', early.status === 409 && early.body.error === 'not_started');

  const s1 = await call('c1', { action: 'start', quizId: 'q1' });
  const s2 = await call('c1', { action: 'start', quizId: 'q1' });
  check('start twice → same startedAt', s1.body.success && s1.body.startedAt === s2.body.startedAt);
  check('deadline = startedAt + duration', s1.body.deadlineMs - s1.body.startedAt === 60_000);
  check('start returns serverNowMs', typeof s1.body.serverNowMs === 'number');

  const bad = await call('c1', { action: 'submit', quizId: 'q1', answers: ['0'] });
  check('wrong answer count → 400', bad.status === 400 && bad.body.error === 'wrong_answer_count');

  // ── concurrent first solver (Review Focus 4) ───────────────────────────
  await call('c2', { action: 'start', quizId: 'q1' });
  const [r1, r2] = await Promise.all([
    call('c1', { action: 'submit', quizId: 'q1', answers: perfect }),
    call('c2', { action: 'submit', quizId: 'q1', answers: perfect }),
  ]);
  check('both submissions succeed', r1.body.success === true && r2.body.success === true, JSON.stringify([r1.body, r2.body]));
  const firsts = [r1, r2].filter((r) => r.body.firstSolver === true);
  check('exactly one first solver', firsts.length === 1, JSON.stringify([r1.body.firstSolver, r2.body.firstSolver]));
  const q1 = await read('nogmQuizzes/q1');
  const winner = r1.body.firstSolver ? 'c1' : 'c2';
  check('quiz has one firstSolverUid = winner', q1?.firstSolverUid === winner, String(q1?.firstSolverUid));
  const win = r1.body.firstSolver ? r1 : r2;
  const lose = r1.body.firstSolver ? r2 : r1;
  check('winner gets base + 20% bonus (24 stars, 12 coupons)', win.body.starsAwarded === 24 && win.body.couponsAwarded === 12, JSON.stringify(win.body));
  check('other gets base only (20 / 10)', lose.body.starsAwarded === 20 && lose.body.couponsAwarded === 10, JSON.stringify(lose.body));
  const pw = await read(`nogmProgress/2026_${winner}`);
  check('winner progress stamped and totalled', pw?.starPoints === 24 && pw?.pendingCoupons === 12 && pw?.userClass === 'X' && pw?.userGender === 'M' && pw?.starReached === false, JSON.stringify(pw));
  check('event doc created', (await read(`nogmEvents/2026_quiz_q1_${winner}`)) !== null);
  check('correctAnswers returned', JSON.stringify(win.body.correctAnswers) === JSON.stringify(perfect));

  // ── single attempt ─────────────────────────────────────────────────────
  const again = await call('c1', { action: 'submit', quizId: 'q1', answers: perfect });
  check('submit twice → 409 already_submitted', again.status === 409 && again.body.error === 'already_submitted');
  const pAfter = await read(`nogmProgress/2026_c1`);
  check('second submit changed nothing', pAfter?.starPoints === (winner === 'c1' ? 24 : 20));
  const restart = await call('c1', { action: 'start', quizId: 'q1' });
  check('start after submit → 409', restart.status === 409);

  // ── star reached → badge once ──────────────────────────────────────────
  await call('c1', { action: 'start', quizId: 'q2' });
  const q2 = await call('c1', { action: 'submit', quizId: 'q2', answers: perfect });
  check('crossing the target flags starReached', q2.body.starReached === true, JSON.stringify(q2.body));
  const badge = await read('users/c1/badges/nogm_2026');
  check('badge exists with stamps', badge?.title === 'نجم الميلاد' && badge?.userClass === 'X' && badge?.seasonId === '2026', JSON.stringify(badge));
  const p1 = await read('nogmProgress/2026_c1');
  check('counters.quiz = 2', (p1?.counters as Record<string, number>)?.quiz === 2, JSON.stringify(p1));

  // ── time up ────────────────────────────────────────────────────────────
  await call('c2', { action: 'start', quizId: 'qshort' });
  await new Promise((r) => setTimeout(r, 6500));
  const late = await call('c2', { action: 'submit', quizId: 'qshort', answers: perfect });
  check('submit after deadline+grace → 403 time_up', late.status === 403 && late.body.error === 'time_up', JSON.stringify(late.body));
  check('time_up wrote no event', (await read('nogmEvents/2026_quiz_qshort_c2')) === null);

  // ── staff ──────────────────────────────────────────────────────────────
  await call('sv1', { action: 'start', quizId: 'q1' });
  const sv = await call('sv1', { action: 'submit', quizId: 'q1', answers: perfect });
  check('staff attempt gives 0 stars, not first solver', sv.body.success && sv.body.starsAwarded === 0 && sv.body.firstSolver === false, JSON.stringify(sv.body));
  check('staff has no progress doc', (await read('nogmProgress/2026_sv1')) === null);
  const q1b = await read('nogmQuizzes/q1');
  check('first solver unchanged by staff', q1b?.firstSolverUid === winner);

  // ── inactive season ────────────────────────────────────────────────────
  await seed('nogmSeasons/2026', { isActive: false, starTarget: 30 });
  const off = await call('c2', { action: 'start', quizId: 'q2' });
  check('inactive season → 403 season_inactive', off.status === 403 && off.body.error === 'season_inactive', JSON.stringify(off.body));
} finally {
  server.kill();
  await server.status.catch(() => {});
}

console.log(`\n${passed} passed, ${failures.length} failed`);
if (failures.length) {
  console.log(failures.join('\n'));
  Deno.exit(1);
}
