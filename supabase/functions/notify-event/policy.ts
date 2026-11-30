// notify-event policy: pure decisions, no I/O (tested in policy_test.ts).
//
// For an event the app reports ("I just did X to document D"), decide:
//   * whether the signed-in caller really is the one who did it,
//   * whether the document is in the state the event claims,
//   * who should hear about it (an Audience), and what the notification says.

// deno-lint-ignore no-explicit-any
export type Data = Record<string, any>;

export type Audience =
  | { kind: 'users'; ids: string[] }
  | { kind: 'family'; userClass: string; gender: string } // servants of a family
  | { kind: 'storeAdmins'; userClass: string; gender: string }
  | { kind: 'classChildren'; userClass: string }
  | { kind: 'allChildren' };

export interface Plan {
  audience: Audience;
  title: string;
  body: string;
  type: string;
  data: Record<string, string>;
  /** Idempotency key: the same key never notifies the same person twice. */
  key: string;
  /** Recipient preference that can switch this off (users.notificationPrefs). */
  pref?: 'coupons' | 'nogm';
}

export type PlanResult = Plan | { error: 'bad_event' | 'bad_path' | 'forbidden' | 'not_ready' };

/** Collection each event's document must live in. */
export const EVENT_COLLECTION: Record<string, string> = {
  'message.sent': 'messages',
  'groupMessage.sent': 'groupMessages',
  'recitation.submitted': 'hymnRecitations',
  'recitation.reviewed': 'hymnRecitations',
  'attendanceRequest.created': 'attendance_requests',
  'attendanceRequest.reviewed': 'attendance_requests',
  'order.created': 'orders',
  'order.status': 'orders',
  'lesson.published': 'weeklyLessons',
  'liturgy.created': 'liturgyNotes',
  'coupon.adjusted': 'pointsTransactions',
};

const str = (v: unknown) => (typeof v === 'string' ? v : v == null ? '' : String(v)).trim();

export function canonGender(v: unknown): string {
  const s = str(v).toLowerCase();
  if (['m', 'male', 'ذكر'].includes(s)) return 'M';
  if (['f', 'female', 'أنثى', 'انثى'].includes(s)) return 'F';
  return '';
}

const isStaff = (u: Data) =>
  u.isAdmin === true || ['SV', 'SS', 'PR'].includes(str(u.userType));

const isPriestOrAdmin = (u: Data) => u.isAdmin === true || str(u.userType) === 'PR';

const classesOf = (u: Data): string[] => [
  str(u.userClass),
  ...(Array.isArray(u.servedClasses) ? u.servedClasses.map(str) : []),
  ...(Array.isArray(u.curriculumClasses) ? u.curriculumClasses.map(str) : []),
].filter(Boolean);

const short = (s: string, n = 120) => (s.length > n ? `${s.slice(0, n - 1)}…` : s);


const ATTENDANCE_LABEL: Record<string, string> = {
  holy_mass: 'القداس',
  sunday_school: 'مدارس الأحد',
  hymns: 'الألحان',
  bible: 'درس الكتاب',
  visit: 'الافتقاد',
};

const ORDER_STATUS: Record<string, string> = {
  PENDING: 'مستني المراجعة',
  PROCESSING: 'بيتجهّز',
  COMPLETED: 'جاهز — استلمه 🎁',
  CANCELLED: 'اتلغى',
  REFUNDED: 'اترجعلك الكوبونات',
};

/**
 * [caller] is the signed-in user's `users/{callerId}` doc, [doc] the event's
 * document at [path]; [extra] is a related doc (the group for group chats).
 */
