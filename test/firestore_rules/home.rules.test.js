// Rules tests for home-screen content and hymn recitations. Run with the
// others inside the Firestore emulator (see package.json).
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
  collection,
  query,
  where,
  getDocs,
  serverTimestamp,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-church';
const RULES_PATH = path.resolve(__dirname, '../../firestore.rules');

const USERS = {
  sv1: { userType: 'SV', userClass: 'X', gender: 'M' },
  sv2: { userType: 'SV', userClass: 'Y', gender: 'M' },
  pr1: { userType: 'PR', userClass: '', gender: 'M' },
  c1: { userType: 'CH', userClass: 'X', gender: 'M', fullName: 'c1' },
  c2: { userType: 'CH', userClass: 'Y', gender: 'M', fullName: 'c2' },
};

const rec = (uid, cls, extra = {}) => ({
  hymnId: 'h1',
  hymnTitle: 'خين أفران',
  childId: uid,
  childName: uid,
  userClass: cls,
  userGender: 'M',
  audioUrl: 'https://res.cloudinary.com/x/video/upload/a.m4a',
  durationSec: 30,
  status: 'pending',
  servantNote: '',
  reviewedBy: '',
  createdAt: serverTimestamp(),
  reviewedAt: null,
  ...extra,
});

describe('home + hymn recitation rules', () => {
  let env;
  const db = (uid) => env.authenticatedContext(uid).firestore();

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
      await setDoc(doc(f, 'hymnRecitations', 'h1_c2'), { ...rec('c2', 'Y'), createdAt: new Date() });
    });
  });

  describe('settings/homeContent', () => {
    it('anyone reads, a servant writes, a child cannot', async () => {
      await assertSucceeds(getDoc(doc(db('c1'), 'settings', 'homeContent')));
      await assertSucceeds(setDoc(doc(db('sv1'), 'settings', 'homeContent'), { todayNote: 'x' }));
      await assertFails(setDoc(doc(db('c1'), 'settings', 'homeContent'), { todayNote: 'x' }));
    });
  });

  describe('child', () => {
    it('submits own pending recitation stamped with own family', async () => {
      await assertSucceeds(setDoc(doc(db('c1'), 'hymnRecitations', 'h1_c1'), rec('c1', 'X')));
    });
    it('cannot stamp another family, self-approve, or write for someone else', async () => {
      await assertFails(setDoc(doc(db('c1'), 'hymnRecitations', 'h1_c1'), rec('c1', 'Y')));
      await assertFails(setDoc(doc(db('c1'), 'hymnRecitations', 'h1_c1'), rec('c1', 'X', { status: 'approved' })));
      await assertFails(setDoc(doc(db('c1'), 'hymnRecitations', 'h1_c2'), rec('c2', 'Y')));
      await assertFails(setDoc(doc(db('c1'), 'hymnRecitations', 'h2_c1'), rec('c1', 'X')));
    });
    it('cannot overwrite an approved recitation', async () => {
      await env.withSecurityRulesDisabled(async (ctx) => {
        await setDoc(doc(ctx.firestore(), 'hymnRecitations', 'h1_c1'), { ...rec('c1', 'X'), status: 'approved', createdAt: new Date() });
      });
      await assertFails(setDoc(doc(db('c1'), 'hymnRecitations', 'h1_c1'), rec('c1', 'X')));
    });
    it('re-sends after the servant asked for another try', async () => {
      await env.withSecurityRulesDisabled(async (ctx) => {
        await setDoc(doc(ctx.firestore(), 'hymnRecitations', 'h1_c1'), {
          ...rec('c1', 'X'), status: 'needsWork', servantNote: 'revision',
          reviewedBy: 'sv1', createdAt: new Date(), reviewedAt: new Date(),
        });
      });
      await assertSucceeds(getDoc(doc(db('c1'), 'hymnRecitations', 'h1_c1')));
      await assertSucceeds(setDoc(doc(db('c1'), 'hymnRecitations', 'h1_c1'),
        rec('c1', 'X', { audioUrl: 'https://res.cloudinary.com/x/video/upload/b.m4a' })));
    });
    it('can check its own empty slot before the first recitation', async () => {
      await assertSucceeds(getDoc(doc(db('c1'), 'hymnRecitations', 'newHymn_c1')));
      await assertFails(getDoc(doc(db('c1'), 'hymnRecitations', 'newHymn_c2')));
      await assertFails(getDoc(doc(db('c1'), 'hymnRecitations', 'newHymn_c1x')));
    });
    it('reads own, lists own, not others', async () => {
      await assertSucceeds(getDocs(query(collection(db('c1'), 'hymnRecitations'), where('childId', '==', 'c1'))));
      await assertFails(getDoc(doc(db('c1'), 'hymnRecitations', 'h1_c2')));
      await assertFails(deleteDoc(doc(db('c2'), 'hymnRecitations', 'h1_c2')));
    });
  });

  describe('servant', () => {
    it('lists and reviews own family only', async () => {
      await assertSucceeds(getDocs(query(collection(db('sv2'), 'hymnRecitations'),
        where('status', '==', 'pending'), where('userClass', '==', 'Y'), where('userGender', '==', 'M'))));
      await assertFails(getDocs(query(collection(db('sv1'), 'hymnRecitations'),
        where('status', '==', 'pending'), where('userClass', '==', 'Y'), where('userGender', '==', 'M'))));
      const review = { status: 'approved', servantNote: '', reviewedBy: 'sv2', reviewedAt: serverTimestamp() };
      await assertSucceeds(updateDoc(doc(db('sv2'), 'hymnRecitations', 'h1_c2'), review));
      await assertFails(updateDoc(doc(db('sv1'), 'hymnRecitations', 'h1_c2'), { ...review, reviewedBy: 'sv1' }));
    });
    it('review may not touch the audio, child or family fields', async () => {
      await assertFails(updateDoc(doc(db('sv2'), 'hymnRecitations', 'h1_c2'),
        { status: 'approved', reviewedBy: 'sv2', audioUrl: 'https://evil' }));
      await assertFails(updateDoc(doc(db('sv2'), 'hymnRecitations', 'h1_c2'),
        { status: 'bogus', reviewedBy: 'sv2' }));
      await assertFails(updateDoc(doc(db('sv2'), 'hymnRecitations', 'h1_c2'),
        { status: 'approved', reviewedBy: 'someoneElse' }));
    });
  });

  describe('priest', () => {
    it('lists all pending and reviews any family', async () => {
      await assertSucceeds(getDocs(query(collection(db('pr1'), 'hymnRecitations'), where('status', '==', 'pending'))));
      await assertSucceeds(updateDoc(doc(db('pr1'), 'hymnRecitations', 'h1_c2'),
        { status: 'needsWork', servantNote: 'تاني', reviewedBy: 'pr1', reviewedAt: serverTimestamp() }));
    });
  });
});

