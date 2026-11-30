// Firestore security-rules tests for family scoping (attendance,
// pointsTransactions, visits).
//
// Run from the repo root:
//   firebase emulators:exec --only firestore --project demo-church \
//     "npm --prefix test/firestore_rules test"
const fs = require('fs');
const path = require('path');
const assert = require('assert');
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
  deleteField,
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
  ssStore: { userType: 'SS', userClass: 'X', gender: 'M', storeAdmin: true },
  pr1: { userType: 'PR', userClass: '', gender: 'M' },
  c1: { userType: 'CH', userClass: 'X', gender: 'M', couponPoints: 10 },
  c2: { userType: 'CH', userClass: 'Y', gender: 'M', couponPoints: 10 },
  // A child flagged storeAdmin (not church staff).
  chStore: { userType: 'CH', userClass: 'Y', gender: 'M', storeAdmin: true },
  // A servant promoted to admin via the isAdmin flag.
  svAdmin: { userType: 'SV', userClass: 'X', gender: 'M', isAdmin: true },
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

  it('store servant cannot create refund tx for other-family buyer', async () => {
    await assertFails(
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

// Full profile doc as written by createUser / approveRegistrationRequest, so
// the self-service branch (canSelfUpdateUser) can evaluate every field.
function fullUser(overrides) {
  return {
    email: 'u@example.com',
    fullName: 'U',
    username: 'u',
    createdAt: 1,
    couponPoints: 0,
    isActive: true,
    isAdmin: false,
    storeAdmin: false,
    storeAdminClasses: [],
    curriculumClasses: [],
    serviceType: '',
    firstLogin: false,
    ...overrides,
  };
}

describe('users update: roles and family fields', () => {
  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore();
      // Servant with a complete profile, past first login.
      await setDoc(doc(f, 'users', 'svFull'),
        fullUser({ userType: 'SV', userClass: 'X', gender: 'M' }));
      // Servant on first login (profile completion pending).
      await setDoc(doc(f, 'users', 'svNew'),
        fullUser({ userType: 'SV', userClass: '', gender: 'M', firstLogin: true }));
      // Child on first login (profile completion pending).
      await setDoc(doc(f, 'users', 'chNew'),
        fullUser({ userType: 'CH', userClass: '', gender: 'M', firstLogin: true }));
      // Child with a complete profile, past first login.
      await setDoc(doc(f, 'users', 'chFull'),
        fullUser({ userType: 'CH', userClass: 'X', gender: 'M' }));
    });
  });

  it('servant cannot change own userType', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { userType: 'PR' }));
    await assertFails(updateDoc(doc(db('svFull'), 'users', 'svFull'), { userType: 'SS' }));
  });

  it('servant cannot set own isAdmin', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { isAdmin: true }));
  });

  it('servant cannot set own storeAdmin', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { storeAdmin: true }));
  });

  it('servant cannot change own userClass or gender', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { userClass: 'Y' }));
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { gender: 'F' }));
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { class: 'Y' }));
  });

  it('servant cannot change a child\'s userClass', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'c1'), { userClass: 'Y' }));
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'c1'), { gender: 'F' }));
  });

  it('servant can still update a child\'s couponPoints', async () => {
    await assertSucceeds(updateDoc(doc(db('sv1'), 'users', 'c1'), { couponPoints: 20 }));
  });

  it('super servant cannot grant isAdmin', async () => {
    await assertFails(updateDoc(doc(db('ss1'), 'users', 'sv1'), { isAdmin: true }));
    await assertFails(updateDoc(doc(db('ss1'), 'users', 'ss1'), { isAdmin: true }));
    await assertFails(updateDoc(doc(db('ss1'), 'users', 'sv1'), { userType: 'PR' }));
  });

  it('priest can change userClass and userType', async () => {
    await assertSucceeds(
      updateDoc(doc(db('pr1'), 'users', 'c1'), { userClass: 'Y', userType: 'SV' }),
    );
    await assertSucceeds(
      updateDoc(doc(db('pr1'), 'users', 'sv1'), { isAdmin: true, storeAdmin: true }),
    );
  });

  it('isAdmin-flag servant can change roles and family fields', async () => {
    await assertSucceeds(
      updateDoc(doc(db('svAdmin'), 'users', 'sv2'), {
        storeAdmin: true,
        storeAdminClasses: ['Y'],
        curriculumClasses: ['Y'],
        userClass: 'X',
        isActive: false,
      }),
    );
  });

  it('non-staff store admin cannot create orderId tx', async () => {
    await assertFails(
      setDoc(doc(db('chStore'), 'pointsTransactions', 'refund3'), {
        userId: 'c2',
        userClass: 'Y',
        userGender: 'M',
        orderId: 'order1',
        points: 20,
        type: 'REFUND',
      }),
    );
  });

  it('servant cannot deactivate a user or grant class scopes', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'c1'), { isActive: false }));
    await assertFails(
      updateDoc(doc(db('sv1'), 'users', 'sv1'), { curriculumClasses: ['Y'] }),
    );
    await assertFails(
      updateDoc(doc(db('sv1'), 'users', 'sv1'), { storeAdminClasses: ['Y'] }),
    );
  });

  it('servant cannot delete a protected field', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { userClass: deleteField() }));
  });

  it('servant can still set a child\'s home location (visits map)', async () => {
    await assertSucceeds(
      updateDoc(doc(db('sv1'), 'users', 'c1'), { latitude: 30.1, longitude: 31.2 }),
    );
  });

  // ---- self-service branch (canSelfUpdateUser) ----

  it('child profile completion still works (first login)', async () => {
    await assertSucceeds(
      updateDoc(doc(db('chNew'), 'users', 'chNew'), {
        fullName: 'Child',
        username: 'child',
        address: 'addr',
        phoneNumber: '010',
        gender: 'F',
        userClass: 'Y',
        serviceType: 'x',
        birthday: 1,
        firstLogin: false,
      }),
    );
  });

  it('servant profile completion still works (first login)', async () => {
    await assertSucceeds(
      updateDoc(doc(db('svNew'), 'users', 'svNew'), {
        fullName: 'Servant',
        username: 'servant',
        address: 'addr',
        phoneNumber: '010',
        gender: 'M',
        userClass: 'X',
        serviceType: 'x',
        firstLogin: false,
      }),
    );
  });

  it('servant cannot use self branch to change own userType/isAdmin/storeAdmin', async () => {
    for (const uid of ['svNew', 'svFull']) {
      const ref = doc(db(uid), 'users', uid);
      await assertFails(updateDoc(ref, { userType: 'PR' }));
      await assertFails(updateDoc(ref, { isAdmin: true }));
      await assertFails(updateDoc(ref, { storeAdmin: true }));
      await assertFails(updateDoc(ref, { isActive: false }));
      // Not even bundled into a profile-completion write.
      await assertFails(
        updateDoc(ref, { gender: 'M', userClass: 'X', firstLogin: false, isAdmin: true }),
      );
    }
  });

  it('self branch cannot grant own curriculumClasses/storeAdminClasses/class', async () => {
    for (const uid of ['svNew', 'chNew', 'svFull']) {
      const ref = doc(db(uid), 'users', uid);
      await assertFails(updateDoc(ref, { curriculumClasses: ['Y'] }));
      await assertFails(updateDoc(ref, { storeAdminClasses: ['Y'] }));
      await assertFails(updateDoc(ref, { class: 'Y' }));
    }
  });

  it('after first login the user cannot change own userClass/gender', async () => {
    await assertFails(updateDoc(doc(db('chFull'), 'users', 'chFull'), { userClass: 'Y' }));
    await assertFails(updateDoc(doc(db('chFull'), 'users', 'chFull'), { gender: 'F' }));
    await assertFails(updateDoc(doc(db('svFull'), 'users', 'svFull'), { userClass: 'Y' }));
  });

  it('user can still edit own profile fields (profile screen)', async () => {
    for (const uid of ['chFull', 'svFull']) {
      await assertSucceeds(
        updateDoc(doc(db(uid), 'users', uid), {
          fullName: 'New',
          username: 'new',
          email: 'u@example.com',
          phoneNumber: '011',
          address: 'a2',
          avatar: '<svg/>',
        }),
      );
    }
  });

  // ---- super-servant class transfer (Classes > TransferChildrenScreen) ----

  it('super servant can transfer a child to another class', async () => {
    const d = db('ss1');
    const batch = writeBatch(d);
    batch.update(doc(d, 'users', 'c1'), { userClass: 'Y', updatedAt: 1 });
    batch.update(doc(d, 'users', 'c2'), { userClass: 'X', updatedAt: 1 });
    await assertSucceeds(batch.commit());
  });

  it('super servant transfer is limited to a child\'s userClass', async () => {
    const d = db('ss1');
    await assertFails(updateDoc(doc(d, 'users', 'sv1'), { userClass: 'Y' }));
    await assertFails(updateDoc(doc(d, 'users', 'ss1'), { userClass: 'Y' }));
    await assertFails(updateDoc(doc(d, 'users', 'c1'), { gender: 'F' }));
    await assertFails(updateDoc(doc(d, 'users', 'c1'), { userClass: 'Y', userType: 'SV' }));
    await assertFails(updateDoc(doc(d, 'users', 'c1'), { userClass: 'Y', storeAdmin: true }));
  });

  it('servant cannot use the transfer exception', async () => {
    await assertFails(
      updateDoc(doc(db('sv1'), 'users', 'c1'), { userClass: 'Y', updatedAt: 1 }),
    );
  });
});