export function plan(
  event: string,
  callerId: string,
  caller: Data,
  doc: Data,
  path: string,
  extra: Data | null = null,
): PlanResult {
  const coll = EVENT_COLLECTION[event];
  if (!coll) return { error: 'bad_event' };
  const parts = path.split('/');
  if (parts.length !== 2 || parts[0] !== coll || !parts[1]) return { error: 'bad_path' };
  const id = parts[1];
  const name = str(caller.fullName) || 'حد';

  switch (event) {
    case 'message.sent': {
      if (str(doc.senderId) !== callerId) return { error: 'forbidden' };
      const to = str(doc.receiverId);
      if (!to || to === callerId) return { error: 'not_ready' };
      const text = str(doc.text);
      return {
        audience: { kind: 'users', ids: [to] },
        title: `💬 رسالة من ${name}`,
        body: text ? short(text) : '📎 مرفق جديد',
        type: 'chat_message',
        data: { screen: 'messages', senderId: callerId },
        key: `msg_${id}`,
      };
    }
    case 'groupMessage.sent': {
      if (str(doc.senderId) !== callerId || !extra) return { error: 'forbidden' };
      const members: string[] = Array.isArray(extra.memberIds) ? extra.memberIds.map(str) : [];
      if (!members.includes(callerId) && !isStaff(caller)) return { error: 'forbidden' };
      const text = str(doc.text);
      return {
        audience: { kind: 'users', ids: members.filter((m) => m && m !== callerId) },
        title: `💬 ${str(extra.groupName) || 'رسالة في الجروب'}`,
        body: `${name}: ${text ? short(text, 100) : '📎 مرفق'}`,
        type: 'chat_message',
        data: { screen: 'messages', groupId: str(doc.groupId) },
        key: `gmsg_${id}`,
      };
    }
    case 'recitation.submitted': {
      if (str(doc.childId) !== callerId) return { error: 'forbidden' };
      if (str(doc.status) !== 'pending') return { error: 'not_ready' };
      return {
        audience: { kind: 'family', userClass: str(doc.userClass), gender: canonGender(doc.userGender) },
        title: '🎤 تسميع جديد',
        body: `${str(doc.childName) || name} سمّع «${str(doc.hymnTitle)}» — اسمعه وقيّمه`,
        type: 'hymn_recitation',
        data: { screen: 'hymn_review', recitationId: id },
        key: `rec_${id}_${str(doc.createdAt)}`,
      };
    }
    case 'recitation.reviewed': {
      if (str(doc.reviewedBy) !== callerId || !isStaff(caller)) return { error: 'forbidden' };
      const st = str(doc.status);
      if (st !== 'approved' && st !== 'needsWork') return { error: 'not_ready' };
      const note = str(doc.servantNote);
      return {
        audience: { kind: 'users', ids: [str(doc.childId)] },
        title: st === 'approved' ? '🎉 تسميعك اتعتمد' : '🎤 جرّب تسمّع تاني',
        body: `«${str(doc.hymnTitle)}»${note ? ` — ${short(note, 100)}` : ''}`,
        type: 'hymn_recitation',
        data: { screen: 'hymns', hymnId: str(doc.hymnId) },
        key: `recrev_${id}_${str(doc.reviewedAt)}`,
      };
    }
    case 'attendanceRequest.created': {
      if (str(doc.childId) !== callerId) return { error: 'forbidden' };
      if (str(doc.status) !== 'pending') return { error: 'not_ready' };
      const what = ATTENDANCE_LABEL[str(doc.attendanceKey)] ?? 'الحضور';
      return {
        audience: { kind: 'family', userClass: str(doc.childClass), gender: canonGender(doc.childGender) },
        title: '🙋 طلب تسجيل حضور',
        body: `${str(doc.childName) || name} بيطلب تسجيل حضور ${what}`,
        type: 'attendance_request',
        data: { screen: 'attendance_requests', requestId: id },
        key: `attreq_${id}`,
      };
    }
    case 'attendanceRequest.reviewed': {
      if (str(doc.reviewedById) !== callerId || !isStaff(caller)) return { error: 'forbidden' };
      const st = str(doc.status);
      if (st === 'pending' || !st) return { error: 'not_ready' };
      const what = ATTENDANCE_LABEL[str(doc.attendanceKey)] ?? 'الحضور';
      const reason = str(doc.decisionReason);
      const approved = st === 'approved';
      return {
        audience: { kind: 'users', ids: [str(doc.childId)] },
        title: approved ? '✅ اتسجّل حضورك' : '❌ طلب الحضور اترفض',
        body: `${what}${reason ? ` — ${short(reason, 100)}` : ''}`,
        type: 'attendance_request',
        data: { screen: 'attendance', requestId: id },
        key: `attrev_${id}_${st}`,
      };
    }
    case 'order.created': {
      if (str(doc.userId) !== callerId) return { error: 'forbidden' };
      const meta = (doc.metadata ?? {}) as Data;
      return {
        audience: { kind: 'storeAdmins', userClass: str(meta.userClass), gender: canonGender(meta.userGender) },
        title: '🛍️ طلب جديد في المتجر',
        body: `${str(doc.userName) || name} طلب بـ ${Number(doc.total ?? 0)} كوبون`,
        type: 'order',
        data: { screen: 'orders', orderId: id },
        key: `order_${id}`,
      };
    }
    case 'order.status': {
      if (!isStaff(caller) && caller.storeAdmin !== true) return { error: 'forbidden' };
      const st = str(doc.status);
      return {
        audience: { kind: 'users', ids: [str(doc.userId)] },
        title: '🛍️ تحديث على طلبك',
        body: `طلبك ${ORDER_STATUS[st] ?? st}`,
        type: 'order',
        data: { screen: 'orders', orderId: id },
        key: `orderst_${id}_${st}`,
      };
    }
    case 'lesson.published': {
      const cls = str(doc.className);
      if (!isStaff(caller) || (!isPriestOrAdmin(caller) && !classesOf(caller).includes(cls))) {
        return { error: 'forbidden' };
      }
      if (str(doc.status) !== 'published' || !cls) return { error: 'not_ready' };
      return {
        audience: { kind: 'classChildren', userClass: cls },
        title: '📖 درس مدارس الأحد الجديد',
        body: `«${str(doc.title)}» نزل — اقراه وحل الأسئلة`,
        type: 'lesson',
        data: { screen: 'lessons', lessonId: id },
        key: `lesson_${id}`,
      };
    }
    case 'liturgy.created': {
      if (str(doc.createdBy) !== callerId || !isStaff(caller)) return { error: 'forbidden' };
      return {
        audience: { kind: 'allChildren' },
        title: '⛪ شرح جديد في القداس',
        body: `«${str(doc.title)}» — ${str(doc.tag) || 'القداس'}`,
        type: 'liturgy',
        data: { screen: 'liturgy', noteId: id },
        key: `lit_${id}`,
      };
    }
    case 'coupon.adjusted': {
      if (str(doc.adjustedBy) !== callerId || !isStaff(caller)) return { error: 'forbidden' };
      const delta = Number(doc.points ?? 0);
      if (!delta) return { error: 'not_ready' };
      const n = Math.abs(delta);
      const reason = str(doc.reason);
      const bal = Number(doc.newBalance ?? 0);
      return {
        audience: { kind: 'users', ids: [str(doc.userId)] },
        title: delta >= 0 ? `🎟️ تم إضافة ${n} كوبون` : `🎟️ تم خصم ${n} كوبون`,
        body: reason ? `السبب: ${reason} • رصيدك الآن: ${bal}` : `رصيدك الآن: ${bal}`,
        type: 'coupon_update',
        data: {
          screen: 'points_history',
          points: String(delta),
          reason,
          newBalance: String(bal),
          inboxSaved: 'true',
          userId: str(doc.userId),
        },
        key: `coupon_${id}`,
        pref: 'coupons',
      };
    }
  }
  return { error: 'bad_event' };
}