describe('liturgyNotes rules', () => {
  let env;
  const db = (uid) => env.authenticatedContext(uid).firestore();
  const note = (by) => ({ title: 'رفع بخور باكر', body: 'شرح', tag: 'القداس', createdBy: by });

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
      for (const [uid, data] of Object.entries(USERS)) {
        await setDoc(doc(ctx.firestore(), 'users', uid), data);
      }
      await setDoc(doc(ctx.firestore(), 'liturgyNotes', 'n1'), note('sv1'));
    });
  });

  it('children read, cannot write', async () => {
    await assertSucceeds(getDoc(doc(db('c1'), 'liturgyNotes', 'n1')));
    await assertFails(setDoc(doc(db('c1'), 'liturgyNotes', 'n2'), note('c1')));
    await assertFails(deleteDoc(doc(db('c1'), 'liturgyNotes', 'n1')));
  });

  it('a servant writes as themself; cannot forge the author', async () => {
    await assertSucceeds(setDoc(doc(db('sv1'), 'liturgyNotes', 'n2'), note('sv1')));
    await assertFails(setDoc(doc(db('sv1'), 'liturgyNotes', 'n3'), note('pr1')));
    await assertFails(setDoc(doc(db('sv1'), 'liturgyNotes', 'n4'), { ...note('sv1'), title: '' }));
    await assertSucceeds(updateDoc(doc(db('sv2'), 'liturgyNotes', 'n1'), { body: 'تعديل' }));
    await assertFails(updateDoc(doc(db('sv2'), 'liturgyNotes', 'n1'), { createdBy: 'sv2' }));
  });
});

