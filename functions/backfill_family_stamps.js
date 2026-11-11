/**
 * Backfill: stamp legacy `attendance` / `pointsTransactions` / `visits` docs
 * with the owning child's family (`userClass` + `userGender`), and optionally
 * normalize `users.userClass` / `users.gender` to canonical values.
 *
 * New app code already stamps new docs; run this again later to catch docs
 * written by old app builds. Idempotent.
 *
 * Rollout order: run `--users` FIRST (Firestore rules compare stamps to the
 * servant's raw users.userClass / users.gender), then the collections.
 *
 * Run from the repo root:
 *   node functions/backfill_family_stamps.js --users            (users pass only)
 *   node functions/backfill_family_stamps.js                    (all 3 collections)
 *   node functions/backfill_family_stamps.js --collection=visits
 * Preview only: add --dry-run
 *
 * `--users` and `--collection=` are mutually exclusive.
 */

const fs = require('fs');
const path = require('path');
const admin = require('firebase-admin');
const { planUpdates, planUserNormalization } = require('./lib/family_stamp');

const DRY_RUN = process.argv.includes('--dry-run');
const USERS_ONLY = process.argv.includes('--users');
const COLLECTION_ARG = process.argv.find((a) => a.startsWith('--collection='));

// collection -> field holding the owning child's uid
const OWNER_FIELDS = { attendance: 'userId', pointsTransactions: 'userId', visits: 'childId' };
const BATCH_SIZE = 400;
const PAGE_SIZE = 1000;
const ORPHANS_FILE = path.join(__dirname, 'backfill_family_stamps.orphans.json');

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

function parseArgs() {
  if (USERS_ONLY && COLLECTION_ARG) {
    throw new Error('--users and --collection= are mutually exclusive');
  }
  if (USERS_ONLY) return { users: true, collections: [] };
  if (COLLECTION_ARG) {
    const name = COLLECTION_ARG.slice('--collection='.length);
    if (!OWNER_FIELDS[name]) {
      throw new Error(`Unknown collection "${name}". Use one of: ${Object.keys(OWNER_FIELDS).join(', ')}`);
    }
    return { users: false, collections: [name] };
  }
  return { users: false, collections: Object.keys(OWNER_FIELDS) };
}

async function commitInBatches(db, writes) {
  let batch = db.batch();
  let n = 0;
  for (const { ref, data } of writes) {
    batch.update(ref, data);
    if (++n >= BATCH_SIZE) {
      await batch.commit();
      batch = db.batch();
      n = 0;
    }
  }
  if (n > 0) await batch.commit();
}

async function loadAllUsers(db) {
  const snap = await db.collection('users').get();
  const map = new Map();
  for (const d of snap.docs) map.set(d.id, d.data());
  console.log(`Loaded ${map.size} users.`);
  return map;
}

async function runUsersPass(db, usersById) {
  const { updates, unparseableGender } = planUserNormalization(usersById);
  const writes = updates.map((u) => {
    const data = {};
    if (u.userClass) data.userClass = u.userClass; // legacy `class` is never deleted
    if (u.gender) data.gender = u.gender;
    return { ref: db.collection('users').doc(u.id), data };
  });
  if (!DRY_RUN) await commitInBatches(db, writes);
  console.log(
    `users: ${DRY_RUN ? 'would update' : 'updated'} ${updates.length}; ` +
      `unparseable gender (report only) ${unparseableGender.length}`
  );
  return unparseableGender;
}

async function runCollection(db, name, usersById) {
  const ownerField = OWNER_FIELDS[name];
  const totals = { updated: 0, alreadyOk: 0, orphans: 0, noClass: 0 };
  const orphanIds = [];
  let last = null;
  for (;;) {
    let q = db.collection(name).orderBy('__name__').limit(PAGE_SIZE);
    if (last) q = q.startAfter(last);
    const snap = await q.get();
    if (snap.empty) break;
    const plan = planUpdates(
      snap.docs.map((d) => ({ id: d.id, data: d.data() })),
      usersById,
      ownerField
    );
    if (!DRY_RUN) {
      await commitInBatches(
        db,
        plan.updates.map((u) => ({
          ref: db.collection(name).doc(u.id),
          data: { userClass: u.userClass, userGender: u.userGender },
        }))
      );
    }
    totals.updated += plan.updates.length;
    totals.alreadyOk += plan.alreadyOk;
    totals.orphans += plan.orphans;
    totals.noClass += plan.noClass;
    orphanIds.push(...plan.orphanIds);
    last = snap.docs[snap.docs.length - 1];
    if (snap.size < PAGE_SIZE) break;
  }
  console.log(
    `${name}: updated ${totals.updated} / alreadyOk ${totals.alreadyOk} / ` +
      `orphans ${totals.orphans} / noClass ${totals.noClass}`
  );
  return orphanIds;
}

async function main() {
  const opts = parseArgs();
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
  if (DRY_RUN) console.log('[DRY RUN] no writes will be made.');

  const usersById = await loadAllUsers(db);

  if (opts.users) {
    const unparseable = await runUsersPass(db, usersById);
    if (unparseable.length) {
      console.log(`Users with unparseable gender (fix manually): ${unparseable.join(', ')}`);
    }
    return;
  }

  const orphans = {};
  for (const name of opts.collections) {
    orphans[name] = await runCollection(db, name, usersById);
  }
  fs.writeFileSync(ORPHANS_FILE, JSON.stringify(orphans, null, 2) + '\n');
  console.log(`Orphan ids written to ${ORPHANS_FILE}`);
}

main()
  .then(() => process.exit(0))
  .catch((err) => {
    console.error('Failed:', err.message || err);
    process.exit(1);
  });
