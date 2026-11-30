const test = require('node:test');
const assert = require('node:assert');
const {
  stampFromUser,
  planUpdates,
  planOrderUpdates,
  planUserNormalization,
} = require('../lib/family_stamp');

test('stampFromUser trims and falls back to class', () => {
  assert.deepStrictEqual(stampFromUser({ class: ' X ', gender: 'M' }), {
    userClass: 'X',
    userGender: 'M',
  });
});

test('stampFromUser prefers userClass over class', () => {
  assert.strictEqual(stampFromUser({ userClass: 'A', class: 'B', gender: 'f' }).userClass, 'A');
});

test('stampFromUser null when no class', () => {
  assert.strictEqual(stampFromUser({ gender: 'M' }), null);
  assert.strictEqual(stampFromUser({ class: '  ' }), null);
  assert.strictEqual(stampFromUser(undefined), null);
});

test('stampFromUser parses gender words, case-insensitively, else empty', () => {
  assert.strictEqual(stampFromUser({ class: 'X', gender: ' Male ' }).userGender, 'M');
  assert.strictEqual(stampFromUser({ class: 'X', gender: 'FEMALE' }).userGender, 'F');
  assert.strictEqual(stampFromUser({ class: 'X', gender: 'ذكر' }).userGender, 'M');
  assert.strictEqual(stampFromUser({ class: 'X', gender: 'أنثى' }).userGender, 'F');
  assert.strictEqual(stampFromUser({ class: 'X', gender: '??' }).userGender, '');
  assert.strictEqual(stampFromUser({ class: 'X' }).userGender, '');
});

const users = { u1: { class: 'A', gender: 'M' }, u2: { userClass: 'B', gender: 'female' } };

test('planUpdates stamps missing and mismatched docs', () => {
  const docs = [
    { id: 'd1', data: { userId: 'u1' } },
    { id: 'd2', data: { userId: 'u1', userClass: 'Z', userGender: 'M' } },
    { id: 'd3', data: { userId: 'u2', userClass: 'B', userGender: 'F' } },
  ];
  const r = planUpdates(docs, users, 'userId');
  assert.deepStrictEqual(r.updates, [
    { id: 'd1', userClass: 'A', userGender: 'M' },
    { id: 'd2', userClass: 'A', userGender: 'M' },
  ]);
  assert.strictEqual(r.alreadyOk, 1);
});

test('planUpdates counts orphans', () => {
  const r = planUpdates(
    [{ id: 'd1', data: { childId: 'ghost' } }, { id: 'd2', data: {} }],
    users,
    'childId'
  );
  assert.strictEqual(r.orphans, 2);
  assert.deepStrictEqual(r.orphanIds, ['d1', 'd2']);
  assert.strictEqual(r.updates.length, 0);
});

test('planUpdates counts owners without class', () => {
  const r = planUpdates([{ id: 'd1', data: { userId: 'u3' } }], { u3: { gender: 'M' } }, 'userId');
  assert.strictEqual(r.noClass, 1);
  assert.strictEqual(r.updates.length, 0);
});

test('planUpdates accepts a Map of users', () => {
  const r = planUpdates([{ id: 'd1', data: { userId: 'u1' } }], new Map(Object.entries(users)), 'userId');
  assert.strictEqual(r.updates.length, 1);
});

test('idempotent second run changes nothing', () => {
  const docs = [
    { id: 'd1', data: { userId: 'u1' } },
    { id: 'd2', data: { userId: 'u2', userClass: 'old' } },
  ];
  const first = planUpdates(docs, users, 'userId');
  for (const u of first.updates) {
    const d = docs.find((x) => x.id === u.id);
    d.data.userClass = u.userClass;
    d.data.userGender = u.userGender;
  }
  const second = planUpdates(docs, users, 'userId');
  assert.strictEqual(second.updates.length, 0);
  assert.strictEqual(second.alreadyOk, 2);
});

test('planUserNormalization normalizes gender, trims class, copies legacy class', () => {
  const r = planUserNormalization({
    a: { userClass: 'X', gender: 'male' },
    b: { userClass: 'Y', gender: 'أنثى' },
    c: { userClass: ' Z ', gender: 'M' },
    d: { class: 'W', gender: 'F' },
  });
  const byId = Object.fromEntries(r.updates.map((u) => [u.id, u]));
  assert.deepStrictEqual(byId.a, { id: 'a', userClass: 'X', gender: 'M' });
  assert.deepStrictEqual(byId.b, { id: 'b', userClass: 'Y', gender: 'F' });
  assert.deepStrictEqual(byId.c, { id: 'c', userClass: 'Z', gender: 'M' });
  assert.deepStrictEqual(byId.d, { id: 'd', userClass: 'W', gender: 'F' });
  assert.deepStrictEqual(r.unparseableGender, []);
});