describe('servant with several classes (servedClasses)', () => {
  let env;
  const db = (uid) => env.authenticatedContext(uid).firestore();
  const MULTI = {
    ...USERS,
    sv3: { userType: 'SV', userClass: 'X', gender: 'M', servedClasses: ['Y'] },
    c3: { userType: 'CH', userClass: 'Y', gender: 'F', fullName: 'c3' },
  };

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
      for (const [uid, data] of Object.entries(MULTI)) {
        await setDoc(doc(ctx.firestore(), 'users', uid), data);
      }
      await setDoc(doc(ctx.firestore(), 'hymnRecitations', 'h1_c1'), rec('c1', 'X'));
      await setDoc(doc(ctx.firestore(), 'hymnRecitations', 'h1_c2'), rec('c2', 'Y'));
      await setDoc(doc(ctx.firestore(), 'hymnRecitations', 'h1_c3'), rec('c3', 'Y', { userGender: 'F' }));
    });
  });

  it('works on every assigned class, own gender only', async () => {
    const review = { status: 'approved', servantNote: '', reviewedBy: 'sv3', reviewedAt: serverTimestamp() };
    await assertSucceeds(updateDoc(doc(db('sv3'), 'hymnRecitations', 'h1_c1'), review));
    await assertSucceeds(updateDoc(doc(db('sv3'), 'hymnRecitations', 'h1_c2'), review));
    await assertSucceeds(getDocs(query(collection(db('sv3'), 'hymnRecitations'),
      where('status', '==', 'pending'), where('userClass', '==', 'Y'), where('userGender', '==', 'M'))));
    await assertFails(updateDoc(doc(db('sv3'), 'hymnRecitations', 'h1_c3'), review));
  });

  it('only a priest/admin assigns classes', async () => {
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv1'), { servedClasses: ['Y'] }));
    await assertFails(updateDoc(doc(db('sv1'), 'users', 'sv2'), { servedClasses: ['X'] }));
    await assertSucceeds(updateDoc(doc(db('pr1'), 'users', 'sv1'), { servedClasses: ['Y'] }));
  });
});

describe('chat with a servant of several classes', () => {
  let env;
  const db = (uid) => env.authenticatedContext(uid).firestore();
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
      const users = {
        ...USERS,
        sv3: { userType: 'SV', userClass: 'X', gender: 'M', servedClasses: ['Y'] },
      };
      for (const [uid, data] of Object.entries(users)) {
        await setDoc(doc(ctx.firestore(), 'users', uid), data);
      }
    });
  });
  const msg = (from, to) => ({
    senderId: from, receiverId: to, text: 'hi', participants: [from, to].sort(),
    conversationId: [from, to].sort().join('_'), type: 'text', isSeen: false,
  });

  it('a child of an extra class may message that servant; not unrelated servants', async () => {
    await assertSucceeds(setDoc(doc(db('c2'), 'messages', 'm1'), msg('c2', 'sv3')));
    await assertSucceeds(setDoc(doc(db('c1'), 'messages', 'm2'), msg('c1', 'sv3')));
    await assertFails(setDoc(doc(db('c2'), 'messages', 'm3'), msg('c2', 'sv1')));
  });

  it('the child can read that servant’s profile', async () => {
    await assertSucceeds(getDoc(doc(db('c2'), 'users', 'sv3')));
  });
});

describe('notifications: marking as read', () => {
  let env;
  const db = (uid) => env.authenticatedContext(uid).firestore();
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
      for (const [uid, data] of Object.entries(USERS)) {
        await setDoc(doc(ctx.firestore(), 'users', uid), data);
      }
      // written by notify-event: no imageUrl / actionUrl fields
      await setDoc(doc(ctx.firestore(), 'notifications', 'n1'), {
        title: 't', body: 'b', data: { screen: 'messages' }, userId: 'c1',
        type: 'chat_message', isRead: false, timestamp: new Date(),
      });
    });
  });

  it('the owner marks a server-written notification read', async () => {
    await assertSucceeds(updateDoc(doc(db('c1'), 'notifications', 'n1'), { isRead: true }));
  });
  it('but cannot change its content, and others cannot touch it', async () => {
    await assertFails(updateDoc(doc(db('c1'), 'notifications', 'n1'), { isRead: true, title: 'x' }));
    await assertFails(updateDoc(doc(db('c2'), 'notifications', 'n1'), { isRead: true }));
  });
});
