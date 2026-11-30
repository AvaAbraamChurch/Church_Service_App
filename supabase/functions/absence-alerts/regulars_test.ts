import { assertEquals } from 'jsr:@std/assert@1';
import type { Data } from './absence.ts';
import { computeRegulars, type FamilyRegulars, previousMonth, REGULAR_MIN, regularsText, serviceOf } from './regulars.ts';

const kid = (id: string, extra: Data = {}): [string, Data] => [
  id,
  { userType: 'CH', userClass: 'X', gender: 'M', fullName: id, ...extra },
];

const rec = (userId: string, date: string, attendanceType: string, status = 'P'): Data => ({
  userId, date, status, attendanceType,
});

/** [n] records of [type] for [id] on different November days. */
const times = (id: string, type: string, n: number, status = 'P') =>
  Array.from({ length: n }, (_, i) => rec(id, `2026-11-${String(i + 2).padStart(2, '0')}T10:00:00.000`, type, status));

const MONTH = { from: '2026-11-01', to: '2026-11-30' };

Deno.test('previousMonth: the calendar month before the run date', () => {
  assertEquals(previousMonth('2026-12-01'), { from: '2026-11-01', to: '2026-11-30', key: '2026-11', name: 'نوفمبر' });
  assertEquals(previousMonth('2027-01-01'), { from: '2026-12-01', to: '2026-12-31', key: '2026-12', name: 'ديسمبر' });
  assertEquals(previousMonth('2028-03-01').to, '2028-02-29');
});

Deno.test('serviceOf maps the stored attendance types', () => {
  assertEquals(serviceOf('القداس'), 'mass');
  assertEquals(serviceOf('مدارس الأحد'), 'sunday');
  assertEquals(serviceOf('الحان'), 'hymns');
  assertEquals(serviceOf('ألحان'), 'hymns');
  assertEquals(serviceOf('درس الكتاب'), 'bible');
  assertEquals(serviceOf('إفتقاد'), null);
});

Deno.test(`${REGULAR_MIN}+ attendances of a service in the month = regular in it`, () => {
  const [f] = computeRegulars([kid('a'), kid('b')], [
    ...times('a', 'القداس', 4),
    ...times('b', 'القداس', 3),
  ], MONTH);
  assertEquals(f.regulars.mass, ['a']);
  assertEquals(f.regulars.sunday, []);
});

Deno.test('late counts, absent does not', () => {
  const [f] = computeRegulars([kid('a'), kid('b')], [
    ...times('a', 'مدارس الأحد', 4, 'L'),
    ...times('b', 'مدارس الأحد', 4, 'A'),
  ], MONTH);
  assertEquals(f.regulars.sunday, ['a']);
});

Deno.test('two records on the same day count once', () => {
  const same = Array.from({ length: 4 }, () => rec('a', '2026-11-05T10:00:00.000', 'الحان'));
  const res = computeRegulars([kid('a')], same, MONTH);
  assertEquals(res[0].regulars.hymns, []);
});

Deno.test('records outside the month are ignored', () => {
  const res = computeRegulars([kid('a')], [
    ...times('a', 'درس الكتاب', 3),
    rec('a', '2026-10-31T10:00:00.000', 'درس الكتاب'),
    rec('a', '2026-12-01T10:00:00.000', 'درس الكتاب'),
  ], MONTH);
  assertEquals(res[0].regulars.bible, []);
});

Deno.test('each service is counted on its own', () => {
  const [f] = computeRegulars([kid('a')], [...times('a', 'القداس', 2), ...times('a', 'الحان', 2)], MONTH);
  assertEquals(f.regulars.mass, []);
  assertEquals(f.regulars.hymns, []);
});

Deno.test('families are split by class and gender; names sorted', () => {
  const res = computeRegulars(
    [kid('ب'), kid('أ'), kid('g', { gender: 'F' }), kid('y', { userClass: 'Y' })],
    [...times('ب', 'القداس', 4), ...times('أ', 'القداس', 4), ...times('g', 'القداس', 4), ...times('y', 'القداس', 4)],
    MONTH,
  );
  assertEquals(res.length, 3);
  const xm = res.find((f: FamilyRegulars) => f.userClass === 'X' && f.gender === 'M')!;
  assertEquals(xm.regulars.mass, ['أ', 'ب']);
});

Deno.test('a family with no attendance at all that month is skipped', () => {
  assertEquals(computeRegulars([kid('a')], [], MONTH), []);
});

Deno.test('inactive children and non-children are ignored', () => {
  const res = computeRegulars(
    [kid('a', { isActive: false }), kid('s', { userType: 'SV' }), kid('c')],
    [...times('a', 'القداس', 4), ...times('s', 'القداس', 4), ...times('c', 'القداس', 1)],
    MONTH,
  );
  assertEquals(res[0].regulars.mass, []);
});

Deno.test('regularsText lists the four services in order, «—» when empty', () => {
  const t = regularsText(
    { userClass: 'X', gender: 'M', regulars: { mass: ['أ', 'ب'], sunday: [], hymns: ['ج'], bible: [] } },
    'نوفمبر',
  );
  assertEquals(t.title, '⭐ مواظبين شهر نوفمبر – أسرة X');
  assertEquals(t.body, 'القداس: أ، ب\nمدارس الأحد: —\nالألحان: ج\nدرس الكتاب: —');
});
