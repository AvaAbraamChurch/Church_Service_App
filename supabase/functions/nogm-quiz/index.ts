// Supabase Edge Function: nogm-quiz  («نجم الميلاد» weekly competition)
//
// Server-side timer, grading and first-solver bonus. The client never sees
// the answer key and cannot claim a result: everything that gives stars or
// coupons happens here, in one Firestore transaction.
//
// Request:  POST { action: 'start' | 'submit', quizId, answers?: string[] }
//           Authorization: Bearer <Firebase ID token>
// start  -> { success, startedAt, deadlineMs, serverNowMs }   (all ms)
// submit -> { success, correctCount, total, starsAwarded, couponsAwarded,
//             firstSolver, starReached, correctAnswers }
// errors -> { success: false, error } with
//   quiz_not_found 404 · quiz_closed 403 · class_not_allowed 403 ·
//   season_inactive 403 · family_incomplete 403 · not_started 409 ·
//   time_up 403 · already_submitted 409 · wrong_answer_count 400
//
// Required secrets (same as submit-bible-quiz):
//   FIREBASE_PROJECT_ID, FIREBASE_CLIENT_EMAIL, FIREBASE_PRIVATE_KEY
//
// Deploy:  supabase functions deploy nogm-quiz --no-verify-jwt

import {
  type Data,
  Firestore,
  FirestoreError,
  serviceAccountFromEnv,
  verifyIdToken,
  type Write,
} from './firebase_rest.ts';
import { applyAward, quizAward } from './award.ts';
import { familyStamp } from './family.ts';
import { isCorrect, toStrings } from './grading.ts';

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

/** Grace after the deadline for network latency of the auto-submit. */
const GRACE_MS = 5000;
const STAFF_CODES = new Set(['PR', 'SS', 'SV']);

function json(body: Record<string, unknown>, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' },
  });
}

class HttpError extends Error {
  constructor(public status: number, message: string, public extra: Record<string, unknown> = {}) {
    super(message);
  }
}

const num = (v: unknown, d = 0) => (typeof v === 'number' && Number.isFinite(v) ? v : d);
const ms = (v: unknown): number | null => {
  if (typeof v === 'string') {
    const t = Date.parse(v);
    return Number.isNaN(t) ? null : t;
  }
  return typeof v === 'number' ? v : null;
};

/**
 * Runs [body] in a Firestore REST transaction, retrying when another request
 * touched the same documents (ABORTED) or created a document first
 * (ALREADY_EXISTS) — on retry [body] re-reads and takes the new state into
 * account, so e.g. only one of two simultaneous perfect scores is "first".
 */
async function withTransaction<T>(
  fs: Firestore,
  body: (read: (paths: string[]) => Promise<Map<string, Data | null>>) => Promise<{ writes: Write[]; result: T }>,
): Promise<T> {
  let last: unknown;
  for (let attempt = 0; attempt < 6; attempt++) {
    const tx = await fs.beginTransaction();
    try {
      const { writes, result } = await body((paths) => fs.getAll(paths, tx));
      if (writes.length > 0) await fs.commit(writes, tx);
      else await fs.rollback(tx);
      return result;
    } catch (e) {
      // Always release the transaction's locks — a refusal (HttpError) thrown
      // by the body would otherwise leave them held until they time out.
      await fs.rollback(tx);
      if (e instanceof FirestoreError && (e.status === 'ABORTED' || e.status === 'ALREADY_EXISTS')) {
        last = e;
        await new Promise((r) => setTimeout(r, 40 * (attempt + 1) + Math.random() * 60));
        continue;
      }
      throw e;
    }
  }
  console.error('[nogm-quiz] transaction kept conflicting', last);
  throw new HttpError(503, 'busy_try_again');
}

interface Ctx {
  quizId: string;
  uid: string;
  quizPath: string;
  keyPath: string;
  attemptPath: string;
  userPath: string;
}

function checkAccess(user: Data, quiz: Data, season: Data | null, nowMs: number) {
  const userType = String(user.userType ?? '');
  const userClass = String(user.userClass ?? user.class ?? '').trim();
  const isStaff = STAFF_CODES.has(userType);
  if (!season || season.isActive !== true) throw new HttpError(403, 'season_inactive');
  const targets: string[] = Array.isArray(quiz.targetClasses) ? quiz.targetClasses : [];
  if (!isStaff && targets.length > 0 && !targets.includes(userClass)) {
    throw new HttpError(403, 'class_not_allowed');
  }
  return { userType, isStaff };
}

