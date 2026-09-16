/**
 * One-shot backfill: make EVERY product in Firestore available to EVERY class.
 *
 * The store shows a product to a child only when the product's `classIds`
 * array contains that child's class name (server-side
 * `where('classIds', arrayContains: className)`), so "available to all
 * classes" means each product's `classIds` must list every class name.
 *
 * This script:
 *   1. Reads Firebase service-account creds from ../.env.supabase
 *   2. Collects every class name from the `classes` collection
 *   3. Overwrites every product's `classIds` with that full list
 *
 * It is idempotent — re-running just sets the same value again.
 *
 * Run from the repo root:
 *   node functions/backfill_products_all_classes.js
 * Add --dry-run to preview without writing:
 *   node functions/backfill_products_all_classes.js --dry-run
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const DRY_RUN = process.argv.includes('--dry-run');

// ---- Parse ../.env.supabase (simple KEY=VALUE, private key is quoted) ----
function loadEnv(file) {
  const out = {};
  const raw = fs.readFileSync(file, 'utf8');
  for (const line of raw.split('\n')) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq === -1) continue;
    const key = trimmed.slice(0, eq).trim();
    let val = trimmed.slice(eq + 1).trim();
    if (val.startsWith('"') && val.endsWith('"')) {
      val = val.slice(1, -1);
    }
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

  // 1. Collect every class name.
  const classesSnap = await db.collection('classes').get();
  const classNames = [
    ...new Set(
      classesSnap.docs
        .map((d) => (d.data().name || '').toString().trim())
        .filter((n) => n.length > 0)
    ),
  ];

  if (classNames.length === 0) {
    throw new Error(
      'No class names found in the `classes` collection — aborting so products are not left empty.'
    );
  }

  console.log(`Found ${classNames.length} classes:`);
  console.log('  ' + classNames.join(', '));

  // 2. Read all products.
  const productsSnap = await db.collection('products').get();
  console.log(`Found ${productsSnap.size} products to update.`);

  if (DRY_RUN) {
    console.log('\n[DRY RUN] No writes performed. Re-run without --dry-run to apply.');
    return;
  }

  // 3. Batch-update classIds on every product (max 400 writes per batch).
  const nowIso = new Date().toISOString();
  const docs = productsSnap.docs;
  let updated = 0;
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    for (const doc of docs.slice(i, i + 400)) {
      batch.update(doc.ref, { classIds: classNames, updatedAt: nowIso });
      updated++;
    }
    await batch.commit();
    console.log(`  committed ${Math.min(i + 400, docs.length)}/${docs.length}`);
  }

  console.log(`\nDone. Updated ${updated} products to be available for all ${classNames.length} classes.`);
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Backfill failed:', err);
    process.exit(1);
  });
