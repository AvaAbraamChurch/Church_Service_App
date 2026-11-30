// Firestore rules tests for «نجم الميلاد» (nogm*). Run together with
// rules.test.js — see package.json — inside the Firestore emulator:
//   firebase emulators:exec --only firestore --project demo-church \
//     "npm --prefix test/firestore_rules test"
const fs = require('fs');
const path = require('path');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  writeBatch,
  runTransaction,
  collection,
  query,
  where,
  getDocs,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-church';
const RULES_PATH = path.resolve(__dirname, '../../firestore.rules');

const USERS = {
  sv1: { userType: 'SV', userClass: 'X', gender: 'M' },
  ss1: { userType: 'SS', userClass: 'X', gender: 'M' },
  pr1: { userType: 'PR', userClass: '', gender: 'M' },
  c1: { userType: 'CH', userClass: 'X', gender: 'M', couponPoints: 10 },
  c2: { userType: 'CH', userClass: 'Y', gender: 'M', couponPoints: 10 },
};

const stamp = (uid, cls) => ({ userId: uid, userClass: cls, userGender: 'M' });

describe('nogm rules', () => {
  let env;
  const db = (uid) => env.authenticatedContext(uid).firestore();

  async function setEid(enabled) {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'nogmSeasons', '2026'), {
        isActive: true,
        starTarget: 100,
        eidAttendanceEnabled: enabled,
      });
    });
  }

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: { rules: fs.readFileSync(RULES_PATH, 'utf8') },
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore();
      for (const [uid, data] of Object.entries(USERS)) {
        await setDoc(doc(f, 'users', uid), data);
      }
      await setDoc(doc(f, 'nogmSeasons', '2026'), {
        isActive: true,
        starTarget: 100,
        eidAttendanceEnabled: false,
      });
      await setDoc(doc(f, 'nogmNights', 'n1'), { seasonId: '2026', kind: 'night', title: 'ليلة' });
      await setDoc(doc(f, 'nogmNights', 'eid1'), { seasonId: '2026', kind: 'eid', title: 'العيد' });
      await setDoc(doc(f, 'nogmProgress', '2026_c2'), { seasonId: '2026', ...stamp('c2', 'Y'), starPoints: 5 });
      await setDoc(doc(f, 'nogmQuizzes', 'q1'), { seasonId: '2026', title: 'Q' });
      await setDoc(doc(f, 'nogmQuizzes', 'q1', 'private', 'key'), { answers: ['0'] });
    });
  });

  describe('class leaderboard query', () => {
    const progress = (uid) => collection(db(uid), 'nogmProgress');

    it('a servant lists only their own family (X/M)', async () => {
      await assertSucceeds(getDocs(query(progress('sv1'),
        where('seasonId', '==', '2026'), where('userClass', '==', 'X'), where('userGender', '==', 'M'))));
    });

    it('a servant cannot list another family', async () => {
      await assertFails(getDocs(query(progress('sv1'),
        where('seasonId', '==', '2026'), where('userClass', '==', 'Y'), where('userGender', '==', 'M'))));
    });

    it('a servant cannot list the whole season unfiltered', async () => {
      await assertFails(getDocs(query(progress('sv1'), where('seasonId', '==', '2026'))));
    });

    it('a priest lists the whole season', async () => {
      await assertSucceeds(getDocs(query(progress('pr1'), where('seasonId', '==', '2026'))));
    });

    it('a child cannot list the season', async () => {
      await assertFails(getDocs(query(progress('c1'), where('seasonId', '==', '2026'))));
    });
  });

  describe('children', () => {
    it('reads own missing progress doc (no permission error)', async () => {
      await assertSucceeds(getDoc(doc(db('c1'), 'nogmProgress', '2026_c1')));
    });

    it('cannot read another child\'s progress', async () => {
      await assertFails(getDoc(doc(db('c1'), 'nogmProgress', '2026_c2')));
    });

    it('cannot write progress, events or badges for themselves', async () => {
      const d = db('c1');
      await assertFails(setDoc(doc(d, 'nogmProgress', '2026_c1'), { seasonId: '2026', ...stamp('c1', 'X'), starPoints: 999 }));
      await assertFails(setDoc(doc(d, 'nogmEvents', '2026_hymn_h1_c1'), { seasonId: '2026', type: 'hymn', ...stamp('c1', 'X') }));
      await assertFails(setDoc(doc(d, 'users', 'c1', 'badges', 'nogm_2026'), { seasonId: '2026', ...stamp('c1', 'X') }));
    });

    it('reads own badges', async () => {
      await env.withSecurityRulesDisabled(async (ctx) => {
        await setDoc(doc(ctx.firestore(), 'users', 'c1', 'badges', 'nogm_2026'), { seasonId: '2026', ...stamp('c1', 'X') });
      });
      await assertSucceeds(getDoc(doc(db('c1'), 'users', 'c1', 'badges', 'nogm_2026')));
    });

    it('cannot read quiz answer key; cannot write attempts', async () => {
      await assertSucceeds(getDoc(doc(db('c1'), 'nogmQuizzes', 'q1')));
      await assertFails(getDoc(doc(db('c1'), 'nogmQuizzes', 'q1', 'private', 'key')));
      await assertFails(setDoc(doc(db('c1'), 'nogmQuizzes', 'q1', 'attempts', 'c1'), { startedAt: 1 }));
      await assertFails(setDoc(doc(db('pr1'), 'nogmQuizzes', 'q1', 'attempts', 'c1'), { startedAt: 1 }));
    });
  });

  describe('servants', () => {
    it('family servant records stamped progress + event for own-family child', async () => {
      const d = db('sv1');
      const batch = writeBatch(d);
      batch.set(doc(d, 'nogmProgress', '2026_c1'), { seasonId: '2026', ...stamp('c1', 'X'), starPoints: 10 });
      batch.set(doc(d, 'nogmEvents', '2026_hymn_h1_c1'), { seasonId: '2026', type: 'hymn', ...stamp('c1', 'X') });
      await assertSucceeds(batch.commit());
    });

    it('transaction can read a missing progress doc then create it', async () => {
      const d = db('sv1');
      const ref = doc(d, 'nogmProgress', '2026_c1');
      await assertSucceeds(
        runTransaction(d, async (tx) => {
          const s = await tx.get(ref);
          if (s.exists()) throw new Error('should not exist');
          tx.set(ref, { seasonId: '2026', ...stamp('c1', 'X'), starPoints: 1 });
        }),
      );
    });

    it('two concurrent recordings of the same event count once (real transactions)', async () => {
      const d = db('sv1');
      const evRef = doc(d, 'nogmEvents', '2026_hymn_h1_c1');
      const pRef = doc(d, 'nogmProgress', '2026_c1');
      const record = () =>
        runTransaction(d, async (tx) => {
          const ev = await tx.get(evRef);
          if (ev.exists()) return false;
          const p = await tx.get(pRef);
          const stars = p.exists() ? p.data().starPoints : 0;
          tx.set(evRef, { seasonId: '2026', type: 'hymn', itemId: 'h1', ...stamp('c1', 'X'), stars: 4 });
          tx.set(pRef, { seasonId: '2026', ...stamp('c1', 'X'), starPoints: stars + 4 });
          return true;
        });
      const results = await Promise.all([record(), record(), record()]);
      if (results.filter((r) => r).length !== 1) {
        throw new Error('expected exactly one winner, got ' + JSON.stringify(results));
      }
      let points;
      await env.withSecurityRulesDisabled(async (ctx) => {
        points = (await getDoc(doc(ctx.firestore(), 'nogmProgress', '2026_c1'))).data().starPoints;
      });
      if (points !== 4) throw new Error('double counted: ' + points);
    });

    it('cannot write for another family\'s child', async () => {
      await assertFails(setDoc(doc(db('sv1'), 'nogmProgress', '2026_c2'), { seasonId: '2026', ...stamp('c2', 'Y'), starPoints: 1 }));
      await assertFails(setDoc(doc(db('sv1'), 'nogmEvents', '2026_hymn_h1_c2'), { seasonId: '2026', type: 'hymn', ...stamp('c2', 'Y') }));
    });

    it('cannot write an unstamped doc', async () => {
      await assertFails(setDoc(doc(db('sv1'), 'nogmProgress', '2026_c1'), { seasonId: '2026', userId: 'c1', starPoints: 1 }));
    });

    it('super servant and priest write for any family', async () => {
      for (const uid of ['ss1', 'pr1']) {
        await assertSucceeds(setDoc(doc(db(uid), 'nogmProgress', `2026_c2`), { seasonId: '2026', ...stamp('c2', 'Y'), starPoints: 1 }));
      }
    });

    it('can create a badge for an own-family child, not read others\' as child', async () => {
      await assertSucceeds(setDoc(doc(db('sv1'), 'users', 'c1', 'badges', 'nogm_2026'), { seasonId: '2026', ...stamp('c1', 'X') }));
      await assertFails(setDoc(doc(db('sv1'), 'users', 'c2', 'badges', 'nogm_2026'), { seasonId: '2026', ...stamp('c2', 'Y') }));
    });
  });

  describe('Eid attendance', () => {
    it('eid event create fails while disabled and succeeds when enabled', async () => {
      const ev = { seasonId: '2026', type: 'eid', ...stamp('c1', 'X') };
      await assertFails(setDoc(doc(db('sv1'), 'nogmEvents', '2026_eid_eid1_c1'), ev));
      await setEid(true);
      await assertSucceeds(setDoc(doc(db('sv1'), 'nogmEvents', '2026_eid_eid1_c1'), ev));
    });

    it('night lists are provable only with a kind filter while eid is disabled', async () => {
      const nights = collection(db('c1'), 'nogmNights');
      await assertFails(getDocs(query(nights, where('seasonId', '==', '2026'))));
      await assertSucceeds(getDocs(query(nights, where('seasonId', '==', '2026'), where('kind', '==', 'night'))));
      await setEid(true);
      await assertSucceeds(getDocs(query(collection(db('sv1'), 'nogmNights'), where('seasonId', '==', '2026'))));
    });

    it('eid night hidden from child/servant until enabled; admin always sees it', async () => {
      await assertFails(getDoc(doc(db('c1'), 'nogmNights', 'eid1')));
      await assertFails(getDoc(doc(db('sv1'), 'nogmNights', 'eid1')));
      await assertSucceeds(getDoc(doc(db('pr1'), 'nogmNights', 'eid1')));
      await assertSucceeds(getDoc(doc(db('c1'), 'nogmNights', 'n1')));
      await setEid(true);
      await assertSucceeds(getDoc(doc(db('c1'), 'nogmNights', 'eid1')));
    });
  });

  describe('seasons and items', () => {
    it('only admin writes seasons; servant cannot flip the eid switch', async () => {
      await assertSucceeds(updateDoc(doc(db('pr1'), 'nogmSeasons', '2026'), { eidAttendanceEnabled: true }));
      await assertFails(updateDoc(doc(db('sv1'), 'nogmSeasons', '2026'), { eidAttendanceEnabled: true }));
      await assertFails(updateDoc(doc(db('ss1'), 'nogmSeasons', '2026'), { eidAttendanceEnabled: true }));
      await assertSucceeds(getDoc(doc(db('c1'), 'nogmSeasons', '2026')));
    });

    it('only admin writes hymns and nights', async () => {
      await assertSucceeds(setDoc(doc(db('pr1'), 'nogmHymns', 'h1'), { seasonId: '2026', kind: 'hymn', title: 'لحن' }));
      await assertFails(setDoc(doc(db('sv1'), 'nogmHymns', 'h2'), { seasonId: '2026', kind: 'hymn', title: 'لحن' }));
    });

    it('elevated staff manage quizzes; servants do not', async () => {
      await assertSucceeds(setDoc(doc(db('ss1'), 'nogmQuizzes', 'q2'), { seasonId: '2026', title: 'Q2' }));
      await assertSucceeds(getDoc(doc(db('ss1'), 'nogmQuizzes', 'q1', 'private', 'key')));
      await assertFails(setDoc(doc(db('sv1'), 'nogmQuizzes', 'q3'), { seasonId: '2026', title: 'Q3' }));
      await assertFails(getDoc(doc(db('sv1'), 'nogmQuizzes', 'q1', 'private', 'key')));
    });
  });

  describe('payout', () => {
    it('priest credits a child via nogm_ tx and couponPoints; child cannot', async () => {
      const d = db('pr1');
      const batch = writeBatch(d);
      batch.set(doc(d, 'pointsTransactions', 'nogm_2026_c1'), {
        ...stamp('c1', 'X'), points: 20, type: 'ADDITION',
      });
      batch.update(doc(d, 'users', 'c1'), { couponPoints: 30 });
      await assertSucceeds(batch.commit());
      await assertFails(updateDoc(doc(db('c1'), 'users', 'c1'), { couponPoints: 9999 }));
      await assertFails(setDoc(doc(db('c1'), 'pointsTransactions', 'nogm_2026_c1x'), {
        ...stamp('c1', 'X'), points: 20, type: 'ADDITION',
      }));
    });

    it('priest can update progress flags (couponsPaid)', async () => {
      await assertSucceeds(updateDoc(doc(db('pr1'), 'nogmProgress', '2026_c2'), { couponsPaid: true }));
    });
  });
});