describe('users: firstLogin re-arm and delete-recreate escalation', () => {
  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore();
      await setDoc(doc(f, 'users', 'svFull'),
        fullUser({ userType: 'SV', userClass: 'X', gender: 'M' }));
      await setDoc(doc(f, 'users', 'ssFull'),
        fullUser({ userType: 'SS', userClass: 'X', gender: 'M' }));
      await setDoc(doc(f, 'users', 'chFull'),
        fullUser({ userType: 'CH', userClass: 'X', gender: 'M' }));
      await setDoc(doc(f, 'users', 'svNew'),
        fullUser({ userType: 'SV', userClass: '', gender: 'M', firstLogin: true }));
      // Sparse servant doc (e.g. bulk-created): no storeAdmin, createdAt,
      // isAdmin, couponPoints, isActive.
      await setDoc(doc(f, 'users', 'svSparse'), {
        email: 's@example.com',
        userType: 'SV',
        userClass: '',
        gender: 'M',
        firstLogin: true,
      });
    });
  });

  async function readUser(uid) {
    let data;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      data = (await getDoc(doc(ctx.firestore(), 'users', uid))).data();
    });
    return data;
  }

  it('servant cannot re-arm own firstLogin', async () => {
    await assertFails(updateDoc(doc(db('svFull'), 'users', 'svFull'), { firstLogin: true }));
    await assertFails(updateDoc(doc(db('ssFull'), 'users', 'ssFull'), { firstLogin: true }));
    // A doc without the field cannot be armed either.
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { firstLogin: true }));
  });

  it('servant cannot re-arm a child\'s firstLogin', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'chFull'), { firstLogin: true }));
    await assertFails(updateDoc(doc(db('ss1'), 'users', 'chFull'), { firstLogin: true }));
    await assertFails(updateDoc(doc(db('chFull'), 'users', 'chFull'), { firstLogin: true }));
  });

  it('admin can re-arm firstLogin (password reset)', async () => {
    await assertSucceeds(updateDoc(doc(db('pr1'), 'users', 'svFull'), {
      firstLogin: true, passwordResetRequested: true,
    }));
  });

  for (const uid of ['svFull', 'ssFull']) {
    it(`two-step attack: ${uid} re-arms firstLogin then changes own class/gender`, async () => {
      const ref = doc(db(uid), 'users', uid);
      // Step 1: re-arm.
      await assertFails(updateDoc(ref, { firstLogin: true }));
      assert.strictEqual((await readUser(uid)).firstLogin, false);
      // Step 2: use the first-login window.
      await assertFails(updateDoc(ref, { userClass: 'Y', gender: 'F', firstLogin: false }));
      await assertFails(updateDoc(ref, { userClass: 'Y' }));
      const after = await readUser(uid);
      assert.strictEqual(after.userClass, 'X');
      assert.strictEqual(after.gender, 'M');
    });
  }

  it('first-login window only opens for the write that ends first login', async () => {
    const ref = doc(db('svNew'), 'users', 'svNew');
    await assertFails(updateDoc(ref, { userClass: 'Y' }));
    await assertFails(updateDoc(ref, { userClass: 'Y', firstLogin: true }));
    await assertSucceeds(updateDoc(ref, { userClass: 'Y', gender: 'M', firstLogin: false }));
    // Window is now closed.
    await assertFails(updateDoc(ref, { userClass: 'X' }));
    await assertFails(updateDoc(ref, { firstLogin: true }));
    assert.strictEqual((await readUser('svNew')).userClass, 'Y');
  });

  it('profile completion works for a servant doc lacking storeAdmin/createdAt', async () => {
    await assertSucceeds(
      updateDoc(doc(db('svSparse'), 'users', 'svSparse'), {
        fullName: 'Servant',
        username: 'servant',
        address: 'addr',
        phoneNumber: '010',
        gender: 'M',
        userClass: 'X',
        serviceType: 'x',
        firstLogin: false,
      }),
    );
  });

  it('sparse self doc cannot add missing privilege fields', async () => {
    const ref = doc(db('svSparse'), 'users', 'svSparse');
    await assertFails(updateDoc(ref, { isAdmin: true }));
    await assertFails(updateDoc(ref, { storeAdmin: true }));
    // couponPoints is not checked here: servants may edit it via the staff
    // branch (pre-existing, see report C4). A child cannot:
    await assertFails(updateDoc(doc(db('chFull'), 'users', 'chFull'), { couponPoints: 1000 }));
    await assertFails(updateDoc(ref, { userClass: 'X', firstLogin: false, isAdmin: false }));
  });

  it('servant cannot delete own doc', async () => {
    await assertFails(deleteDoc(doc(db('sv1'), 'users', 'sv1')));
    await assertFails(deleteDoc(doc(db('ss1'), 'users', 'ss1')));
  });

  it('servant cannot delete a child\'s doc', async () => {
    await assertFails(deleteDoc(doc(db('sv1'), 'users', 'c1')));
    await assertFails(deleteDoc(doc(db('ss1'), 'users', 'c1')));
  });

  it('priest can delete a users doc', async () => {
    await assertSucceeds(deleteDoc(doc(db('pr1'), 'users', 'c1')));
    await assertSucceeds(deleteDoc(doc(db('svAdmin'), 'users', 'c2')));
  });

  for (const uid of ['sv1', 'ss1']) {
    it(`two-step attack: ${uid} deletes own doc then recreates it as PR`, async () => {
      const d = db(uid);
      // Step 1: delete.
      await assertFails(deleteDoc(doc(d, 'users', uid)));
      assert.notStrictEqual(await readUser(uid), undefined);
      // Step 2: recreate as priest (doc still exists -> this is an update).
      await assertFails(setDoc(doc(d, 'users', uid), {
        ...(await readUser(uid)),
        userType: 'PR',
      }));
      assert.strictEqual((await readUser(uid)).userType, USERS[uid].userType);
    });
  }

  it('super servant cannot transfer a child to an empty class', async () => {
    await assertFails(updateDoc(doc(db('ss1'), 'users', 'c1'), { userClass: '' }));
  });
});

