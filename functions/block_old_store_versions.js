/**
 * One-shot data-contract break: hide the store from OLD app builds that
 * predate class-based gating, WITHOUT any in-app version check.
 *
 * Why this works:
 *   Old (shipped, pre-gate) builds load the store with
 *   `watchProductsByUserGender`, which shows a product only when its
 *   `userGender` is null, 'ALL', 'M', or 'F'. New builds ignore `userGender`
 *   entirely and filter by `classIds`. So if we set every product's
 *   `userGender` to a sentinel that is none of {null,'ALL','M','F'}, old
 *   builds match ZERO products (empty store) while new builds are unaffected.
 *
 * This sets `userGender` = 'CLASS_ONLY' on every product. Keep that value in
 * sync with the create-product path in admin_dashboard.dart.
 *
 * Run from the repo root:
 *   node functions/block_old_store_versions.js
 * Preview only:
 *   node functions/block_old_store_versions.js --dry-run
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const SENTINEL = 'CLASS_ONLY';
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

  const snap = await db.collection('products').get();
  console.log(`Found ${snap.size} products.`);

  if (DRY_RUN) {
    console.log(`[DRY RUN] Would set userGender = '${SENTINEL}' on all of them.`);
    return;
  }

  const nowIso = new Date().toISOString();
  const docs = snap.docs;
  let updated = 0;
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    for (const doc of docs.slice(i, i + 400)) {
      batch.update(doc.ref, { userGender: SENTINEL, updatedAt: nowIso });
      updated++;
    }
    await batch.commit();
    console.log(`  committed ${Math.min(i + 400, docs.length)}/${docs.length}`);
  }

  console.log(`\nDone. Set userGender='${SENTINEL}' on ${updated} products.`);
  console.log('Old (pre-gate) builds will now show an empty store; new builds are unaffected.');
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Failed:', err);
    process.exit(1);
  });
