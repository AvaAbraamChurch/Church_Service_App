// Minimal Firebase access for Supabase Edge Functions — no firebase-admin.
//
// firebase-admin is too heavy for an Edge worker (it hits the CPU/memory
// limit, error 546 WORKER_RESOURCE_LIMIT). This file does the two things the
// function needs with small, fast pieces instead:
//   * verify a Firebase ID token against Google's public keys (jose + WebCrypto)
//   * read/write Firestore through its REST API, authorised with an OAuth
//     token minted from the service account (cached across warm invocations)
//
// Emulators (local testing only): when FIREBASE_AUTH_EMULATOR_HOST is set,
// ID tokens are decoded without signature checks (the Auth emulator doesn't
// sign them); when FIRESTORE_EMULATOR_HOST is set, Firestore calls go to the
// emulator as an admin. Never set these on the deployed function.

import { createRemoteJWKSet, decodeJwt, importPKCS8, jwtVerify, SignJWT } from 'npm:jose@5.9.6';

// deno-lint-ignore no-explicit-any
export type Data = Record<string, any>;

export interface ServiceAccount {
  projectId: string;
  clientEmail: string;
  privateKey: string;
}

export function serviceAccountFromEnv(): ServiceAccount {
  const projectId = Deno.env.get('FIREBASE_PROJECT_ID') ?? '';
  const clientEmail = Deno.env.get('FIREBASE_CLIENT_EMAIL') ?? '';
  // Secrets usually store the key with literal "\n" — restore real newlines.
  const privateKey = (Deno.env.get('FIREBASE_PRIVATE_KEY') ?? '').replace(/\\n/g, '\n');
  if (!projectId || !clientEmail || !privateKey) {
    throw new Error('Firebase service account secrets are not configured.');
  }
  return { projectId, clientEmail, privateKey };
}

// ── ID tokens ───────────────────────────────────────────────────────────────

const JWKS = createRemoteJWKSet(
  new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'),
);

/** Returns the uid of a valid Firebase ID token for [projectId], or throws. */
export async function verifyIdToken(idToken: string, projectId: string): Promise<string> {
  if (Deno.env.get('FIREBASE_AUTH_EMULATOR_HOST')) {
    const p = decodeJwt(idToken);
    if (p.aud !== projectId || !p.sub) throw new Error('bad emulator token');
    return p.sub;
  }
  const { payload } = await jwtVerify(idToken, JWKS, {
    issuer: `https://securetoken.google.com/${projectId}`,
    audience: projectId,
    algorithms: ['RS256'],
  });
  if (!payload.sub) throw new Error('token has no subject');
  return payload.sub;
}

// ── OAuth access token for Firestore ───────────────────────────────────────

let cachedToken: { token: string; expiresAt: number } | null = null;

export async function accessToken(sa: ServiceAccount): Promise<string> {
  if (Deno.env.get('FIRESTORE_EMULATOR_HOST')) return 'owner';
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt > now + 60) return cachedToken.token;

  const key = await importPKCS8(sa.privateKey, 'RS256');
  const assertion = await new SignJWT({
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging',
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
  if (!res.ok || !body.access_token) {
    throw new Error(`OAuth token request failed: ${res.status} ${JSON.stringify(body)}`);
  }
  cachedToken = { token: body.access_token, expiresAt: now + (body.expires_in ?? 3600) };
  return cachedToken.token;
}

// ── Firestore value encoding ───────────────────────────────────────────────

// deno-lint-ignore no-explicit-any
export function decodeValue(v: any): unknown {
  if (v == null) return null;
  if ('stringValue' in v) return v.stringValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return Number(v.doubleValue);
  if ('booleanValue' in v) return v.booleanValue;
  if ('nullValue' in v) return null;
  if ('timestampValue' in v) return v.timestampValue;
  if ('referenceValue' in v) return v.referenceValue;
  if ('arrayValue' in v) return (v.arrayValue.values ?? []).map(decodeValue);
  if ('mapValue' in v) return decodeFields(v.mapValue.fields ?? {});
  return null;
}

// deno-lint-ignore no-explicit-any
export function decodeFields(fields: Record<string, any>): Data {
  const out: Data = {};
  for (const [k, v] of Object.entries(fields ?? {})) out[k] = decodeValue(v);
  return out;
}

// deno-lint-ignore no-explicit-any
export function encodeValue(v: unknown): any {
  if (v === null || v === undefined) return { nullValue: null };
  if (typeof v === 'string') return { stringValue: v };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') {
    return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  }
  if (Array.isArray(v)) return { arrayValue: { values: v.map(encodeValue) } };
  if (typeof v === 'object') return { mapValue: { fields: encodeFields(v as Data) } };
  return { stringValue: String(v) };
}

