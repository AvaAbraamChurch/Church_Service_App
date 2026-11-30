// Pure decisions for admin-reset-password (unit-tested in policy_test.ts).

export type Data = Record<string, unknown>;

/** Only priests and users flagged isAdmin may reset passwords. */
export function canResetPasswords(caller: Data | null): boolean {
  if (!caller) return false;
  return caller.isAdmin === true || caller.userType === 'PR';
}

export interface ResetRequest {
  uid?: string;
  email?: string;
  newPassword?: string;
  autoGenerate: boolean;
}

/** Validates the JSON body; throws a short error code on bad input. */
export function parseRequest(body: unknown): ResetRequest {
  if (!body || typeof body !== 'object') throw new Error('bad_request');
  const b = body as Record<string, unknown>;
  const uid = typeof b.uid === 'string' && b.uid.trim() ? b.uid.trim() : undefined;
  const email = typeof b.email === 'string' && b.email.trim() ? b.email.trim() : undefined;
  if (!uid && !email) throw new Error('uid_or_email_required');
  const autoGenerate = b.autoGenerate !== false;
  let newPassword: string | undefined;
  if (!autoGenerate) {
    if (typeof b.newPassword !== 'string' || b.newPassword.length < 6) {
      throw new Error('password_too_short');
    }
    newPassword = b.newPassword;
  }
  return { uid, email, newPassword, autoGenerate };
}

const ALPHABET = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789';

/** Random, easy-to-read temporary password (no 0/O/1/l/I). */
export function generatePassword(length = 10): string {
  const bytes = new Uint8Array(length);
  crypto.getRandomValues(bytes);
  return Array.from(bytes, (b) => ALPHABET[b % ALPHABET.length]).join('');
}
