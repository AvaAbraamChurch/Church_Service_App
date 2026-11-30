// absence-alerts — weekly «متابعة الغياب» for each family's servants.
//
// Run by Supabase Cron (see README). Lists the children of each family
// (class + gender) who have not attended (P/L, any service except visits)
// for 2 / 3+ weeks, and notifies that family's servants (inbox doc + push).
// Rule: absence.ts. Inbox ids are absence_<week>_<class>_<gender>_<uid> and
// created once, so a repeated run never notifies twice.
//
// Monthly mode: POST body {"report": "monthly"} sends each family's servants
// the «المواظبين» of the previous month per service (regulars.ts). Inbox ids
// are regulars_<YYYY-MM>_<class>_<gender>_<uid>, created once.
//
// Auth:    header `x-cron-secret` must equal the ABSENCE_CRON_SECRET secret.
// Deploy:  supabase functions deploy absence-alerts --no-verify-jwt
// Secrets: ABSENCE_CRON_SECRET, FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL,
//          FIREBASE_PRIVATE_KEY

import { alertText, cairoDate, computeAbsences, isFamilyServant, LOOKBACK_DAYS, tokensOf } from './absence.ts';
import { Reader, sendPush, serviceAccountFromEnv } from './firebase_rest.ts';
import { computeRegulars, previousMonth, regularsText } from './regulars.ts';

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

/** Runs [fn] over [items] with at most [n] in flight. */
async function pool<T>(items: T[], n: number, fn: (t: T) => Promise<void>) {
  let i = 0;
  await Promise.all(Array.from({ length: Math.min(n, items.length) }, async () => {
    while (i < items.length) await fn(items[i++]);
  }));
}

/**
 * Inbox doc id. Keeps Arabic class names as they are (a `\w`-only filter
 * would turn same-length names into the same id); only `/`, whitespace and
 * control characters are replaced.
 */
export function inboxId(
  week: string,
  userClass: string,
  gender: string,
  uid: string,
  prefix = 'absence',
): string {
  // deno-lint-ignore no-control-regex
  const safe = (s: string) => s.replace(/[\/\s\u0000-\u001f]/g, '_');
  return `${prefix}_${week}_${safe(userClass)}_${gender}_${safe(uid)}`;
}

/** Constant-time string comparison. */
function sameSecret(a: string, b: string): boolean {
  if (!a || !b || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

export async function handle(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response('ok');
  if (req.method !== 'POST') return json(405, { success: false, error: 'method_not_allowed' });
  if (!sameSecret(req.headers.get('x-cron-secret') ?? '', Deno.env.get('ABSENCE_CRON_SECRET') ?? '')) {
    return json(401, { success: false, error: 'unauthorized' });
  }

  let monthly = false;
  try {
    const body = await req.json();
    monthly = body?.report === 'monthly';
  } catch {
    // empty body = weekly absence alerts
  }

  try {
    const sa = serviceAccountFromEnv();
    const db = new Reader(sa);
    if (monthly) return json(200, await monthlyRegulars(sa, db));
    const now = new Date();
    const today = cairoDate(now);
    const since = cairoDate(new Date(now.getTime() - LOOKBACK_DAYS * 86_400_000));

    const [children, servants, attendance] = await Promise.all([
      db.where('users', 'userType', 'CH'),
      db.where('users', 'userType', 'SV'),
      db.whereGte('attendance', 'date', since),
    ]);
    const families = computeAbsences(children, attendance.map(([, d]) => d), today);

    let notified = 0;
    let pushed = 0;
    const jobs: { uid: string; u: Record<string, unknown>; f: (typeof families)[number] }[] = [];
    for (const f of families) {
      for (const [uid, u] of servants) {
        const prefs = (u.notificationPrefs ?? {}) as Record<string, unknown>;
        if (isFamilyServant(u, f.userClass, f.gender) && prefs.absence !== false) jobs.push({ uid, u, f });
      }
    }

    await pool(jobs, 12, async ({ uid, u, f }) => {
      const { title, body } = alertText(f);
      const data = { type: 'absence_alert', userClass: f.userClass, userGender: f.gender, week: today };
      const created = await db.createOnce(
        `notifications/${inboxId(today, f.userClass, f.gender, uid)}`,
        { title, body, data, userId: uid, type: 'absence_alert', isRead: false, sourcePath: 'absence-alerts' },
        ['timestamp'],
      );
      if (!created) return;
      notified++;
      for (const t of tokensOf(u)) {
        if (await sendPush(sa, t, title, body, { ...data, inboxSaved: 'true' }).catch(() => false)) pushed++;
      }
    });

    return json(200, { success: true, families: families.length, notified, pushed });
  } catch (e) {
    console.error('absence-alerts failed', e);
    return json(500, { success: false, error: 'internal' });
  }
}

/** Sends each family's servants last month's «المواظبين» per service. */
async function monthlyRegulars(sa: ReturnType<typeof serviceAccountFromEnv>, db: Reader) {
  const month = previousMonth(cairoDate(new Date()));
  const [children, servants, attendance] = await Promise.all([
    db.where('users', 'userType', 'CH'),
    db.where('users', 'userType', 'SV'),
    db.whereGte('attendance', 'date', month.from),
  ]);
  const families = computeRegulars(children, attendance.map(([, d]) => d), month);

  let notified = 0;
  let pushed = 0;
  const jobs: { uid: string; u: Record<string, unknown>; f: (typeof families)[number] }[] = [];
  for (const f of families) {
    for (const [uid, u] of servants) {
      const prefs = (u.notificationPrefs ?? {}) as Record<string, unknown>;
      if (isFamilyServant(u, f.userClass, f.gender) && prefs.regulars !== false) jobs.push({ uid, u, f });
    }
  }
  await pool(jobs, 12, async ({ uid, u, f }) => {
    const { title, body } = regularsText(f, month.name);
    const data = { type: 'regulars_report', userClass: f.userClass, userGender: f.gender, month: month.key };
    const created = await db.createOnce(
      `notifications/${inboxId(month.key, f.userClass, f.gender, uid, 'regulars')}`,
      { title, body, data, userId: uid, type: 'regulars_report', isRead: false, sourcePath: 'absence-alerts' },
      ['timestamp'],
    );
    if (!created) return;
    notified++;
    for (const t of tokensOf(u)) {
      if (await sendPush(sa, t, title, body, { ...data, inboxSaved: 'true' }).catch(() => false)) pushed++;
    }
  });
  return { success: true, report: 'monthly', month: month.key, families: families.length, notified, pushed };
}

if (import.meta.main) Deno.serve(handle);