export function encodeFields(d: Data) {
  // deno-lint-ignore no-explicit-any
  const out: Record<string, any> = {};
  for (const [k, v] of Object.entries(d)) out[k] = encodeValue(v);
  return out;
}

// ── Firestore REST client ──────────────────────────────────────────────────

export class FirestoreError extends Error {
  constructor(public httpStatus: number, public status: string, message: string) {
    super(message);
  }
}

/** A write for [Firestore.commit]. */
export type Write =
  | { kind: 'create'; path: string; data: Data; serverTimestamps?: string[] }
  | { kind: 'update'; path: string; data: Data; serverTimestamps?: string[] };

export class Firestore {
  private root: string;
  private base: string;

  constructor(private sa: ServiceAccount) {
    this.root = `projects/${sa.projectId}/databases/(default)/documents`;
    const emu = Deno.env.get('FIRESTORE_EMULATOR_HOST');
    this.base = emu ? `http://${emu}/v1` : 'https://firestore.googleapis.com/v1';
  }

  private name(path: string) {
    return `${this.root}/${path}`;
  }

  // deno-lint-ignore no-explicit-any
  private async call(method: string, body: unknown): Promise<any> {
    const res = await fetch(`${this.base}/${this.root}:${method}`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${await accessToken(this.sa)}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
    });
    const text = await res.text();
    // deno-lint-ignore no-explicit-any
    let json: any = null;
    try {
      json = text ? JSON.parse(text) : null;
    } catch (_) { /* not JSON */ }
    if (!res.ok) {
      const err = Array.isArray(json) ? json[0]?.error : json?.error;
      throw new FirestoreError(res.status, err?.status ?? '', err?.message ?? text);
    }
    return json;
  }

  async beginTransaction(): Promise<string> {
    return (await this.call('beginTransaction', { options: { readWrite: {} } })).transaction;
  }

  async rollback(transaction: string) {
    try {
      await this.call('rollback', { transaction });
    } catch (_) { /* best effort */ }
  }

  /** Reads documents inside [transaction]; missing documents map to null. */
  async getAll(paths: string[], transaction: string): Promise<Map<string, Data | null>> {
    const rows = await this.call('batchGet', {
      documents: paths.map((p) => this.name(p)),
      transaction,
    });
    const out = new Map<string, Data | null>(paths.map((p) => [p, null]));
    for (const r of rows ?? []) {
      if (r.found) {
        out.set(r.found.name.slice(this.root.length + 1), decodeFields(r.found.fields ?? {}));
      }
    }
    return out;
  }

  /** Commits [writes] atomically. `create` fails if the document exists. */
  async commit(writes: Write[], transaction: string) {
    await this.call('commit', {
      transaction,
      writes: writes.map((w) => ({
        update: { name: this.name(w.path), fields: encodeFields(w.data) },
        ...(w.kind === 'update'
          ? { updateMask: { fieldPaths: Object.keys(w.data) }, currentDocument: { exists: true } }
          : { currentDocument: { exists: false } }),
        updateTransforms: (w.serverTimestamps ?? []).map((f) => ({
          fieldPath: f,
          setToServerValue: 'REQUEST_TIME',
        })),
      })),
    });
  }
}

// ── notify-event helpers (no transaction needed) ──────────────────────────

export class Reader {
  private root: string;
  private base: string;
  constructor(private sa: ServiceAccount) {
    this.root = `projects/${sa.projectId}/databases/(default)/documents`;
    const emu = Deno.env.get('FIRESTORE_EMULATOR_HOST');
    this.base = emu ? `http://${emu}/v1` : 'https://firestore.googleapis.com/v1';
  }

