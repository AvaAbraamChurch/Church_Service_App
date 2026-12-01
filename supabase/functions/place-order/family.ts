// Canonical "family" stamp (class + gender) for a user document. Must produce
// the same values as the Dart `FamilyScope.fromUserData` so Firestore rules
// can compare stamps across writers.

const MALE = new Set(['m', 'male', 'ذكر']);
const FEMALE = new Set(['f', 'female', 'أنثى']);

/** 'M' / 'F' from a code, English or Arabic word; '' when unrecognised. */
export function canonicalGender(raw: unknown): 'M' | 'F' | '' {
  if (raw === null || raw === undefined) return '';
  const v = String(raw).trim().toLowerCase();
  if (MALE.has(v)) return 'M';
  if (FEMALE.has(v)) return 'F';
  return '';
}

/** `{ userClass, userGender }` for a raw `users/{uid}` document. */
export function familyStamp(user: Record<string, unknown>): {
  userClass: string;
  userGender: string;
} {
  return {
    userClass: String(user.userClass ?? user.class ?? '').trim(),
    userGender: canonicalGender(user.gender),
  };
}
