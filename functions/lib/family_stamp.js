/**
 * Canonical "family" stamp (class + gender) logic for the backfill script.
 * Mirrors Dart `FamilyScope.fromUserData` and
 * supabase/functions/submit-bible-quiz/family.ts -- keep all three in sync.
 */

const MALE = new Set(['m', 'male', 'ذكر']);
const FEMALE = new Set(['f', 'female', 'أنثى']);

/** 'M' / 'F' from a code, English or Arabic word; '' when unrecognised. */
function canonicalGender(raw) {
  if (raw === null || raw === undefined) return '';
  const v = String(raw).trim().toLowerCase();
  if (MALE.has(v)) return 'M';
  if (FEMALE.has(v)) return 'F';
  return '';
}

function canonicalClass(user) {
  const u = user || {};
  return String(u.userClass ?? u.class ?? '').trim();
}

/** {userClass, userGender} for a raw users doc; null when the class is empty. */
function stampFromUser(userData) {
  const userClass = canonicalClass(userData);
  if (!userClass) return null;
  return { userClass, userGender: canonicalGender((userData || {}).gender) };
}

function lookup(usersById, id) {
  if (id === null || id === undefined || id === '') return undefined;
  return usersById instanceof Map ? usersById.get(id) : usersById[id];
}

/**
 * docs: [{id, data}]; ownerField: 'userId' | 'childId'.
 * Counts are numbers; orphanIds / noClassIds list the doc ids.
 */
function planUpdates(docs, usersById, ownerField) {
  const updates = [];
  const orphanIds = [];
  const noClassIds = [];
  let alreadyOk = 0;
  for (const { id, data } of docs) {
    const user = lookup(usersById, (data || {})[ownerField]);
    if (user === undefined || user === null) {
      orphanIds.push(id);
      continue;
    }
    const stamp = stampFromUser(user);
    if (!stamp) {
      noClassIds.push(id);
      continue;
    }
    if (data.userClass === stamp.userClass && data.userGender === stamp.userGender) {
      alreadyOk++;
    } else {
      updates.push({ id, userClass: stamp.userClass, userGender: stamp.userGender });
    }
  }
  return {
    updates,
    alreadyOk,
    orphans: orphanIds.length,
    orphanIds,
    noClass: noClassIds.length,
    noClassIds,
  };
}

/**
 * Orders: docs [{id, data}] where data.userId is the buyer and the stamp lives
 * in data.metadata.{userClass,userGender}. Orders follow the buyer's CURRENT
 * canonical family (same semantics as planUpdates / FamilyRestampService).
 * - buyer with a class: rewritten whenever either stamp field !== canonical.
 * - orphan / classless buyer: any existing stamp is cleaned in place (class
 *   trimmed, gender canonicalised) and listed in `cleanups`; the order is
 *   still reported in orphanIds / noClassIds, and in unstampedIds when it has
 *   no usable stamp at all.
 * updates/cleanups items: {id, userClass, userGender}.
 */
function planOrderUpdates(docs, usersById) {
  const asStampDocs = (docs || []).map(({ id, data }) => {
    const d = data || {};
    const meta = d.metadata || {};
    return {
      id,
      data: { userId: d.userId, userClass: meta.userClass, userGender: meta.userGender },
    };
  });
  const plan = planUpdates(asStampDocs, usersById, 'userId');
  const byId = new Map(asStampDocs.map((d) => [d.id, d.data]));
  const cleanups = [];
  const unstampedIds = [];
  for (const id of [...plan.orphanIds, ...plan.noClassIds]) {
    const cur = byId.get(id);
    const userClass = String(cur.userClass ?? '').trim();
    if (!userClass) {
      unstampedIds.push(id);
      continue;
    }
    const userGender = canonicalGender(cur.userGender);
    if (cur.userClass !== userClass || cur.userGender !== userGender) {
      cleanups.push({ id, userClass, userGender });
    }
  }
  return { ...plan, cleanups, unstampedIds };
}

/**
 * Users whose stored userClass / gender differ from canonical.
 * -> {updates: [{id, userClass, gender}], unparseableGender: [id]}
 * Updates carry the canonical values; a value is null when there is nothing
 * canonical to write (class empty / gender unparseable). Users with an
 * unparseable (or missing) gender are listed for reporting only.
 */
function planUserNormalization(usersById) {
  const entries = usersById instanceof Map ? [...usersById.entries()] : Object.entries(usersById);
  const updates = [];
  const unparseableGender = [];
  for (const [id, user] of entries) {
    const u = user || {};
    const cls = canonicalClass(u);
    const gender = canonicalGender(u.gender);
    // Unparseable (or absent) gender: report, never write.
    if (!gender) unparseableGender.push(id);
    const classDiffers = cls !== '' && u.userClass !== cls;
    const genderDiffers = gender !== '' && u.gender !== gender;
    if (classDiffers || genderDiffers) {
      updates.push({
        id,
        userClass: cls || null,
        gender: gender || null,
      });
    }
  }
  return { updates, unparseableGender };
}

module.exports = {
  canonicalGender,
  stampFromUser,
  planUpdates,
  planOrderUpdates,
  planUserNormalization,
};
