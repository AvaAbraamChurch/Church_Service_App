/**
 * One-shot backfill: stamp each existing order with its buyer's class (and
 * gender) into `metadata`, so the admin orders tab can scope orders to a
 * store admin's assigned classes (`storeAdminClasses`).
 *
 * New orders already carry `metadata.userClass` / `metadata.userGender`
 * (see lib/modules/Store/cart_screen.dart). This backfills the older ones by
 * looking up each order's buyer in the `users` collection.
 *
 * Run from the repo root:
 *   node functions/backfill_order_classes.js
 * Preview only:
 *   node functions/backfill_order_classes.js --dry-run
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const DRY_RUN = process.argv.includes('--dry-run');

function loadEnv(file) {
  const out = {};
  for (const line of fs.readFileSync(file, 'utf8').split('\n')) {
    const t = line.trim();
    if (!t || t.startsWith('#')) continue;
    const eq = t.indexOf('=');
    if (eq === -1) continue;
    const key = t.slice(0, eq).trim();
    let val = t.slice(eq + 1).trim();
    if (val.startsWith('"') && val.endsWith('"')) val = val.slice(1, -1);
    out[key] = val;
  }
  return out;
}

async function main() {
  const env = loadEnv(path.join(__dirname, '..', '.env.supabase'));
  const projectId = env.FIREBASE_PROJECT_ID;
  const clientEmail = env.FIREBASE_CLIENT_EMAIL;
  const privateKey = (env.FIREBASE_PRIVATE_KEY || '').replace(/\\n/g, '\n');
  if (!projectId || !clientEmail || !privateKey) {
    throw new Error('Missing Firebase service-account fields in .env.supabase');
  }

  admin.initializeApp({
    credential: admin.credential.cert({ projectId, clientEmail, privateKey }),
  });
  const db = admin.firestore();

  const ordersSnap = await db.collection('orders').get();
  console.log(`Found ${ordersSnap.size} orders.`);

  const userCache = new Map();
  async function classForUser(userId) {
    if (!userId) return null;
    if (userCache.has(userId)) return userCache.get(userId);
    const doc = await db.collection('users').doc(userId).get();
    const data = doc.exists ? doc.data() : {};
    const info = {
      userClass: ((data.userClass ?? data.class ?? '') + '').trim(),
      userGender: ((data.gender ?? '') + '').trim(),
    };
    userCache.set(userId, info);
    return info;
  }

  let updated = 0;
  let skipped = 0;
  let batch = db.batch();
  let inBatch = 0;

  for (const doc of ordersSnap.docs) {
    const order = doc.data();
    const meta = order.metadata || {};

    // Skip orders that already have a class stamped.
    if (meta.userClass && (meta.userClass + '').trim().length > 0) {
      skipped++;
      continue;
    }

    const info = await classForUser(order.userId);
    if (!info || !info.userClass) {
      skipped++;
      continue; // buyer missing or has no class — leave as-is
    }

    if (DRY_RUN) {
      updated++;
      continue;
    }

    batch.update(doc.ref, {
      'metadata.userClass': info.userClass,
      'metadata.userGender': info.userGender,
    });
    inBatch++;
    updated++;
    if (inBatch >= 400) {
      await batch.commit();
      console.log(`  committed ${updated}`);
      batch = db.batch();
      inBatch = 0;
    }
  }

  if (!DRY_RUN && inBatch > 0) {
    await batch.commit();
  }

  console.log(
    `\n${DRY_RUN ? '[DRY RUN] Would update' : 'Updated'} ${updated} orders; skipped ${skipped} (already stamped, or buyer/class missing).`
  );
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Failed:', err);
    process.exit(1);
  });