async function start(fs: Firestore, c: Ctx) {
  return await withTransaction(fs, async (read) => {
    const docs = await read([c.userPath, c.quizPath, c.attemptPath]);
    const user = docs.get(c.userPath);
    const quiz = docs.get(c.quizPath);
    if (!user) throw new HttpError(403, 'user_not_found');
    if (!quiz) throw new HttpError(404, 'quiz_not_found');
    const seasonPath = `nogmSeasons/${String(quiz.seasonId ?? '')}`;
    const season = (await read([seasonPath])).get(seasonPath) ?? null;

    const nowMs = Date.now();
    const attempt = docs.get(c.attemptPath);
    const durationMs = Math.max(1, num(quiz.durationSec, 60)) * 1000;
    if (attempt?.submitted === true) throw new HttpError(409, 'already_submitted');
    if (attempt) {
      const startedAt = num(attempt.startedAtMs);
      return { writes: [], result: { startedAt, deadlineMs: startedAt + durationMs, serverNowMs: nowMs } };
    }

    const { userType } = checkAccess(user, quiz, season, nowMs);
    const opens = ms(quiz.opensAt);
    const closes = ms(quiz.closesAt);
    if ((opens !== null && nowMs < opens) || (closes !== null && nowMs > closes)) {
      throw new HttpError(403, 'quiz_closed');
    }
    const stamp = familyStamp(user);
    if (userType === 'CH' && (!stamp.userClass || !stamp.userGender)) {
      throw new HttpError(403, 'family_incomplete');
    }

    return {
      writes: [{
        kind: 'create' as const,
        path: c.attemptPath,
        data: { userId: c.uid, startedAtMs: nowMs, submitted: false },
        serverTimestamps: ['startedAt'],
      }],
      result: { startedAt: nowMs, deadlineMs: nowMs + durationMs, serverNowMs: nowMs },
    };
  });
}