test('planUserNormalization leaves canonical users alone', () => {
  const r = planUserNormalization({ a: { userClass: 'X', gender: 'M' }, b: { userClass: 'Y', gender: 'F' } });
  assert.deepStrictEqual(r.updates, []);
});

test('planUserNormalization lists unparseable gender without writing it', () => {
  const r = planUserNormalization({
    a: { userClass: 'X', gender: '???' },
    b: { class: 'Q' },
    c: { userClass: 'X', gender: 'M' },
  });
  assert.deepStrictEqual(r.unparseableGender, ['a', 'b']);
  const byId = Object.fromEntries(r.updates.map((u) => [u.id, u]));
  assert.strictEqual(byId.a, undefined);
  assert.deepStrictEqual(byId.b, { id: 'b', userClass: 'Q', gender: null });
});

const orderUsers = {
  b1: { class: 'A', gender: 'M' },
  b2: { userClass: 'B', gender: 'female' },
  nc: { gender: 'M' },
};
const ord = (userId, meta) => ({ userId, metadata: meta });

test('planOrderUpdates rewrites raw male stamp to M', () => {
  const r = planOrderUpdates(
    [{ id: 'o1', data: ord('b1', { userClass: 'A', userGender: 'male' }) }],
    orderUsers
  );
  assert.deepStrictEqual(r.updates, [{ id: 'o1', userClass: 'A', userGender: 'M' }]);
});

test('planOrderUpdates trims untrimmed class stamp', () => {
  const r = planOrderUpdates(
    [{ id: 'o1', data: ord('b1', { userClass: ' A ', userGender: 'M' }) }],
    orderUsers
  );
  assert.deepStrictEqual(r.updates, [{ id: 'o1', userClass: 'A', userGender: 'M' }]);
});

test('planOrderUpdates counts canonical stamp as alreadyOk', () => {
  const r = planOrderUpdates(
    [{ id: 'o1', data: ord('b2', { userClass: 'B', userGender: 'F' }) }],
    orderUsers
  );
  assert.strictEqual(r.alreadyOk, 1);
  assert.strictEqual(r.updates.length, 0);
});

test('planOrderUpdates stamps unstamped orders and follows current family', () => {
  const r = planOrderUpdates(
    [
      { id: 'o1', data: { userId: 'b1' } },
      { id: 'o2', data: ord('b1', { userClass: 'OLD', userGender: 'F' }) },
    ],
    orderUsers
  );
  assert.deepStrictEqual(r.updates, [
    { id: 'o1', userClass: 'A', userGender: 'M' },
    { id: 'o2', userClass: 'A', userGender: 'M' },
  ]);
});

test('planOrderUpdates reports orphan and no-class buyers', () => {
  const r = planOrderUpdates(
    [
      { id: 'o1', data: ord('ghost', {}) },
      { id: 'o2', data: ord('nc', undefined) },
    ],
    orderUsers
  );
  assert.deepStrictEqual(r.orphanIds, ['o1']);
  assert.deepStrictEqual(r.noClassIds, ['o2']);
  assert.deepStrictEqual(r.unstampedIds, ['o1', 'o2']);
  assert.strictEqual(r.updates.length, 0);
});

test('planOrderUpdates cleans existing stamp of orphan/no-class buyers in place', () => {
  const r = planOrderUpdates(
    [
      { id: 'o1', data: ord('ghost', { userClass: ' X ', userGender: 'ذكر' }) },
      { id: 'o2', data: ord('nc', { userClass: 'Y', userGender: 'M' }) },
      { id: 'o3', data: ord('ghost', { userClass: 'Z', userGender: '??' }) },
    ],
    orderUsers
  );
  assert.deepStrictEqual(r.cleanups, [
    { id: 'o1', userClass: 'X', userGender: 'M' },
    { id: 'o3', userClass: 'Z', userGender: '' },
  ]);
  assert.deepStrictEqual(r.unstampedIds, []);
  assert.strictEqual(r.orphans, 2);
  assert.strictEqual(r.noClass, 1);
});
