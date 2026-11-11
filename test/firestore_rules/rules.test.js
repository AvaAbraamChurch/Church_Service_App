// Firestore security-rules tests for family scoping (attendance,
// pointsTransactions, visits).
//
// Run from the repo root:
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
  getDocs,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  query,
  where,
  writeBatch,
  runTransaction,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-church';
const RULES_PATH = path.resolve(__dirname, '../../firestore.rules');

const USERS = {
  sv1: { userType: 'SV', userClass: 'X', gender: 'M' },
  sv2: { userType: 'SV', userClass: 'Y', gender: 'M' },
  svEmpty: { userType: 'SV', userClass: '', gender: 'M' },
  svStore: { userType: 'SV', userClass: 'X', gender: 'M', storeAdmin: true },
  ss1: { userType: 'SS', userClass: 'X', gender: 'M' },
  pr1: { userType: 'PR', userClass: '', gender: 'M' },
  c1: { userType: 'CH', userClass: 'X', gender: 'M', couponPoints: 10 },
  c2: { userType: 'CH', userClass: 'Y', gender: 'M', couponPoints: 10 },
};

// Collections under test and the field naming the owner child.
const COLLECTIONS = [
  { col: 'attendance', owner: 'userId' },
  { col: 'pointsTransactions', owner: 'userId' },
  { col: 'visits', owner: 'childId' },
];

let testEnv;

function db(uid) {
  return testEnv.authenticatedContext(uid).firestore();
}

async function seed() {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    for (const [uid, data] of Object.entries(USERS)) {
      await setDoc(doc(f, 'users', uid), data);
    }
    await setDoc(doc(f, 'competitions', 'comp1'), {
      isActive: true,
      questions: [{ q: 1 }, { q: 2 }],
    });
    for (const { col, owner } of COLLECTIONS) {
      await setDoc(doc(f, col, 'c1doc'), {
        [owner]: 'c1',
        userClass: 'X',
        userGender: 'M',
        note: 'c1',
      });
      await setDoc(doc(f, col, 'c2doc'), {
        [owner]: 'c2',
        userClass: 'Y',
        userGender: 'M',
        note: 'c2',
      });
      // Legacy doc written before stamping existed.
      await setDoc(doc(f, col, 'c1legacy'), { [owner]: 'c1', note: 'legacy' });
    }
    // An already-awarded bible reward for another family's child.
    await setDoc(doc(f, 'pointsTransactions', 'bibleSession_s1_c2'), {
      userId: 'c2',
      userClass: 'Y',
      userGender: 'M',
      points: 5,
      type: 'ADDITION',
      sessionId: 's1',
    });
  });
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { rules: fs.readFileSync(RULES_PATH, 'utf8') },
  });
});

after(async () => {
  if (testEnv) await testEnv.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await seed();
});

