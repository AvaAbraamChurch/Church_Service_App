// absence-alerts rule: pure, no I/O (tested in absence_test.ts).
//
// A child "attended" on a day when there is an attendance record with status
// P (present) or L (late) of any type except `visit` (a visit is the servant
// going to the child). Children absent 14+ days are listed as 'two', 21+ days
// as 'three'. Mirrors lib/core/statistics/absence_calculator.dart — keep both
// in step.

// deno-lint-ignore no-explicit-any
export type Data = Record<string, any>;

export type Level = 'two' | 'three';

export interface AbsentChild {
  id: string;
  name: string;
  level: Level;
  /** YYYY-MM-DD (Cairo), or null when nothing in the lookback window. */
  lastAttended: string | null;
}

export interface FamilyAbsence {
  userClass: string;
  gender: string;
  /** 'three' first, then 'two'; each by name. */
  absent: AbsentChild[];
}

export const LOOKBACK_DAYS = 35;
export const TWO_WEEKS = 14;
export const THREE_WEEKS = 21;
export const NAME_CAP = 8;

/** attendanceType values that are a home visit, not the child attending
 * (the app stores `strings.visit` = 'إفتقاد'). */
export const VISIT_TYPES = new Set(['visit', 'إفتقاد', 'افتقاد', 'إفتقاد منزلي']);

const str = (v: unknown) => (typeof v === 'string' ? v : v == null ? '' : String(v)).trim();

/** Same as notify-event/policy.ts. */
export function canonGender(v: unknown): string {
  const s = str(v).toLowerCase();
  if (['m', 'male', 'ذكر'].includes(s)) return 'M';
  if (['f', 'female', 'أنثى', 'انثى'].includes(s)) return 'F';
  return '';
}

/** FCM tokens of a users doc (same as notify-event/policy.ts). */
export function tokensOf(u: Data): string[] {
  const out = new Set<string>();
  if (Array.isArray(u.fcmTokens)) for (const t of u.fcmTokens) if (typeof t === 'string' && t) out.add(t);
  if (typeof u.fcmToken === 'string' && u.fcmToken) out.add(u.fcmToken);
  if (out.size === 0 && typeof u.fcm_token === 'string' && u.fcm_token) out.add(u.fcm_token);
  return [...out];
}

/** Family servants: active SV of the same gender serving the class
 * (admins included — Andrew wants them alerted too). */
export function isFamilyServant(u: Data, userClass: string, gender: string): boolean {
  if (u.isActive === false || str(u.userType) !== 'SV') return false;
  if (!userClass || canonGender(u.gender) !== gender) return false;
  const classes = [str(u.userClass), ...(Array.isArray(u.servedClasses) ? u.servedClasses.map(str) : [])];
  return classes.includes(userClass);
}

const CAIRO = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Africa/Cairo', year: 'numeric', month: '2-digit', day: '2-digit',
});

/** YYYY-MM-DD of [d] in Africa/Cairo. */
export function cairoDate(d: Date): string {
  return CAIRO.format(d);
}

/**
 * Calendar date of a stored value. The app writes local ISO strings without a
 * zone (`2026-11-14T23:59:00.000`) → their date part; Firestore timestamps
 * (`…Z` / with offset) → converted to Cairo.
 */
export function dateOf(v: unknown): string | null {
  const s = str(v);
  if (!/^\d{4}-\d{2}-\d{2}/.test(s)) return null;
  if (/(Z|[+-]\d{2}:?\d{2})$/.test(s)) {
    const d = new Date(s);
    return isNaN(d.getTime()) ? s.slice(0, 10) : cairoDate(d);
  }
  return s.slice(0, 10);
}

/** Whole days from [from] to [to] (both YYYY-MM-DD). */
export function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000);
}

const familyKey = (c: string, g: string) => `${c}\u0000${g}`;

export function computeAbsences(children: [string, Data][], attendance: Data[], today: string): FamilyAbsence[] {
  // Eligible children by id, with their family.
  const kids = new Map<string, { name: string; userClass: string; gender: string }>();
  for (const [id, u] of children) {
    if (str(u.userType) !== 'CH' || u.isActive === false) continue;
    const userClass = str(u.userClass ?? u.class);
    const gender = canonGender(u.gender);
    if (!userClass || !gender) continue;
    const created = dateOf(u.createdAt);
    if (created && daysBetween(created, today) < TWO_WEEKS) continue;
    kids.set(id, { name: str(u.fullName ?? u.name) || id, userClass, gender });
  }

  const last = new Map<string, string>(); // child → latest attended date
  const activeFamilies = new Set<string>(); // families with any record in 14 days
  for (const r of attendance) {
    if (VISIT_TYPES.has(str(r.attendanceType))) continue;
    const kid = kids.get(str(r.userId));
    const day = dateOf(r.date);
    if (!kid || !day) continue;
    const age = daysBetween(day, today);
    if (age < 0 || age > LOOKBACK_DAYS) continue;
    if (age < TWO_WEEKS) activeFamilies.add(familyKey(kid.userClass, kid.gender));
    const status = str(r.status).toUpperCase();
    if (status !== 'P' && status !== 'L') continue;
    const prev = last.get(str(r.userId));
    if (!prev || day > prev) last.set(str(r.userId), day);
  }

  const out = new Map<string, FamilyAbsence>();
  for (const [id, k] of kids) {
    const key = familyKey(k.userClass, k.gender);
    if (!activeFamilies.has(key)) continue;
    const seen = last.get(id) ?? null;
    const days = seen ? daysBetween(seen, today) : Infinity;
    if (days < TWO_WEEKS) continue;
    const level: Level = days >= THREE_WEEKS ? 'three' : 'two';
    let f = out.get(key);
    if (!f) out.set(key, f = { userClass: k.userClass, gender: k.gender, absent: [] });
    f.absent.push({ id, name: k.name, level, lastAttended: seen });
  }
  for (const f of out.values()) {
    f.absent.sort((a, b) =>
      a.level !== b.level ? (a.level === 'three' ? -1 : 1) : a.name.localeCompare(b.name, 'ar')
    );
  }
  return [...out.values()];
}

/** Title and body of one family's weekly alert. */
export function alertText(f: FamilyAbsence, cap = NAME_CAP): { title: string; body: string } {
  const shown = f.absent.slice(0, cap);
  const names = (lvl: Level) => shown.filter((c) => c.level === lvl).map((c) => c.name);
  const parts: string[] = [];
  const three = names('three');
  const two = names('two');
  if (three.length) parts.push(`من ٣ أسابيع+: ${three.join('، ')}`);
  if (two.length) parts.push(`من أسبوعين: ${two.join('، ')}`);
  let body = parts.join(' • ');
  const rest = f.absent.length - shown.length;
  if (rest > 0) body += ` و${rest} كمان`;
  return { title: `متابعة الغياب – أسرة ${f.userClass}`, body };
}
