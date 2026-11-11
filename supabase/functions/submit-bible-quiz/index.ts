// Supabase Edge Function: submit-bible-quiz
//
// Grades a child's Bible-study quiz (the one opened by scanning a printed QR)
// on the server, instantly, and credits their coupon points — no servant's
// phone needs to be open. The answer key never leaves the server.
//
// Request:  POST { quizId, code, answers: string[] }  (see encoding below)
//           Authorization: Bearer <Firebase ID token>
// Response: { success: true, correctCount, total, awardedPoints, correctAnswers }
//
// Checks (same as the Firestore rules for a direct submission):
//   * valid Firebase ID token, existing user doc
//   * quiz exists and is open (`isOpen == true`)
//   * the caller's class is targeted (staff may always answer, for 0 points)
//   * `code` equals bibleQuizzes/{id}/private/key.code (the printed QR)
//   * one attempt only — a second call returns 409 with the first result
//
// Writes, in one Firestore transaction:
//   bibleQuizzes/{id}/submissions/{uid}   (graded: true, score, correct answers)
//   pointsTransactions/bibleQuiz_{id}_{uid}
//   users/{uid}.couponPoints += correct * pointsPerCorrect
//
// Required secrets (same Firebase service account as generate-lesson-draft):
//   FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY
//
// Deploy:  supabase functions deploy submit-bible-quiz --no-verify-jwt
// (--no-verify-jwt because callers send a Firebase token, not a Supabase one;
// this function verifies the Firebase token itself.)

import { initializeApp, cert, getApps } from 'npm:firebase-admin@12/app';
import { getAuth } from 'npm:firebase-admin@12/auth';
import { FieldValue, getFirestore } from 'npm:firebase-admin@12/firestore';

import { familyStamp } from './family.ts';
import { isCorrect, toStrings } from './grading.ts';

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  });
}

function getFirebaseApp() {
  const existing = getApps();
  if (existing.length > 0) return existing[0];

  const projectId = Deno.env.get('FIREBASE_PROJECT_ID') ?? '';
  const clientEmail = Deno.env.get('FIREBASE_CLIENT_EMAIL') ?? '';
  const privateKey = (Deno.env.get('FIREBASE_PRIVATE_KEY') ?? '').replace(
    /\\n/g,
    '\n',
  );
  if (!projectId || !clientEmail || !privateKey) {
    throw new Error('Firebase service account secrets are not configured.');
  }
  return initializeApp({
    credential: cert({ projectId, clientEmail, privateKey }),
    projectId,
  });
}

// Firestore over REST: the default gRPC transport of firebase-admin can hang
// forever inside Supabase's Edge runtime. settings() may only be called once
// per instance, so keep the configured client across warm invocations.
let firestoreClient: ReturnType<typeof getFirestore> | null = null;
function db(app: ReturnType<typeof getFirebaseApp>) {
  if (!firestoreClient) {
    firestoreClient = getFirestore(app);
    firestoreClient.settings({ preferRest: true });
  }
  return firestoreClient;
}

/** Logs how long each step took, to read in the Supabase function logs. */
function timer() {
  const start = Date.now();
  return (step: string) => console.log(`[submit-bible-quiz] ${step} +${Date.now() - start}ms`);
}

const STAFF_CODES = new Set(['PR', 'SS', 'SV']);

