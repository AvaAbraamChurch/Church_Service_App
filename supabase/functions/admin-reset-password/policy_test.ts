import { assert, assertEquals, assertThrows } from 'jsr:@std/assert@1';
import { canResetPasswords, generatePassword, parseRequest } from './policy.ts';

Deno.test('only admins and priests may reset', () => {
  assert(canResetPasswords({ userType: 'PR' }));
  assert(canResetPasswords({ userType: 'SV', isAdmin: true }));
  assert(!canResetPasswords({ userType: 'SV' }));
  assert(!canResetPasswords({ userType: 'CH', isAdmin: 'true' }));
  assert(!canResetPasswords(null));
});

Deno.test('request needs uid or email; custom password ≥ 6', () => {
  assertThrows(() => parseRequest({}), Error, 'uid_or_email_required');
  assertThrows(() => parseRequest(null), Error, 'bad_request');
  assertEquals(parseRequest({ uid: ' u1 ' }).uid, 'u1');
  assertEquals(parseRequest({ email: 'a@b.c' }).autoGenerate, true);
  assertThrows(
    () => parseRequest({ uid: 'u', autoGenerate: false, newPassword: '123' }),
    Error,
    'password_too_short',
  );
  assertEquals(
    parseRequest({ uid: 'u', autoGenerate: false, newPassword: 'secret1' }).newPassword,
    'secret1',
  );
});

Deno.test('generated passwords are 10 readable chars and vary', () => {
  const a = generatePassword();
  const b = generatePassword();
  assertEquals(a.length, 10);
  assert(/^[a-zA-Z2-9]+$/.test(a));
  assert(!/[0O1lI]/.test(a));
  assert(a !== b);
});
