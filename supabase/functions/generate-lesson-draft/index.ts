// Supabase Edge Function: generate-lesson-draft
//
// Turns a class's curriculum PDF into an editable draft weekly lesson using
// Gemini's native PDF understanding (no manual text extraction needed).
//
// Flow:
//   1. Verify the caller's Firebase ID token (Authorization: Bearer <token>).
//   2. Look up the caller's user doc in Firestore and confirm they're a
//      servant/super-servant/priest whose `curriculumClasses` includes the
//      requested class (priests bypass the class check — they're full
//      admins everywhere else in this app too).
//   3. Download the PDF and send it to Gemini as inline data, asking for a
//      structured JSON draft (story, verse, discussion questions, quiz).
//   4. Return that draft to the app. Nothing is written to Firestore here —
//      the app saves it only once the servant reviews/edits and hits save.
//
// Required Supabase secrets (set with `supabase secrets set KEY=value`):
//   GEMINI_API_KEY                 - Google AI Studio / Gemini API key
//   FIREBASE_SERVICE_ACCOUNT_TYPE  \
//   FIREBASE_PROJECT_ID             |
//   FIREBASE_PRIVATE_KEY_ID         |  Same Firebase service account fields
//   FIREBASE_PRIVATE_KEY            |  already used by this app's other
//   FIREBASE_CLIENT_EMAIL           |  Supabase functions (see .env.supabase
//   FIREBASE_CLIENT_ID              |  in the repo root for the field names/
//   FIREBASE_AUTH_URI               |  shape) — needed here to verify ID
//   FIREBASE_TOKEN_URI              |  tokens and read Firestore.
//   FIREBASE_UNIVERSE_DOMAIN       /
//
// Deploy with:
//   supabase functions deploy generate-lesson-draft
//
// I (Claude) could not run `supabase` CLI or deploy this myself — no CLI or
// Supabase login is available in this environment. This file has not been
// run/tested against the live Gemini or Firebase Admin APIs; please smoke
// test it with `supabase functions serve generate-lesson-draft` (or a
// deployed test call) before relying on it in production, and watch the
// function logs on first use — an npm: import version pin or a Gemini
// response-schema mismatch are the most likely first failures.

import { initializeApp, cert, getApps } from 'npm:firebase-admin@12/app';
import { getAuth } from 'npm:firebase-admin@12/auth';
import { getFirestore } from 'npm:firebase-admin@12/firestore';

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

// ── Firebase Admin init (idempotent across warm invocations) ────────────────

function getFirebaseApp() {
  const existing = getApps();
  if (existing.length > 0) return existing[0];

  const projectId = Deno.env.get('FIREBASE_PROJECT_ID') ?? '';
  const clientEmail = Deno.env.get('FIREBASE_CLIENT_EMAIL') ?? '';
  // Private keys stored as env vars usually have literal "\n" sequences
  // instead of real newlines — restore them.
  const privateKey = (Deno.env.get('FIREBASE_PRIVATE_KEY') ?? '').replace(
    /\\n/g,
    '\n',
  );

  if (!projectId || !clientEmail || !privateKey) {
    throw new Error(
      'Firebase service account secrets are not fully configured on this function.',
    );
  }

  return initializeApp({
    credential: cert({ projectId, clientEmail, privateKey }),
  });
}

// ── Auth + authorization ─────────────────────────────────────────────────

const SERVANT_CODES = new Set(['PR', 'SS', 'SV']); // priest, superServant, servant
const PRIEST_CODE = 'PR';

async function authorizeCaller(
  authHeader: string | null,
  className: string,
): Promise<{ uid: string } | { error: string; status: number }> {
  if (!authHeader?.startsWith('Bearer ')) {
    return { error: 'Missing bearer token', status: 401 };
  }
  const idToken = authHeader.slice('Bearer '.length);

  const app = getFirebaseApp();

  let uid: string;
  try {
    const decoded = await getAuth(app).verifyIdToken(idToken);
    uid = decoded.uid;
  } catch (_e) {
    return { error: 'Invalid or expired token', status: 401 };
  }

  const db = getFirestore(app);
  const userDoc = await db.collection('users').doc(uid).get();
  if (!userDoc.exists) {
    return { error: 'User not found', status: 403 };
  }

  const data = userDoc.data() ?? {};
  const userTypeCode = (data.userType ?? '').toString();
  const curriculumClasses: string[] = Array.isArray(data.curriculumClasses)
    ? data.curriculumClasses
    : [];

  if (!SERVANT_CODES.has(userTypeCode)) {
    return {
      error: 'Only servants, super-servants, and priests can generate lessons',
      status: 403,
    };
  }

  const isPriest = userTypeCode === PRIEST_CODE;
  if (!isPriest && !curriculumClasses.includes(className)) {
    return {
      error: `You are not assigned to manage curriculum for "${className}"`,
      status: 403,
    };
  }

  return { uid };
}

// ── Gemini ────────────────────────────────────────────────────────────────

