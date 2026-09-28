/**
 * One-shot: cap every child's `couponPoints` below 3000.
 *
 * Any user with userType == 'CH' (child) whose couponPoints is 3000 or more
 * is set to 2999, so no child exceeds the limit. Other user types and
 * children already under 3000 are left untouched.
 *
 * Run from the repo root:
 *   node functions/cap_children_coupon_points.js --dry-run   (preview only)
 *   node functions/cap_children_coupon_points.js             (apply)
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');

const DRY_RUN = process.argv.includes('--dry-run');
const CHILD_CODE = 'CH';
const MAX_POINTS = 2999; // highest value allowed (strictly below 3000)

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

  const snap = await db
    .collection('users')
    .where('userType', '==', CHILD_CODE)
    .get();
  console.log(`Found ${snap.size} children (userType == '${CHILD_CODE}').`);

  let updated = 0;
  let skipped = 0;
  let batch = db.batch();
  let inBatch = 0;

  for (const doc of snap.docs) {
    const data = doc.data();
    const raw = data.couponPoints;
    const points = typeof raw === 'number' ? raw : Number(raw);

    if (!Number.isFinite(points) || points <= MAX_POINTS) {
      skipped++;
      continue;
    }

    console.log(
      `  ${DRY_RUN ? '[would cap]' : '[cap]'} ${doc.id} (${data.fullName || ''}): ${points} -> ${MAX_POINTS}`
    );

    if (DRY_RUN) {
      updated++;
      continue;
    }

    batch.update(doc.ref, {
      couponPoints: MAX_POINTS,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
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
    `\n${DRY_RUN ? '[DRY RUN] Would cap' : 'Capped'} ${updated} children; skipped ${skipped} (already below ${MAX_POINTS + 1} or no valid points).`
  );
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Failed:', err);
    process.exit(1);
  });
