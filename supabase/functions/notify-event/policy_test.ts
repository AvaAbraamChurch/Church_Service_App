import { assertEquals } from 'jsr:@std/assert@1';
import { audienceFilter, canonGender, type Data, plan, type Plan } from './policy.ts';

const sv: Data = { userType: 'SV', userClass: 'X', gender: 'M', fullName: 'أبونا سامي' };
const kid: Data = { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'مينا' };

const ok = (p: Plan | { error: string }) => {
  if ('error' in p) throw new Error(`expected a plan, got ${p.error}`);
  return p;
};

Deno.test('genders are canonicalised like the app', () => {
  assertEquals(canonGender('male'), 'M');
  assertEquals(canonGender('ذكر'), 'M');
  assertEquals(canonGender('F'), 'F');
  assertEquals(canonGender('أنثى'), 'F');
  assertEquals(canonGender('x'), '');
});

Deno.test('chat: only the sender can announce his own message', () => {
  const msg = { senderId: 'k1', receiverId: 's1', text: 'ازيك يا أستاذ' };
  const p = ok(plan('message.sent', 'k1', kid, msg, 'messages/m1'));
  assertEquals(p.audience, { kind: 'users', ids: ['s1'] });
  assertEquals(p.title, '💬 رسالة من مينا');
  assertEquals(p.body, 'ازيك يا أستاذ');
  assertEquals(p.key, 'msg_m1');
  assertEquals(plan('message.sent', 'other', kid, msg, 'messages/m1'), { error: 'forbidden' });
});

Deno.test('group chat goes to every member but the sender', () => {
  const p = ok(plan('groupMessage.sent', 's1', sv, { senderId: 's1', groupId: 'g', text: 'اجتماع' },
    'groupMessages/q', { memberIds: ['s1', 'k1', 'k2'], groupName: 'أسرة X' }));
  assertEquals(p.audience, { kind: 'users', ids: ['k1', 'k2'] });
  assertEquals(p.title, '💬 أسرة X');
  assertEquals(p.body, 'أبونا سامي: اجتماع');
});

Deno.test('recitation: child → family servants; review → child', () => {
  const rec = { childId: 'k1', childName: 'مينا', hymnTitle: 'خين أفران', userClass: 'X', userGender: 'M',
    status: 'pending', createdAt: '2026-11-24T10:00:00Z', reviewedBy: '' };
  const a = ok(plan('recitation.submitted', 'k1', kid, rec, 'hymnRecitations/h_k1'));
  assertEquals(a.audience, { kind: 'family', userClass: 'X', gender: 'M' });
  assertEquals(a.key, 'rec_h_k1_2026-11-24T10:00:00Z');
  assertEquals(plan('recitation.submitted', 's1', sv, rec, 'hymnRecitations/h_k1'), { error: 'forbidden' });

  const done = { ...rec, status: 'approved', reviewedBy: 's1', reviewedAt: '2026-11-24T11:00:00Z' };
  const b = ok(plan('recitation.reviewed', 's1', sv, done, 'hymnRecitations/h_k1'));
  assertEquals(b.audience, { kind: 'users', ids: ['k1'] });
  assertEquals(b.title, '🎉 تسميعك اتعتمد');
  assertEquals(plan('recitation.reviewed', 's2', sv, done, 'hymnRecitations/h_k1'), { error: 'forbidden' });
  assertEquals(plan('recitation.reviewed', 's1', sv, { ...rec, reviewedBy: 's1' }, 'hymnRecitations/h_k1'), { error: 'not_ready' });
});

Deno.test('attendance request both ways', () => {
  const r = { childId: 'k1', childName: 'مينا', childClass: 'X', childGender: 'M', status: 'pending',
    attendanceKey: 'holy_mass' };
  const a = ok(plan('attendanceRequest.created', 'k1', kid, r, 'attendance_requests/r1'));
  assertEquals(a.audience, { kind: 'family', userClass: 'X', gender: 'M' });
  const d = { ...r, status: 'rejected', reviewedById: 's1', decisionReason: 'مش موجود' };
  const b = ok(plan('attendanceRequest.reviewed', 's1', sv, d, 'attendance_requests/r1'));
  assertEquals(b.audience, { kind: 'users', ids: ['k1'] });
  assertEquals(b.body.includes('مش موجود'), true);
  assertEquals(b.key, 'attrev_r1_rejected');
});

