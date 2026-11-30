import { assert, assertEquals } from 'jsr:@std/assert@1';
import {
  alertText,
  cairoDate,
  computeAbsences,
  type Data,
  type FamilyAbsence,
  isFamilyServant,
} from './absence.ts';

const TODAY = '2026-11-28';

const kid = (id: string, extra: Data = {}): [string, Data] => [
  id,
  { userType: 'CH', userClass: 'X', gender: 'M', fullName: id, createdAt: '2026-01-01T00:00:00.000', ...extra },
];

const rec = (userId: string, date: string, status = 'P', attendanceType = 'sunday_school', extra: Data = {}): Data => ({
  userId, date, status, attendanceType, userType: 'CH', userClass: 'X', userGender: 'M', ...extra,
});

/** A present-yesterday child so the family is never skipped. */
const anchor = (): [[string, Data], Data] => [kid('anchor'), rec('anchor', '2026-11-27T10:00:00.000')];

function run(children: [string, Data][], attendance: Data[]): FamilyAbsence[] {
  const [a, r] = anchor();
  return computeAbsences([a, ...children], [r, ...attendance], TODAY);
}

const only = (res: FamilyAbsence[], id: string) => res.flatMap((f) => f.absent).find((c) => c.id === id);

Deno.test('kid absent 14 days is two', () => {
  const c = only(run([kid('k')], [rec('k', '2026-11-14T10:00:00.000')]), 'k');
  assertEquals(c?.level, 'two');
  assertEquals(c?.lastAttended, '2026-11-14');
});

Deno.test('kid absent 21 days is three (late counts as attended)', () => {
  const c = only(run([kid('k')], [rec('k', '2026-11-07T09:00:00.000', 'L')]), 'k');
  assertEquals(c?.level, 'three');
  assertEquals(c?.lastAttended, '2026-11-07');
});

Deno.test('13 days is not listed', () => {
  assertEquals(only(run([kid('k')], [rec('k', '2026-11-15T23:30:00.000')]), 'k'), undefined);
});

Deno.test('date near midnight uses the date part, not UTC parsing', () => {
  // 2026-11-14 23:59 local is still 14 days before 2026-11-28.
  const c = only(run([kid('k')], [rec('k', '2026-11-14T23:59:00.000')]), 'k');
  assertEquals(c?.level, 'two');
});

Deno.test('no records → three with null lastAttended', () => {
  const c = only(run([kid('k')], []), 'k');
  assertEquals(c, { id: 'k', name: 'k', level: 'three', lastAttended: null });
});

Deno.test('visit and absent/excused records do not count', () => {
  const c = only(run([kid('k')], [
    rec('k', '2026-11-27T10:00:00.000', 'P', 'visit'),
    rec('k', '2026-11-26T10:00:00.000', 'A'),
    rec('k', '2026-11-25T10:00:00.000', 'E'),
  ]), 'k');
  assertEquals(c?.level, 'three');
});

Deno.test('family with no records in the last 14 days is skipped', () => {
  const res = computeAbsences([kid('a'), kid('b')], [rec('a', '2026-11-10T10:00:00.000')], TODAY);
  assertEquals(res, []);
});

Deno.test('a visit alone does not keep a family from being skipped', () => {
  const res = computeAbsences([kid('a')], [rec('a', '2026-11-27T10:00:00.000', 'P', 'visit')], TODAY);
  assertEquals(res, []);
});

Deno.test('inactive and new kids are ignored', () => {
  const res = run([kid('off', { isActive: false }), kid('new', { createdAt: '2026-11-20T10:00:00.000' })], []);
  assertEquals(only(res, 'off'), undefined);
  assertEquals(only(res, 'new'), undefined);
});

Deno.test('legacy record without family stamp counts for the child', () => {
  const res = run([kid('k')], [{ userId: 'k', date: '2026-11-26T10:00:00.000', status: 'P', attendanceType: 'hymns' }]);
  assertEquals(only(res, 'k'), undefined);
});

Deno.test('gender ذكر groups with M; unknown gender / empty class ignored', () => {
  const res = run([kid('ar', { gender: 'ذكر' }), kid('q', { gender: '?' }), kid('e', { userClass: '' })], []);
  assertEquals(res.length, 1);
  assertEquals(res[0].userClass, 'X');
  assertEquals(res[0].gender, 'M');
  assert(only(res, 'ar'));
  assertEquals(only(res, 'q'), undefined);
  assertEquals(only(res, 'e'), undefined);
});

Deno.test('families are separated by gender and three comes before two', () => {
  const res = computeAbsences(
    [kid('m1'), kid('m2'), kid('f1', { gender: 'F' })],
    [
      rec('m1', '2026-11-27T10:00:00.000'),
      rec('m2', '2026-11-12T10:00:00.000'),
      rec('f1', '2026-11-27T10:00:00.000', 'P', 'sunday_school', { userGender: 'F' }),
    ],
    TODAY,
  );
  assertEquals(res.length, 1);
  assertEquals(res[0].absent.map((c) => c.id), ['m2']);
});

Deno.test('alertText caps at 8 names', () => {
  const f: FamilyAbsence = {
    userClass: 'X',
    gender: 'M',
    absent: [
      ...['أ', 'ب', 'ج'].map((n) => ({ id: n, name: n, level: 'three' as const, lastAttended: null })),
      ...['د', 'ه', 'و', 'ز', 'ح', 'ط', 'ي'].map((n) => ({ id: n, name: n, level: 'two' as const, lastAttended: null })),
    ],
  };
  const t = alertText(f);
  assertEquals(t.title, 'متابعة الغياب – أسرة X');
  assertEquals(t.body, 'من ٣ أسابيع+: أ، ب، ج • من أسبوعين: د، ه، و، ز، ح و2 كمان');
});

Deno.test('alertText with only two-week kids has no three part', () => {
  const t = alertText({ userClass: 'X', gender: 'F', absent: [{ id: 'a', name: 'مينا', level: 'two', lastAttended: null }] });
  assertEquals(t.body, 'من أسبوعين: مينا');
});

Deno.test('isFamilyServant: family servants of the same gender, admins included', () => {
  assert(isFamilyServant({ userType: 'SV', userClass: 'Y', servedClasses: ['X'], gender: 'male' }, 'X', 'M'));
  assert(isFamilyServant({ userType: 'SV', userClass: 'X', gender: 'M', isAdmin: true }, 'X', 'M'));
  assert(!isFamilyServant({ userType: 'SV', userClass: 'X', gender: 'F' }, 'X', 'M'));
  assert(!isFamilyServant({ userType: 'SV', userClass: 'X', gender: 'M', isActive: false }, 'X', 'M'));
  assert(!isFamilyServant({ userType: 'CH', userClass: 'X', gender: 'M' }, 'X', 'M'));
});

Deno.test('cairoDate is the Cairo calendar date', () => {
  assertEquals(cairoDate(new Date('2026-11-28T22:30:00Z')), '2026-11-29');
  assertEquals(cairoDate(new Date('2026-11-28T19:00:00Z')), '2026-11-28');
});

Deno.test('the app\'s Arabic visit type (إفتقاد / افتقاد) does not count', () => {
  for (const t of ['إفتقاد', 'افتقاد', 'إفتقاد منزلي']) {
    const c = only(run([kid('k')], [rec('k', '2026-11-27T10:00:00.000', 'P', t)]), 'k');
    assertEquals(c?.level, 'three', t);
  }
});
