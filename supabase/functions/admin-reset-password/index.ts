// admin-reset-password — resets a user's Firebase Auth password.
//
// Security: the caller must send their own Firebase ID token
// (Authorization: Bearer <idToken>). The function verifies it and reads the
// caller's users/{uid} document; only priests (userType 'PR') or users with
// isAdmin == true may reset. No shared API key ships inside the app.
//
// Deploy:  supabase functions deploy admin-reset-password --no-verify-jwt
// Secrets: FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY
//          (the same three the other functions use).

import { importPKCS8, SignJWT } from 'npm:jose@5.9.6';
import { Firestore, serviceAccountFromEnv, type ServiceAccount, verifyIdToken } from './firebase_rest.ts';
import { canResetPasswords, generatePassword, parseRequest } from './policy.ts';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json' },
  });

let authToken: { token: string; exp: number } | null = null;

/** OAuth token for the Identity Toolkit admin API (cached while warm). */
async function identityToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (authToken && authToken.exp > now + 60) return authToken.token;
  const key = await importPKCS8(sa.privateKey, 'RS256');
  const assertion = await new SignJWT({
    scope: 'https://www.googleapis.com/auth/identitytoolkit https://www.googleapis.com/auth/cloud-platform',
  })
    .setProtectedHeader({ alg: 'RS256', typ: 'JWT' })
    .setIssuer(sa.clientEmail)
    .setSubject(sa.clientEmail)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
  });
  const body = await res.json();
  if (!res.ok || !body.access_token) throw new Error('oauth_failed');
  authToken = { token: body.access_token, exp: now + (body.expires_in ?? 3600) };
  return authToken.token;
}

async function identity(sa: ServiceAccount, method: string, payload: unknown) {
  const res = await fetch(
    `https://identitytoolkit.googleapis.com/v1/projects/${sa.projectId}/accounts:${method}`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${await identityToken(sa)}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(payload),
    },
  );
  const body = await res.json().catch(() => ({}));
  return { ok: res.ok, body };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json(405, { success: false, error: 'method_not_allowed' });

  let sa: ServiceAccount;
  try {
    sa = serviceAccountFromEnv();
  } catch (_) {
    return json(500, { success: false, error: 'not_configured' });
  }

  // 1. Who is calling?
  const bearer = req.headers.get('Authorization')?.replace(/^Bearer\s+/i, '') ?? '';
  let callerUid: string;
  try {
    callerUid = await verifyIdToken(bearer, sa.projectId);
  } catch (_) {
    return json(401, { success: false, error: 'unauthenticated' });
  }

  // 2. Are they allowed?
  const fs = new Firestore(sa);
  const tx = await fs.beginTransaction();
  let caller;
  try {
    caller = (await fs.getAll([`users/${callerUid}`], tx)).get(`users/${callerUid}`) ?? null;
  } finally {
    await fs.rollback(tx);
  }
  if (!canResetPasswords(caller)) {
    return json(403, { success: false, error: 'forbidden' });
  }

  // 3. What do they want?
  let request;
  try {
    request = parseRequest(await req.json());
  } catch (e) {
    return json(400, { success: false, error: (e as Error).message });
  }

  // 4. Resolve the target account.
  let localId = request.uid;
  if (!localId && request.email) {
    const found = await identity(sa, 'lookup', { email: [request.email] });
    localId = found.body?.users?.[0]?.localId;
  }
  if (!localId) return json(404, { success: false, error: 'user_not_found' });

  // 5. Reset.
  const password = request.newPassword ?? generatePassword();
  const updated = await identity(sa, 'update', { localId, password });
  if (!updated.ok) {
    const msg = String(updated.body?.error?.message ?? 'update_failed');
    return json(msg.includes('USER_NOT_FOUND') ? 404 : 500, { success: false, error: msg });
  }
  console.log(`[admin-reset-password] ${callerUid} reset ${localId}`);
  return json(200, { success: true, newPassword: password });
});