Deno.test('orders: child → store admins; status → child (staff only)', () => {
  const o = { userId: 'k1', userName: 'مينا', status: 'PENDING', total: 30,
    metadata: { userClass: 'X', userGender: 'M' } };
  const a = ok(plan('order.created', 'k1', kid, o, 'orders/o1'));
  assertEquals(a.audience, { kind: 'storeAdmins', userClass: 'X', gender: 'M' });
  const b = ok(plan('order.status', 's1', sv, { ...o, status: 'COMPLETED' }, 'orders/o1'));
  assertEquals(b.audience, { kind: 'users', ids: ['k1'] });
  assertEquals(b.key, 'orderst_o1_COMPLETED');
  assertEquals(plan('order.status', 'k1', kid, o, 'orders/o1'), { error: 'forbidden' });
});

Deno.test('lesson publish → the class; only a manager of that class', () => {
  const l = { className: 'X', title: 'يوسف الصديق', status: 'published' };
  const a = ok(plan('lesson.published', 's1', sv, l, 'weeklyLessons/l1'));
  assertEquals(a.audience, { kind: 'classChildren', userClass: 'X' });
  assertEquals(plan('lesson.published', 's9', { ...sv, userClass: 'Y' }, l, 'weeklyLessons/l1'), { error: 'forbidden' });
  ok(plan('lesson.published', 's9', { ...sv, userClass: 'Y', servedClasses: ['X'] }, l, 'weeklyLessons/l1'));
  assertEquals(plan('lesson.published', 's1', sv, { ...l, status: 'draft' }, 'weeklyLessons/l1'), { error: 'not_ready' });
});

Deno.test('liturgy note → all children, written by the caller', () => {
  const n = { title: 'الحمل', createdBy: 's1', tag: 'تقدمة الحمل' };
  assertEquals(ok(plan('liturgy.created', 's1', sv, n, 'liturgyNotes/n1')).audience, { kind: 'allChildren' });
  assertEquals(plan('liturgy.created', 'k1', kid, { ...n, createdBy: 'k1' }, 'liturgyNotes/n1'), { error: 'forbidden' });
});

Deno.test('coupons: the servant who adjusted → the child, respecting prefs', () => {
  const t = { userId: 'k1', points: -5, reason: 'شقاوة', newBalance: 40, adjustedBy: 's1', type: 'MANUAL_DEDUCTION' };
  const p = ok(plan('coupon.adjusted', 's1', sv, t, 'pointsTransactions/t1'));
  assertEquals(p.title, '🎟️ تم خصم 5 كوبون');
  assertEquals(p.body, 'السبب: شقاوة • رصيدك الآن: 40');
  assertEquals(p.pref, 'coupons');
  assertEquals(plan('coupon.adjusted', 's2', sv, t, 'pointsTransactions/t1'), { error: 'forbidden' });
  assertEquals(plan('coupon.adjusted', 's1', sv, { ...t, points: 0 }, 'pointsTransactions/t1'), { error: 'not_ready' });
});

Deno.test('unknown events and wrong collections are refused', () => {
  assertEquals(plan('nope', 'k1', kid, {}, 'messages/m'), { error: 'bad_event' });
  assertEquals(plan('message.sent', 'k1', kid, { senderId: 'k1', receiverId: 's' }, 'orders/m'), { error: 'bad_path' });
});

Deno.test('family audience covers home and extra classes, same gender, never the caller', () => {
  const f = audienceFilter({ kind: 'family', userClass: 'X', gender: 'M' }, 's1');
  assertEquals(f({ userType: 'SV', userClass: 'X', gender: 'male' }, 's2'), true);
  assertEquals(f({ userType: 'SV', userClass: 'Y', gender: 'M', servedClasses: ['X'] }, 's3'), true);
  assertEquals(f({ userType: 'SV', userClass: 'X', gender: 'F' }, 's4'), false);
  assertEquals(f({ userType: 'CH', userClass: 'X', gender: 'M' }, 'k'), false);
  assertEquals(f({ userType: 'SV', userClass: 'X', gender: 'M' }, 's1'), false);
  assertEquals(f({ userType: 'SV', userClass: 'X', gender: 'M', isActive: false }, 's5'), false);
});