class HttpError extends Error {
  constructor(public status: number, message: string, public extra: Record<string, unknown> = {}) {
    super(message);
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS_HEADERS });
  if (req.method !== 'POST') return json({ success: false, error: 'Method not allowed' }, 405);
  const mark = timer();

  // ── input ──────────────────────────────────────────────────────────────
  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch (_) {
    return json({ success: false, error: 'Invalid JSON body' }, 400);
  }
  const quizId = typeof body.quizId === 'string' ? body.quizId.trim() : '';
  const code = typeof body.code === 'string' ? body.code.trim() : '';
  const answers = toStrings(body.answers).map((a) => a.slice(0, 500));
  if (!quizId || !code || quizId.includes('/')) {
    return json({ success: false, error: 'quizId and code are required' }, 400);
  }

  // ── auth ───────────────────────────────────────────────────────────────
  const authHeader = req.headers.get('authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) {
    return json({ success: false, error: 'Missing bearer token' }, 401);
  }
  let app;
  try {
    app = getFirebaseApp();
  } catch (e) {
    console.error(e);
    return json({ success: false, error: 'Server not configured' }, 500);
  }
  let uid: string;
  try {
    uid = (await getAuth(app).verifyIdToken(authHeader.slice(7))).uid;
    mark('token verified');
  } catch (_) {
    return json({ success: false, error: 'Invalid or expired token' }, 401);
  }

  const firestore = db(app);
  const quizRef = firestore.collection('bibleQuizzes').doc(quizId);
  const keyRef = quizRef.collection('private').doc('key');
  const subRef = quizRef.collection('submissions').doc(uid);
  const userRef = firestore.collection('users').doc(uid);
  const txRef = firestore.collection('pointsTransactions').doc(`bibleQuiz_${quizId}_${uid}`);

  try {
    const result = await firestore.runTransaction(async (tx) => {
      const [userSnap, quizSnap, keySnap, subSnap, txSnap] = await Promise.all([
        tx.get(userRef),
        tx.get(quizRef),
        tx.get(keyRef),
        tx.get(subRef),
        tx.get(txRef),
      ]);

      if (!userSnap.exists) throw new HttpError(403, 'user_not_found');
      if (!quizSnap.exists || !keySnap.exists) throw new HttpError(404, 'quiz_not_found');

      const user = userSnap.data() ?? {};
      const quiz = quizSnap.data() ?? {};
      const key = keySnap.data() ?? {};
      const correctAnswers = toStrings(key.answers);
      const questions = Array.isArray(quiz.questions) ? quiz.questions : [];

      if (subSnap.exists) {
        const s = subSnap.data() ?? {};
        throw new HttpError(409, 'already_submitted', {
          correctCount: s.correctCount ?? 0,
          total: correctAnswers.length,
          awardedPoints: s.awardedPoints ?? 0,
          correctAnswers: s.graded ? correctAnswers : [],
        });
      }
      if (quiz.isOpen !== true) throw new HttpError(403, 'quiz_closed');
      if ((key.code ?? '') === '' || key.code !== code) throw new HttpError(403, 'wrong_code');

      const userType = String(user.userType ?? '');
      const userClass = String(user.userClass ?? '').trim();
      const targets: string[] = Array.isArray(quiz.targetClasses) ? quiz.targetClasses : [];
      const isStaff = STAFF_CODES.has(userType);
      if (!isStaff && targets.length > 0 && !targets.includes(userClass)) {
        throw new HttpError(403, 'class_not_allowed');
      }
      if (answers.length !== questions.length) throw new HttpError(400, 'wrong_answer_count');

      let correct = 0;
      correctAnswers.forEach((k, i) => {
        const type = String(questions[i]?.type ?? 'single');
        if (isCorrect(type, answers[i] ?? '', k)) correct++;
      });
      const perCorrect = Number.isInteger(quiz.pointsPerCorrect) ? quiz.pointsPerCorrect : 0;
      const points = userType === 'CH' ? correct * Math.max(0, perCorrect) : 0;

      let awarded = 0;
      if (points > 0 && !txSnap.exists) {
        const current = typeof user.couponPoints === 'number' ? user.couponPoints : 0;
        const next = current + points;
        tx.update(userRef, { couponPoints: next, updatedAt: FieldValue.serverTimestamp() });
        tx.set(txRef, {
          userId: uid,
          ...familyStamp(user),
          points,
          type: 'ADDITION',
          reason: `مسابقة درس الكتاب: ${quiz.title ?? ''} (${correct} من ${correctAnswers.length})`,
          bibleQuizId: quizId,
          adjustedBy: 'submit-bible-quiz',
          previousBalance: current,
          newBalance: next,
          createdAt: FieldValue.serverTimestamp(),
        });
        awarded = points;
      }

      tx.set(subRef, {
        name: String(user.fullName ?? ''),
        userClass,
        userType,
        answers,
        graded: true,
        correctCount: correct,
        totalQuestions: correctAnswers.length,
        awardedPoints: awarded,
        correctAnswers,
        submittedAt: FieldValue.serverTimestamp(),
        gradedAt: FieldValue.serverTimestamp(),
        gradedBy: 'submit-bible-quiz',
      });

      return { correctCount: correct, total: correctAnswers.length, awardedPoints: awarded, correctAnswers };
    });
    mark('graded and saved');
    return json({ success: true, ...result });
  } catch (e) {
    mark('refused or failed');
    if (e instanceof HttpError) {
      return json({ success: false, error: e.message, ...e.extra }, e.status);
    }
    console.error('submit-bible-quiz failed', e);
    return json({ success: false, error: 'internal_error' }, 500);
  }
});