const LESSON_RESPONSE_SCHEMA = {
  type: 'OBJECT',
  properties: {
    title: { type: 'STRING' },
    story: {
      type: 'STRING',
      description:
        'A short, engaging retelling of the lesson story for a 10-15 year old — not a verbatim copy of the source PDF.',
    },
    verseText: { type: 'STRING' },
    verseReference: { type: 'STRING' },
    discussionQuestions: {
      type: 'ARRAY',
      items: { type: 'STRING' },
      description: '2-4 open reflection questions, not scored.',
    },
    quiz: {
      type: 'ARRAY',
      items: {
        type: 'OBJECT',
        properties: {
          questionText: { type: 'STRING' },
          type: { type: 'STRING', enum: ['singleChoice', 'trueFalse'] },
          answerOptions: {
            type: 'ARRAY',
            items: {
              type: 'OBJECT',
              properties: {
                id: { type: 'STRING' },
                answerText: { type: 'STRING' },
              },
              required: ['id', 'answerText'],
            },
          },
          correctAnswerId: { type: 'STRING' },
          points: { type: 'NUMBER' },
        },
        required: [
          'questionText',
          'type',
          'answerOptions',
          'correctAnswerId',
          'points',
        ],
      },
      description:
        '3-5 quiz questions testing understanding of the story/verse. Each answerOptions id should be stable short strings like "a1", "a2".',
    },
  },
  required: [
    'title',
    'story',
    'verseText',
    'verseReference',
    'discussionQuestions',
    'quiz',
  ],
};

const PROMPT = `You are helping a Coptic Orthodox Sunday School servant turn one lesson from a children's curriculum PDF into an engaging weekly lesson for a 10-15 year old.

Read the attached PDF and produce ONE lesson (if the PDF contains multiple lessons, use the first/most prominent one) as structured JSON matching the given schema:
- "story": a short, punchy retelling in the same language as the source PDF — not a verbatim copy, written to actually hold a 10-15 year old's attention.
- "verseText" + "verseReference": the lesson's key memory verse.
- "discussionQuestions": 2-4 open reflection questions (not scored, for a child to think about or discuss with family).
- "quiz": 3-5 scored quiz questions (singleChoice or trueFalse) testing understanding of the story/verse, each with 3-4 answer options, one correct answer id, and a point value.

Keep everything in the same language as the source PDF.`;

async function fetchPdfAsBase64(pdfUrl: string): Promise<string> {
  const response = await fetch(pdfUrl);
  if (!response.ok) {
    throw new Error(`Failed to download PDF (${response.status})`);
  }
  const buffer = await response.arrayBuffer();
  const bytes = new Uint8Array(buffer);
  let binary = '';
  const chunkSize = 0x8000;
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary);
}

async function generateLessonWithGemini(pdfBase64: string) {
  const apiKey = Deno.env.get('GEMINI_API_KEY');
  if (!apiKey) {
    throw new Error('GEMINI_API_KEY is not configured on this function');
  }

  // gemini-2.0-flash: fast + cheap, and supports native PDF input. Swap for
  // a stronger model (e.g. gemini-2.5-pro) if draft quality isn't good
  // enough — this is a judgment call worth revisiting after real usage.
  const model = 'gemini-2.0-flash';
  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`;

  const body = {
    contents: [
      {
        role: 'user',
        parts: [
          { text: PROMPT },
          { inlineData: { mimeType: 'application/pdf', data: pdfBase64 } },
        ],
      },
    ],
    generationConfig: {
      responseMimeType: 'application/json',
      responseSchema: LESSON_RESPONSE_SCHEMA,
    },
  };

  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });

  if (!response.ok) {
    const errText = await response.text();
    throw new Error(`Gemini request failed (${response.status}): ${errText}`);
  }

  const data = await response.json();
  const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;
  if (!text) {
    throw new Error('Gemini returned no content');
  }

  return JSON.parse(text);
}

// ── HTTP handler ──────────────────────────────────────────────────────────

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return json({ success: false, error: 'Method not allowed' }, 405);
  }

  let payload: { pdfUrl?: string; className?: string };
  try {
    payload = await req.json();
  } catch (_e) {
    return json({ success: false, error: 'Invalid JSON body' }, 400);
  }

  const { pdfUrl, className } = payload;
  if (!pdfUrl || !className) {
    return json(
      { success: false, error: 'pdfUrl and className are required' },
      400,
    );
  }

  const auth = await authorizeCaller(req.headers.get('authorization'), className);
  if ('error' in auth) {
    return json({ success: false, error: auth.error }, auth.status);
  }

  try {
    const pdfBase64 = await fetchPdfAsBase64(pdfUrl);
    const lesson = await generateLessonWithGemini(pdfBase64);
    return json({ success: true, lesson });
  } catch (e) {
    console.error('generate-lesson-draft failed:', e);
    return json(
      { success: false, error: e instanceof Error ? e.message : String(e) },
      500,
    );
  }
});