for (const { col, owner } of COLLECTIONS) {
  describe(`${col} (owner field ${owner})`, () => {
    it(`servant reads own-family ${col} query`, async () => {
      const q = query(
        collection(db('sv1'), col),
        where('userClass', '==', 'X'),
        where('userGender', '==', 'M'),
      );
      await assertSucceeds(getDocs(q));
    });

    it(`servant unfiltered ${col} query denied`, async () => {
      await assertFails(getDocs(collection(db('sv1'), col)));
    });

    it(`servant reads own-family ${col} doc`, async () => {
      await assertSucceeds(getDoc(doc(db('sv1'), col, 'c1doc')));
    });

    it(`servant cannot read other family ${col} doc`, async () => {
      await assertFails(getDoc(doc(db('sv1'), col, 'c2doc')));
    });

    it(`servant cannot read legacy unstamped ${col} doc`, async () => {
      await assertFails(getDoc(doc(db('sv1'), col, 'c1legacy')));
    });

    it(`owner and elevated still read legacy unstamped ${col} doc`, async () => {
      await assertSucceeds(getDoc(doc(db('c1'), col, 'c1legacy')));
      await assertSucceeds(getDoc(doc(db('ss1'), col, 'c1legacy')));
      await assertSucceeds(getDoc(doc(db('pr1'), col, 'c1legacy')));
    });

    it(`servant cannot create stamped for other family (${col})`, async () => {
      const d = db('sv1');
      await assertFails(
        setDoc(doc(d, col, 'new_other'), {
          [owner]: 'c2',
          userClass: 'Y',
          userGender: 'M',
        }),
      );
      await assertSucceeds(
        setDoc(doc(d, col, 'new_own'), {
          [owner]: 'c1',
          userClass: 'X',
          userGender: 'M',
        }),
      );
      await assertFails(setDoc(doc(d, col, 'new_unstamped'), { [owner]: 'c1' }));
    });

    it(`servant cannot restamp a doc into his family (${col})`, async () => {
      await assertFails(
        updateDoc(doc(db('sv1'), col, 'c2doc'), {
          userClass: 'X',
          userGender: 'M',
        }),
      );
    });

    it(`servant cannot move own-family doc out of his family (${col})`, async () => {
      await assertFails(
        updateDoc(doc(db('sv1'), col, 'c1doc'), { userClass: 'Y' }),
      );
      await assertSucceeds(
        updateDoc(doc(db('sv1'), col, 'c1doc'), { note: 'edited' }),
      );
    });

    it(`servant deletes only own-family ${col} docs`, async () => {
      await assertFails(deleteDoc(doc(db('sv1'), col, 'c2doc')));
      await assertSucceeds(deleteDoc(doc(db('sv1'), col, 'c1doc')));
    });

    it(`servant with empty class reads nothing (${col})`, async () => {
      const q = query(
        collection(db('svEmpty'), col),
        where('userClass', '==', ''),
        where('userGender', '==', 'M'),
      );
      await assertFails(getDocs(q));
    });

    it(`child reads own history with family filter (${col})`, async () => {
      const q = query(
        collection(db('c1'), col),
        where(owner, '==', 'c1'),
        where('userClass', '==', 'X'),
        where('userGender', '==', 'M'),
      );
      await assertSucceeds(getDocs(q));
    });

    it(`child cannot read another child's ${col}`, async () => {
      await assertFails(getDoc(doc(db('c1'), col, 'c2doc')));
      await assertFails(
        getDocs(query(collection(db('c1'), col), where(owner, '==', 'c2'))),
      );
    });

    it(`super servant and priest read everything (${col})`, async () => {
      await assertSucceeds(getDocs(collection(db('ss1'), col)));
      await assertSucceeds(getDocs(collection(db('pr1'), col)));
    });

    it(`super servant and priest write any family (${col})`, async () => {
      for (const uid of ['ss1', 'pr1']) {
        const d = db(uid);
        await assertSucceeds(
          setDoc(doc(d, col, `new_${uid}`), {
            [owner]: 'c2',
            userClass: 'Y',
            userGender: 'M',
          }),
        );
        await assertSucceeds(updateDoc(doc(d, col, 'c2doc'), { userClass: 'X' }));
      }
      await assertSucceeds(deleteDoc(doc(db('pr1'), col, 'c2doc')));
    });
  });
}