  // deno-lint-ignore no-explicit-any
  private async post(url: string, body: unknown): Promise<{ status: number; json: any }> {
    const res = await fetch(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${await accessToken(this.sa)}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
    });
    const text = await res.text();
    let json = null;
    try {
      json = text ? JSON.parse(text) : null;
    } catch (_) { /* not JSON */ }
    return { status: res.status, json };
  }

  /** Reads documents; missing ones map to null. */
  async getMany(paths: string[]): Promise<Map<string, Data | null>> {
    const out = new Map<string, Data | null>(paths.map((p) => [p, null]));
    for (let i = 0; i < paths.length; i += 100) {
      const chunk = paths.slice(i, i + 100);
      const { status, json } = await this.post(`${this.base}/${this.root}:batchGet`, {
        documents: chunk.map((p) => `${this.root}/${p}`),
      });
      if (status >= 300) throw new FirestoreError(status, '', JSON.stringify(json));
      for (const r of json ?? []) {
        if (r.found) out.set(r.found.name.slice(this.root.length + 1), decodeFields(r.found.fields ?? {}));
      }
    }
    return out;
  }

  async get(path: string): Promise<Data | null> {
    return (await this.getMany([path])).get(path) ?? null;
  }

  /** Top-level `collection where field == value` → [id, data][]. */
  async where(collection: string, field: string, value: unknown): Promise<[string, Data][]> {
    const { status, json } = await this.post(`${this.base}/${this.root}:runQuery`, {
      structuredQuery: {
        from: [{ collectionId: collection }],
        where: { fieldFilter: { field: { fieldPath: field }, op: 'EQUAL', value: encodeValue(value) } },
      },
    });
    if (status >= 300) throw new FirestoreError(status, '', JSON.stringify(json));
    const out: [string, Data][] = [];
    for (const r of json ?? []) {
      if (!r.document) continue;
      const name: string = r.document.name;
      out.push([name.slice(name.lastIndexOf('/') + 1), decodeFields(r.document.fields ?? {})]);
    }
    return out;
  }

  /** Top-level `collection where field >= value` → [id, data][]. */
  async whereGte(collection: string, field: string, value: string): Promise<[string, Data][]> {
    const { status, json } = await this.post(`${this.base}/${this.root}:runQuery`, {
      structuredQuery: {
        from: [{ collectionId: collection }],
        where: {
          fieldFilter: { field: { fieldPath: field }, op: 'GREATER_THAN_OR_EQUAL', value: encodeValue(value) },
        },
      },
    });
    if (status >= 300) throw new FirestoreError(status, '', JSON.stringify(json));
    const out: [string, Data][] = [];
    for (const r of json ?? []) {
      if (!r.document) continue;
      const name: string = r.document.name;
      out.push([name.slice(name.lastIndexOf('/') + 1), decodeFields(r.document.fields ?? {})]);
    }
    return out;
  }

  /** Creates [path] unless it exists; false when it already existed. */
  async createOnce(path: string, data: Data, serverTimestamps: string[] = []): Promise<boolean> {
    const { status, json } = await this.post(`${this.base}/${this.root}:commit`, {
      writes: [{
        update: { name: `${this.root}/${path}`, fields: encodeFields(data) },
        currentDocument: { exists: false },
        updateTransforms: serverTimestamps.map((f) => ({ fieldPath: f, setToServerValue: 'REQUEST_TIME' })),
      }],
    });
    if (status < 300) return true;
    const err = Array.isArray(json) ? json[0]?.error : json?.error;
    if (status === 409 || err?.status === 'ALREADY_EXISTS' || err?.status === 'FAILED_PRECONDITION') return false;
    throw new FirestoreError(status, err?.status ?? '', err?.message ?? JSON.stringify(json));
  }
}

/** Sends one FCM v1 message; returns false for dead tokens / failures. */
export async function sendPush(
  sa: ServiceAccount,
  token: string,
  title: string,
  body: string,
  data: Record<string, string>,
): Promise<boolean> {
  if (Deno.env.get('FIRESTORE_EMULATOR_HOST')) return true; // no FCM locally
  const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.projectId}/messages:send`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${await accessToken(sa)}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      message: {
        token,
        notification: { title, body },
        data,
        android: { priority: 'high', notification: { sound: 'default', channel_id: 'high_importance_channel' } },
        apns: { payload: { aps: { sound: 'default' } } },
      },
    }),
  });
  await res.body?.cancel();
  return res.ok;
}
