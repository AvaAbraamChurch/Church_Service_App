// Monthly «المواظبين» report rule: pure, no I/O (tested in regulars_test.ts).
//
// A child is «مواظب» in a service (القداس / مدارس الأحد / الألحان / درس الكتاب)
// when they attended it (status P or L) on REGULAR_MIN or more different days
// of the month. Each family (class + gender) gets its own lists.

import { canonGender, type Data, dateOf } from './absence.ts';

export const REGULAR_MIN = 4;

export type Service = 'mass' | 'sunday' | 'hymns' | 'bible';
export const SERVICES: Service[] = ['mass', 'sunday', 'hymns', 'bible'];
export const SERVICE_LABEL: Record<Service, string> = {
  mass: 'القداس',
  sunday: 'مدارس الأحد',
  hymns: 'الألحان',
  bible: 'درس الكتاب',
};

export interface FamilyRegulars {
  userClass: string;
  gender: string;
  /** Names per service, sorted. */
  regulars: Record<Service, string[]>;
}

export interface Month {
  /** YYYY-MM-DD, first day. */
  from: string;
  /** YYYY-MM-DD, last day. */
  to: string;
}

const MONTH_NAMES = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

const str = (v: unknown) => (typeof v === 'string' ? v : v == null ? '' : String(v)).trim();

/** The calendar month before [today] (YYYY-MM-DD, Cairo). */
export function previousMonth(today: string): Month & { key: string; name: string } {
  let y = Number(today.slice(0, 4));
  let m = Number(today.slice(5, 7)) - 1; // previous month, 1-based
  if (m === 0) {
    m = 12;
    y--;
  }
  const mm = String(m).padStart(2, '0');
  const last = new Date(Date.UTC(y, m, 0)).getUTCDate();
  return { from: `${y}-${mm}-01`, to: `${y}-${mm}-${last}`, key: `${y}-${mm}`, name: MONTH_NAMES[m - 1] };
}

/** Which of the four services a stored attendanceType is (null for others). */
export function serviceOf(type: unknown): Service | null {
  const t = str(type).replace(/[أإآ]/g, 'ا').replace(/ى/g, 'ي');
  if (t === 'القداس' || t === 'قداس') return 'mass';
  if (t === 'مدارس الاحد') return 'sunday';
  if (t === 'الحان' || t === 'الالحان') return 'hymns';
  if (t === 'درس الكتاب' || t === 'درس كتاب') return 'bible';
  return null;
}

const familyKey = (c: string, g: string) => `${c}\u0000${g}`;

export function computeRegulars(children: [string, Data][], attendance: Data[], month: Month): FamilyRegulars[] {
  const kids = new Map<string, { name: string; userClass: string; gender: string }>();
  for (const [id, u] of children) {
    if (str(u.userType) !== 'CH' || u.isActive === false) continue;
    const userClass = str(u.userClass ?? u.class);
    const gender = canonGender(u.gender);
    if (!userClass || !gender) continue;
    kids.set(id, { name: str(u.fullName ?? u.name) || id, userClass, gender });
  }

  const days = new Map<string, Set<string>>(); // `${child}|${service}` → days
  const active = new Set<string>(); // families with any record this month
  for (const r of attendance) {
    const kid = kids.get(str(r.userId));
    const day = dateOf(r.date);
    if (!kid || !day || day < month.from || day > month.to) continue;
    active.add(familyKey(kid.userClass, kid.gender));
    const service = serviceOf(r.attendanceType);
    const status = str(r.status).toUpperCase();
    if (!service || (status !== 'P' && status !== 'L')) continue;
    const k = `${str(r.userId)}|${service}`;
    if (!days.has(k)) days.set(k, new Set());
    days.get(k)!.add(day);
  }

  const out = new Map<string, FamilyRegulars>();
  for (const [id, k] of kids) {
    const key = familyKey(k.userClass, k.gender);
    if (!active.has(key)) continue;
    let f = out.get(key);
    if (!f) {
      f = { userClass: k.userClass, gender: k.gender, regulars: { mass: [], sunday: [], hymns: [], bible: [] } };
      out.set(key, f);
    }
    for (const s of SERVICES) {
      if ((days.get(`${id}|${s}`)?.size ?? 0) >= REGULAR_MIN) f.regulars[s].push(k.name);
    }
  }
  for (const f of out.values()) {
    for (const s of SERVICES) f.regulars[s].sort((a, b) => a.localeCompare(b, 'ar'));
  }
  return [...out.values()];
}

/** Title and body of one family's monthly report. */
export function regularsText(f: FamilyRegulars, monthName: string): { title: string; body: string } {
  const lines = SERVICES.map((s) => `${SERVICE_LABEL[s]}: ${f.regulars[s].length ? f.regulars[s].join('، ') : '—'}`);
  return { title: `⭐ مواظبين شهر ${monthName} – أسرة ${f.userClass}`, body: lines.join('\n') };
}