describe('pointsTransactions special flows', () => {
  it('competition reward create still allowed for child', async () => {
    const d = db('c1');
    const batch = writeBatch(d);
    batch.set(doc(d, 'competitionResults', 'comp1_c1'), {
      userId: 'c1',
      competitionId: 'comp1',
      score: 5,
      awardedPoints: 5,
    });
    batch.set(doc(d, 'pointsTransactions', 'competition_comp1_c1'), {
      userId: 'c1',
      userClass: 'X',
      userGender: 'M',
      competitionId: 'comp1',
      orderId: 'comp1_c1',
      points: 5,
      type: 'ADDITION',
    });
    batch.update(doc(d, 'users', 'c1'), {
      couponPoints: 15,
      lastCompetitionRewardId: 'comp1',
    });
    await assertSucceeds(batch.commit());
    // ...and the child can read the reward back (own history).
    await assertSucceeds(getDoc(doc(d, 'pointsTransactions', 'competition_comp1_c1')));
  });

  it('child cannot create a non-competition points tx', async () => {
    await assertFails(
      setDoc(doc(db('c1'), 'pointsTransactions', 'free_points'), {
        userId: 'c1',
        userClass: 'X',
        userGender: 'M',
        points: 1000,
        type: 'ADDITION',
      }),
    );
  });

  it('servant creates and gets bibleSession reward for other-family child', async () => {
    const d = db('sv1');
    const ref = doc(d, 'pointsTransactions', 'bibleSession_s2_c2');
    // Transactional get of a not-yet-existing doc, then create.
    await assertSucceeds(
      runTransaction(d, async (tx) => {
        const snap = await tx.get(ref);
        if (snap.exists()) throw new Error('should not exist yet');
        tx.set(ref, {
          userId: 'c2',
          userClass: 'Y',
          userGender: 'M',
          points: 5,
          type: 'ADDITION',
          sessionId: 's2',
        });
      }),
    );
    await assertSucceeds(getDoc(ref));
    // An existing reward written by someone else is also gettable.
    await assertSucceeds(getDoc(doc(d, 'pointsTransactions', 'bibleSession_s1_c2')));
  });

  it('servant creates bibleQuiz reward for other-family child', async () => {
    const d = db('sv1');
    const ref = doc(d, 'pointsTransactions', 'bibleQuiz_q1_c2');
    await assertSucceeds(
      runTransaction(d, async (tx) => {
        await tx.get(ref);
        tx.set(ref, {
          userId: 'c2',
          userClass: 'Y',
          userGender: 'M',
          points: 3,
          type: 'ADDITION',
          bibleQuizId: 'q1',
        });
      }),
    );
  });

  it('servant cannot list other-family bible reward tx', async () => {
    const d = db('sv1');
    await assertFails(
      getDocs(query(collection(d, 'pointsTransactions'), where('userId', '==', 'c2'))),
    );
    await assertFails(
      getDocs(query(collection(d, 'pointsTransactions'), where('sessionId', '==', 's1'))),
    );
  });

  it('bible reward id prefix must be at the start of the id', async () => {
    await assertFails(
      setDoc(doc(db('sv1'), 'pointsTransactions', 'x_bibleSession_s3_c2'), {
        userId: 'c2',
        userClass: 'Y',
        userGender: 'M',
        points: 5,
      }),
    );
    await assertFails(
      getDoc(doc(db('sv1'), 'pointsTransactions', 'x_bibleSession_s3_c2')),
    );
  });

  it('child cannot use the bible reward id exception', async () => {
    await assertFails(
      setDoc(doc(db('c1'), 'pointsTransactions', 'bibleSession_s9_c1'), {
        userId: 'c1',
        userClass: 'X',
        userGender: 'M',
        points: 500,
      }),
    );
    await assertFails(getDoc(doc(db('c1'), 'pointsTransactions', 'bibleSession_s1_c2')));
  });

  it('servant cannot update or delete other-family bible reward tx', async () => {
    const ref = doc(db('sv1'), 'pointsTransactions', 'bibleSession_s1_c2');
    await assertFails(updateDoc(ref, { points: 500 }));
    await assertFails(deleteDoc(ref));
  });

  it('store-admin servant creates refund tx for other-family buyer', async () => {
    await assertSucceeds(
      setDoc(doc(db('svStore'), 'pointsTransactions', 'refund1'), {
        userId: 'c2',
        userClass: 'Y',
        userGender: 'M',
        orderId: 'order1',
        points: 20,
        type: 'REFUND',
      }),
    );
  });

  it('non-store-admin servant cannot create orderId tx for other family', async () => {
    await assertFails(
      setDoc(doc(db('sv1'), 'pointsTransactions', 'refund2'), {
        userId: 'c2',
        userClass: 'Y',
        userGender: 'M',
        orderId: 'order1',
        points: 20,
        type: 'REFUND',
      }),
    );
  });
});
