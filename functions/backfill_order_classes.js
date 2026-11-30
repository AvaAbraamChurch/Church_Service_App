/**
 * Idempotent backfill: make every order's `metadata.userClass` /
 * `metadata.userGender` equal the buyer's CURRENT canonical family (trimmed
 * class, 'M'/'F'), so servants only see (and the rules only allow them to
 * touch) their own family's orders. Same semantics as
 * `FamilyRestampService`: orders follow the buyer's current family.
 *
 * Existing stamps are rewritten when either field differs from canonical
 * (raw 'male' / 'ذكر', untrimmed class, stale family). Buyers that are
 * deleted or have no class: an existing stamp is cleaned in place (class
 * trimmed, gender canonicalised) and the orders are reported.
 *
 * PREREQUISITE: `node functions/backfill_family_stamps.js --users` must have
 * run first (normalised users docs). Safe to re-run (e.g. after the app
 * release, to catch orders written by old builds).
 *
 * Run from the repo root:
 *   node functions/backfill_order_classes.js
 * Preview only:
 *   node functions/backfill_order_classes.js --dry-run
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');
const { planOrderUpdates } = require('./lib/family_stamp');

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

  const usersSnap = await db.collection('users').get();
  const usersById = new Map(usersSnap.docs.map((d) => [d.id, d.data()]));
  console.log(`Loaded ${usersById.size} users.`);

  const docs = ordersSnap.docs.map((d) => ({ id: d.id, data: d.data() }));
  const plan = planOrderUpdates(docs, usersById);
  const writes = [...plan.updates, ...plan.cleanups];

  let batch = db.batch();
  let inBatch = 0;
  let written = 0;
  for (const w of writes) {
    if (!DRY_RUN) {
      batch.update(db.collection('orders').doc(w.id), {
        'metadata.userClass': w.userClass,
        'metadata.userGender': w.userGender,
      });
      inBatch++;
      if (inBatch >= 400) {
        await batch.commit();
        written += inBatch;
        console.log(`  committed ${written}`);
        batch = db.batch();
        inBatch = 0;
      }
    }
  }
  if (!DRY_RUN && inBatch > 0) {
    await batch.commit();
    written += inBatch;
  }

  console.log(
    `\n${DRY_RUN ? '[DRY RUN] Would update' : 'Updated'} ${DRY_RUN ? writes.length : written} orders ` +
      `(${plan.updates.length} restamped, ${plan.cleanups.length} cleaned in place); ` +
      `${plan.alreadyOk} already canonical.`
  );
  console.log(`Orphan buyers: ${plan.orphans}; buyers without class: ${plan.noClass}.`);
  if (plan.unstampedIds.length) {
    console.log(`Orders with NO usable stamp (hidden from servants): ${plan.unstampedIds.length}`);
    console.log(plan.unstampedIds.join('\n'));
  }
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Failed:', err);
    process.exit(1);
  });