async function submit(fs: Firestore, c: Ctx, answersIn: string[]) {
  return await withTransaction(fs, async (read) => {
    const docs = await read([c.userPath, c.quizPath, c.keyPath, c.attemptPath]);
    const user = docs.get(c.userPath);
    const quiz = docs.get(c.quizPath);
    const key = docs.get(c.keyPath);
    const attempt = docs.get(c.attemptPath);
    if (!user) throw new HttpError(403, 'user_not_found');
    if (!quiz || !key) throw new HttpError(404, 'quiz_not_found');

    const seasonId = String(quiz.seasonId ?? '');
    const progressPath = `nogmProgress/${seasonId}_${c.uid}`;
    const eventPath = `nogmEvents/${seasonId}_quiz_${c.quizId}_${c.uid}`;
    const badgePath = `users/${c.uid}/badges/nogm_${seasonId}`;
    const seasonPath = `nogmSeasons/${seasonId}`;
    const more = await read([seasonPath, progressPath, badgePath]);
    const season = more.get(seasonPath) ?? null;

    const correctAnswers = toStrings(key.answers);
    const questions = Array.isArray(quiz.questions) ? quiz.questions : [];

    if (!attempt) throw new HttpError(409, 'not_started');
    if (attempt.submitted === true) {
      throw new HttpError(409, 'already_submitted', {
        correctCount: num(attempt.correctCount),
        total: correctAnswers.length,
        starsAwarded: num(attempt.starsAwarded),
        couponsAwarded: num(attempt.couponsAwarded),
        correctAnswers,
      });
    }

    const nowMs = Date.now();
    const durationMs = Math.max(1, num(quiz.durationSec, 60)) * 1000;
    if (nowMs > num(attempt.startedAtMs) + durationMs + GRACE_MS) throw new HttpError(403, 'time_up');

    const { userType } = checkAccess(user, quiz, season, nowMs);
    if (answersIn.length !== questions.length) throw new HttpError(400, 'wrong_answer_count');

    let correct = 0;
    correctAnswers.forEach((k, i) => {
      const type = String(questions[i]?.type ?? 'single');
      if (isCorrect(type, answersIn[i] ?? '', k)) correct++;
    });
    const total = correctAnswers.length;
    const isChild = userType === 'CH';
    const stamp = familyStamp(user);
    if (isChild && (!stamp.userClass || !stamp.userGender)) throw new HttpError(403, 'family_incomplete');

    const perfect = total > 0 && correct === total;
    const firstSolver = isChild && perfect && !String(quiz.firstSolverUid ?? '');
    const award = isChild
      ? quizAward({
        baseStars: num(quiz.baseStars),
        baseCoupons: num(quiz.baseCoupons),
        correct,
        total,
        isFirst: firstSolver,
        firstBonusPercent: num(quiz.firstBonusPercent),
      })
      : { stars: 0, coupons: 0 };

    const writes: Write[] = [];
    let starReached = false;

    if (isChild) {
      const progress = more.get(progressPath) ?? null;
      const counters: Record<string, number> = {};
      for (const [k, v] of Object.entries((progress?.counters ?? {}) as Record<string, unknown>)) {
        counters[k] = num(v);
      }
      counters.quiz = (counters.quiz ?? 0) + 1;
      const r = applyAward({
        starPoints: num(progress?.starPoints),
        pendingCoupons: num(progress?.pendingCoupons),
        alreadyReached: progress?.starReached === true,
        award,
        starTarget: num(season?.starTarget),
      });
      starReached = progress?.starReached === true || r.reachedNow;

      writes.push({
        kind: 'create',
        path: eventPath,
        data: {
          seasonId,
          type: 'quiz',
          itemId: c.quizId,
          itemTitle: String(quiz.title ?? ''),
          userId: c.uid,
          ...stamp,
          stars: award.stars,
          coupons: award.coupons,
          recordedBy: 'nogm-quiz',
        },
        serverTimestamps: ['createdAt'],
      });
      const progressFields = {
        starPoints: r.starPoints,
        pendingCoupons: r.pendingCoupons,
        starReached,
        counters,
        ...stamp,
      };
      writes.push(
        progress
          ? { kind: 'update', path: progressPath, data: progressFields, serverTimestamps: ['updatedAt'] }
          : {
            kind: 'create',
            path: progressPath,
            data: { seasonId, userId: c.uid, couponsPaid: false, ...progressFields },
            serverTimestamps: ['updatedAt'],
          },
      );
      if (r.reachedNow && !more.get(badgePath)) {
        writes.push({
          kind: 'create',
          path: badgePath,
          data: { seasonId, title: 'نجم الميلاد', kind: 'nogm', userId: c.uid, ...stamp },
          serverTimestamps: ['awardedAt'],
        });
      }
      if (firstSolver) {
        writes.push({
          kind: 'update',
          path: c.quizPath,
          data: { firstSolverUid: c.uid, firstSolverName: String(user.fullName ?? '') },
        });
      }
    }

    writes.push({
      kind: 'update',
      path: c.attemptPath,
      data: {
        submitted: true,
        name: String(user.fullName ?? ''),
        userType,
        answers: answersIn,
        correctCount: correct,
        totalQuestions: total,
        starsAwarded: award.stars,
        couponsAwarded: award.coupons,
        firstSolver,
      },
      serverTimestamps: ['submittedAt'],
    });

    return {
      writes,
      result: {
        correctCount: correct,
        total,
        starsAwarded: award.stars,
        couponsAwarded: award.coupons,
        firstSolver,
        starReached,
        correctAnswers,
      },
    };
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS_HEADERS });
  if (req.method !== 'POST') return json({ success: false, error: 'Method not allowed' }, 405);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch (_) {
    return json({ success: false, error: 'Invalid JSON body' }, 400);
  }
  const action = body.action;
  const quizId = typeof body.quizId === 'string' ? body.quizId.trim() : '';
  if ((action !== 'start' && action !== 'submit') || !quizId || quizId.includes('/')) {
    return json({ success: false, error: 'action and quizId are required' }, 400);
  }
  const answers = toStrings(body.answers).map((a) => a.slice(0, 500));

  const authHeader = req.headers.get('authorization') ?? '';
  if (!authHeader.startsWith('Bearer ')) {
    return json({ success: false, error: 'Missing bearer token' }, 401);
  }
  let fs: Firestore;
  let projectId: string;
  try {
    const sa = serviceAccountFromEnv();
    projectId = sa.projectId;
    fs = new Firestore(sa);
  } catch (e) {
    console.error(e);
    return json({ success: false, error: 'Server not configured' }, 500);
  }
  let uid: string;
  try {
    uid = await verifyIdToken(authHeader.slice(7), projectId);
  } catch (_) {
    return json({ success: false, error: 'Invalid or expired token' }, 401);
  }

  const c: Ctx = {
    quizId,
    uid,
    quizPath: `nogmQuizzes/${quizId}`,
    keyPath: `nogmQuizzes/${quizId}/private/key`,
    attemptPath: `nogmQuizzes/${quizId}/attempts/${uid}`,
    userPath: `users/${uid}`,
  };

  try {
    const result = action === 'start' ? await start(fs, c) : await submit(fs, c, answers);
    return json({ success: true, ...result });
  } catch (e) {
    if (e instanceof HttpError) return json({ success: false, error: e.message, ...e.extra }, e.status);
    console.error('nogm-quiz failed', e);
    return json({ success: false, error: 'internal_error' }, 500);
  }
});