/** Whether a users/{uid} doc belongs to [a]; the caller is never included. */
export function audienceFilter(a: Audience, callerId: string) {
  return (u: Data, uid: string): boolean => {
    if (uid === callerId || u.isActive === false) return false;
    switch (a.kind) {
      case 'users':
        return a.ids.includes(uid);
      case 'family':
        return str(u.userType) === 'SV' && u.isAdmin !== true &&
          canonGender(u.gender) === a.gender && a.userClass !== '' &&
          classesOf({ userClass: u.userClass, servedClasses: u.servedClasses }).includes(a.userClass);
      case 'storeAdmins':
        return u.storeAdmin === true &&
          Array.isArray(u.storeAdminClasses) && u.storeAdminClasses.map(str).includes(a.userClass);
      case 'classChildren':
        return str(u.userType) === 'CH' && str(u.userClass) === a.userClass;
      case 'allChildren':
        return str(u.userType) === 'CH';
    }
  };
}

/** FCM tokens of a users doc (same rules as the app's tokensFromUserData). */
export function tokensOf(u: Data): string[] {
  const out = new Set<string>();
  if (Array.isArray(u.fcmTokens)) for (const t of u.fcmTokens) if (typeof t === 'string' && t) out.add(t);
  if (typeof u.fcmToken === 'string' && u.fcmToken) out.add(u.fcmToken);
  if (out.size === 0 && typeof u.fcm_token === 'string' && u.fcm_token) out.add(u.fcm_token);
  return [...out];
}

/** False when the recipient switched this kind of notification off. */
export function wants(u: Data, pref?: 'coupons' | 'nogm'): boolean {
  if (!pref) return true;
  const p = (u.notificationPrefs ?? {}) as Data;
  return p[pref] !== false;
}
