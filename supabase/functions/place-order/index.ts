// Supabase Edge Function: place-order  (المعرض — store checkout)
//
// The whole purchase happens here, in ONE Firestore transaction, because the
// rules (rightly) don't let a buyer change their own couponPoints or a
// product's stock:
//   • prices come from the product documents (the app only sends ids + qty),
//   • stock is checked and lowered,
//   • children: the monthly limit (2 items) and their balance are checked,
//     coupons are deducted and a DEDUCTION pointsTransactions row is written,
//   • the order is created (status PENDING, family-stamped metadata).
// Either everything happens or nothing does.
//
// Request:  POST { items: [{ productId, quantity }], notes?: string }
//           Authorization: Bearer <Firebase ID token>
// Response: { success: true, orderId, total, pointsCost, newBalance? }
// Errors:   { success: false, error, ...details }
//   unauthorized 401 · user_not_found 403 · empty_cart / bad_quantity 400 ·
//   product_not_found 404 · product_unavailable 409 · out_of_stock 409 ·
//   monthly_limit 409 {remaining} · insufficient_points 409 {needed, available} ·
//   busy_try_again 503
//
// Required secrets (same as nogm-quiz): FIREBASE_PROJECT_ID,
//   FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY
// Deploy:  supabase functions deploy place-order --no-verify-jwt

import { type Data, Firestore, FirestoreError, serviceAccountFromEnv, verifyIdToken, type Write } from './firebase_rest.ts';
import { type CartLine, CheckoutError, cairoMonth, itemsThisMonth, priceOrder } from './checkout.ts';
import { familyStamp } from './family.ts';

export const CHILD_MONTHLY_LIMIT = 2;

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  });
}

const STATUS: Record<string, number> = {
  empty_cart: 400,
  bad_quantity: 400,
  product_not_found: 404,
  product_unavailable: 409,
  out_of_stock: 409,
  monthly_limit: 409,
  insufficient_points: 409,
  user_not_found: 403,
};

const newId = () => crypto.randomUUID().replace(/-/g, '').slice(0, 20);

export async function handle(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS_HEADERS });
  if (req.method !== 'POST') return json({ success: false, error: 'method_not_allowed' }, 405);

  const sa = serviceAccountFromEnv();
  let uid: string;
  try {
    const token = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '');
    uid = await verifyIdToken(token, sa.projectId);
  } catch (_) {
    return json({ success: false, error: 'unauthorized' }, 401);
  }

  let body: Data;
  try {
    body = await req.json();
  } catch (_) {
    return json({ success: false, error: 'empty_cart' }, 400);
  }
  const lines: CartLine[] = Array.isArray(body.items) ? body.items : [];
  const notes = typeof body.notes === 'string' && body.notes.trim() ? body.notes.trim().slice(0, 500) : null;

  const fs = new Firestore(sa);
  try {
    // Monthly limit uses a query, which can't run inside the transaction.
    // A child racing two checkouts within the same second is not a concern.
    const pastOrders = await fs.whereEq('orders', 'userId', uid);
    const boughtThisMonth = itemsThisMonth(pastOrders, cairoMonth(new Date()));

    const result = await withTransaction(fs, async (read) => {
      const userPath = `users/${uid}`;
      const productIds = [...new Set(lines.map((l) => String(l?.productId ?? '')).filter(Boolean))];
      const docs = await read([userPath, ...productIds.map((id) => `products/${id}`)]);
      const user = docs.get(userPath);
      if (!user) throw new CheckoutError('user_not_found');

      const isChild = String(user.userType ?? '') === 'CH';
      const stamp = familyStamp(user);
      const products: Record<string, Data | null> = {};
      for (const id of productIds) products[id] = docs.get(`products/${id}`) ?? null;

      const priced = priceOrder(lines, products, stamp.userClass, isChild);
      const count = priced.items.reduce((s, i) => s + i.quantity, 0);

      let newBalance: number | undefined;
      if (isChild) {
        if (boughtThisMonth + count > CHILD_MONTHLY_LIMIT) {
          throw new CheckoutError('monthly_limit', {
            remaining: Math.max(0, CHILD_MONTHLY_LIMIT - boughtThisMonth),
          });
        }
        const balance = typeof user.couponPoints === 'number' ? user.couponPoints : 0;
        if (balance < priced.pointsCost) {
          throw new CheckoutError('insufficient_points', { needed: priced.pointsCost, available: balance });
        }
        newBalance = balance - priced.pointsCost;
      }

      const orderId = newId();
      const writes: Write[] = [
        {
          kind: 'create',
          path: `orders/${orderId}`,
          data: {
            userId: uid,
            userName: String(user.fullName ?? 'مستخدم'),
            userEmail: typeof user.email === 'string' ? user.email : null,
            userPhone: String(user.phoneNumber ?? ''),
            deliveryAddress: null,
            items: priced.items,
            subtotal: priced.subtotal,
            discount: priced.discount,
            total: priced.total,
            status: 'PENDING',
            notes,
            completedAt: null,
            metadata: {
              ...stamp,
              ...(isChild ? { paidWithPoints: true, pointsDeducted: priced.pointsCost } : {}),
              placedBy: 'place-order',
            },
          },
          serverTimestamps: ['createdAt', 'updatedAt'],
        },
        ...Object.entries(priced.stock).map(([id, left]): Write => ({
          kind: 'update',
          path: `products/${id}`,
          data: { stock: left },
          serverTimestamps: ['updatedAt'],
        })),
      ];
      if (isChild) {
        writes.push(
          { kind: 'update', path: userPath, data: { couponPoints: newBalance }, serverTimestamps: ['updatedAt'] },
          {
            kind: 'create',
            path: `pointsTransactions/${newId()}`,
            data: {
              userId: uid,
              ...stamp,
              orderId,
              points: -priced.pointsCost,
              type: 'DEDUCTION',
              reason: 'Order purchase',
              previousBalance: newBalance! + priced.pointsCost,
              newBalance,
            },
            serverTimestamps: ['createdAt'],
          },
        );
      }
      return {
        writes,
        result: { orderId, total: priced.total, pointsCost: isChild ? priced.pointsCost : 0, newBalance },
      };
    });
    return json({ success: true, ...result });
  } catch (e) {
    if (e instanceof CheckoutError) {
      return json({ success: false, error: e.code, ...e.extra }, STATUS[e.code] ?? 400);
    }
    if (e instanceof Error && e.message === 'busy_try_again') {
      return json({ success: false, error: 'busy_try_again' }, 503);
    }
    console.error('[place-order]', e);
    return json({ success: false, error: 'server_error' }, 500);
  }
}

/** Firestore REST transaction with retry on contention (as nogm-quiz). */
async function withTransaction<T>(
  fs: Firestore,
  body: (read: (paths: string[]) => Promise<Map<string, Data | null>>) => Promise<{ writes: Write[]; result: T }>,
): Promise<T> {
  for (let attempt = 0; attempt < 6; attempt++) {
    const tx = await fs.beginTransaction();
    try {
      const { writes, result } = await body((paths) => fs.getAll(paths, tx));
      await fs.commit(writes, tx);
      return result;
    } catch (e) {
      await fs.rollback(tx);
      if (e instanceof FirestoreError && (e.status === 'ABORTED' || e.status === 'ALREADY_EXISTS')) {
        await new Promise((r) => setTimeout(r, 40 * (attempt + 1) + Math.random() * 60));
        continue;
      }
      throw e;
    }
  }
  throw new Error('busy_try_again');
}

if (import.meta.main) Deno.serve(handle);
