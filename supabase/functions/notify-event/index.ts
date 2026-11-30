// notify-event — sends the notification for something a user just did in the
// app (chat message, hymn recitation, attendance request, store order, new
// lesson / liturgy explanation, coupon change).
//
// Security: the app sends only { event, path } plus the caller's Firebase ID
// token (Authorization: Bearer <idToken>). The function verifies the token,
// reads the document itself and checks the caller really is its author (see
// policy.ts). Recipients, titles and texts are decided here — never by the
// app — so no key in the app can be abused to notify arbitrary people.
// Each notification doc id is "<event key>_<recipient>" and is created only
// once, so retries never notify twice.
//
// Deploy:  supabase functions deploy notify-event --no-verify-jwt
// Secrets: FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY

import { Reader, sendPush, serviceAccountFromEnv, verifyIdToken } from './firebase_rest.ts';
import { type Audience, audienceFilter, type Data, plan, tokensOf, wants } from './policy.ts';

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

const MAX_RECIPIENTS = 1500;

async function recipients(db: Reader, a: Audience, callerId: string): Promise<[string, Data][]> {
  const keep = audienceFilter(a, callerId);
  let rows: [string, Data][];
  switch (a.kind) {
    case 'users': {
      const ids = [...new Set(a.ids.filter(Boolean))];
      const docs = await db.getMany(ids.map((id) => `users/${id}`));
      rows = ids.map((id) => [id, docs.get(`users/${id}`)] as [string, Data | null])
        .filter((r): r is [string, Data] => r[1] != null);
      break;
    }
    case 'family':
      rows = await db.where('users', 'userType', 'SV');
      break;
    case 'storeAdmins': {
      const admins = (await db.where('users', 'storeAdmin', true)).filter(([id, u]) => keep(u, id));
      if (admins.length) return admins;
      // Nobody manages this class's store: tell the family's servants.
      return recipients(db, { kind: 'family', userClass: a.userClass, gender: a.gender }, callerId);
    }
    case 'classChildren':
      rows = await db.where('users', 'userClass', a.userClass);
      break;
    case 'allChildren':
      rows = await db.where('users', 'userType', 'CH');
      break;
  }
  return rows.filter(([id, u]) => keep(u, id)).slice(0, MAX_RECIPIENTS);
}

/** Runs [fn] over [items] with at most [n] in flight. */
async function pool<T>(items: T[], n: number, fn: (t: T) => Promise<void>) {
  let i = 0;
  await Promise.all(Array.from({ length: Math.min(n, items.length) }, async () => {
    while (i < items.length) await fn(items[i++]);
  }));
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS });
  if (req.method !== 'POST') return json(405, { success: false, error: 'method_not_allowed' });

  try {
    const sa = serviceAccountFromEnv();
    const idToken = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
    let callerId: string;
    try {
      callerId = await verifyIdToken(idToken, sa.projectId);
    } catch (_) {
      return json(401, { success: false, error: 'unauthenticated' });
    }

    const input = await req.json().catch(() => null);
    const event = typeof input?.event === 'string' ? input.event : '';
    const path = typeof input?.path === 'string' ? input.path : '';
    if (!event || !path || path.length > 300) {
      return json(400, { success: false, error: 'bad_request' });
    }

    const db = new Reader(sa);
    const [caller, doc] = [await db.get(`users/${callerId}`), await db.get(path).catch(() => null)];
    if (!caller) return json(403, { success: false, error: 'forbidden' });
    if (!doc) return json(404, { success: false, error: 'not_found' });
    const extra = event === 'groupMessage.sent' && typeof doc.groupId === 'string' && doc.groupId
      ? await db.get(`groupChats/${doc.groupId}`)
      : null;

    const p = plan(event, callerId, caller, doc, path, extra);
    if ('error' in p) {
      const status = p.error === 'forbidden' ? 403 : p.error === 'not_ready' ? 409 : 400;
      return json(status, { success: false, error: p.error });
    }

    const people = (await recipients(db, p.audience, callerId)).filter(([, u]) => wants(u, p.pref));
    let notified = 0;
    let pushed = 0;
    await pool(people, 12, async ([uid, u]) => {
      const created = await db.createOnce(
        `notifications/${p.key}_${uid}`.replace(/[^\w\-\/:.@]/g, '_'),
        {
          title: p.title,
          body: p.body,
          data: p.data,
          userId: uid,
          type: p.type,
          isRead: false,
          actorId: callerId,
          sourcePath: path,
        },
        ['timestamp'],
      );
      if (!created) return; // already notified for this event
      notified++;
      const data = { ...p.data, type: p.type, inboxSaved: 'true' };
      for (const t of tokensOf(u)) {
        if (await sendPush(sa, t, p.title, p.body, data).catch(() => false)) pushed++;
      }
    });

    return json(200, { success: true, notified, pushed });
  } catch (e) {
    console.error('notify-event failed', e);
    return json(500, { success: false, error: 'internal' });
  }
});