describe('orders: servants manage only their family', () => {
  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      const f = ctx.firestore();
      await setDoc(doc(f, 'orders', 'oX'), {
        userId: 'c1',
        status: 'pending',
        total: 20,
        metadata: { userClass: 'X', userGender: 'M', pointsDeducted: 20 },
      });
      await setDoc(doc(f, 'orders', 'oY'), {
        userId: 'c2',
        status: 'pending',
        total: 20,
        metadata: { userClass: 'Y', userGender: 'M', pointsDeducted: 20 },
      });
      // Legacy order written before metadata stamping existed.
      await setDoc(doc(f, 'orders', 'oLegacy'), {
        userId: 'c1',
        status: 'pending',
        total: 5,
      });
    });
  });

  it('store servant reads family order', async () => {
    await assertSucceeds(getDoc(doc(db('svStore'), 'orders', 'oX')));
  });

  it('store servant cannot read other-family order', async () => {
    await assertFails(getDoc(doc(db('svStore'), 'orders', 'oY')));
  });

  it('servant cannot read unstamped order', async () => {
    await assertFails(getDoc(doc(db('svStore'), 'orders', 'oLegacy')));
  });

  it('store servant lists family orders with metadata filters', async () => {
    const d = db('svStore');
    const snap = await assertSucceeds(
      getDocs(
        query(
          collection(d, 'orders'),
          where('metadata.userClass', '==', 'X'),
          where('metadata.userGender', '==', 'M'),
        ),
      ),
    );
    assert.deepStrictEqual(snap.docs.map((s) => s.id), ['oX']);
    await assertFails(getDocs(collection(d, 'orders')));
  });

  it('non-store servant cannot read family order', async () => {
    await assertFails(getDoc(doc(db('sv1'), 'orders', 'oX')));
  });

  it('store super servant reads all orders', async () => {
    const d = db('ssStore');
    await assertSucceeds(getDoc(doc(d, 'orders', 'oY')));
    await assertSucceeds(getDoc(doc(d, 'orders', 'oLegacy')));
    await assertSucceeds(getDocs(collection(d, 'orders')));
  });

  it('store servant updates family order status', async () => {
    await assertSucceeds(
      updateDoc(doc(db('svStore'), 'orders', 'oX'), { status: 'delivered' }),
    );
  });

  it('store servant cannot update other-family or unstamped order', async () => {
    const d = db('svStore');
    await assertFails(updateDoc(doc(d, 'orders', 'oY'), { status: 'delivered' }));
    await assertFails(updateDoc(doc(d, 'orders', 'oLegacy'), { status: 'delivered' }));
    await assertFails(deleteDoc(doc(d, 'orders', 'oY')));
  });

  it('servant cannot restamp order metadata', async () => {
    const d = db('svStore');
    // Other-family order rewritten into his family.
    await assertFails(
      updateDoc(doc(d, 'orders', 'oY'), {
        'metadata.userClass': 'X',
        'metadata.userGender': 'M',
      }),
    );
    // Legacy order stamped into his family.
    await assertFails(
      updateDoc(doc(d, 'orders', 'oLegacy'), {
        metadata: { userClass: 'X', userGender: 'M' },
      }),
    );
    // Own-family order pushed out of his family.
    await assertFails(
      updateDoc(doc(d, 'orders', 'oX'), { 'metadata.userClass': 'Y' }),
    );
  });

  it('store servant refunds family order', async () => {
    const d = db('svStore');
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), 'products', 'pX'), { name: 'p', stock: 4 });
    });
    const batch = writeBatch(d);
    batch.update(doc(d, 'orders', 'oX'), { status: 'refunded' });
    // As in the real refund batch: give points back and restock.
    batch.update(doc(d, 'users', 'c1'), { couponPoints: 40 });
    batch.update(doc(d, 'products', 'pX'), { stock: 5 });
    batch.set(doc(d, 'pointsTransactions', 'refund_oX'), {
      userId: 'c1',
      userClass: 'X',
      userGender: 'M',
      orderId: 'oX',
      points: 20,
      type: 'REFUND',
    });
    await assertSucceeds(batch.commit());
  });

  it('store super servant refunds other-family order', async () => {
    const d = db('ssStore');
    await assertSucceeds(
      updateDoc(doc(d, 'orders', 'oY'), { status: 'refunded' }),
    );
    await assertSucceeds(
      setDoc(doc(d, 'pointsTransactions', 'refund_oY'), {
        userId: 'c2',
        userClass: 'Y',
        userGender: 'M',
        orderId: 'oY',
        points: 20,
        type: 'REFUND',
      }),
    );
  });

  it('owner still reads own order', async () => {
    const d = db('c1');
    await assertSucceeds(getDoc(doc(d, 'orders', 'oX')));
    await assertSucceeds(getDoc(doc(d, 'orders', 'oLegacy')));
    await assertSucceeds(
      getDocs(query(collection(d, 'orders'), where('userId', '==', 'c1'))),
    );
    await assertFails(getDoc(doc(d, 'orders', 'oY')));
  });

  it('priest and admin servant read and update any order', async () => {
    for (const uid of ['pr1', 'svAdmin']) {
      const d = db(uid);
      await assertSucceeds(getDoc(doc(d, 'orders', 'oY')));
      await assertSucceeds(getDoc(doc(d, 'orders', 'oLegacy')));
      await assertSucceeds(
        updateDoc(doc(d, 'orders', 'oLegacy'), { status: uid }),
      );
    }
  });

  it('non-staff store admin cannot read other buyers\' orders', async () => {
    // chStore is storeAdmin but neither elevated nor a servant.
    await assertFails(getDoc(doc(db('chStore'), 'orders', 'oX')));
  });
});
