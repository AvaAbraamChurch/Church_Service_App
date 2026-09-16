# generate-lesson-draft

Turns a class's curriculum PDF into an AI-drafted weekly lesson (story,
memory verse, discussion questions, quiz) using Gemini's native PDF input.
Called by `lib/core/services/lesson_ai_service.dart` from the app's
servant/priest curriculum screen.

## Deploy

```
supabase functions deploy generate-lesson-draft
```

## Required secrets

```
supabase secrets set GEMINI_API_KEY=your_gemini_api_key
```

Plus the Firebase service account fields this function needs to verify
caller ID tokens and check `curriculumClasses` in Firestore — same shape as
`.env.supabase` in the repo root, set individually as Supabase secrets:

```
supabase secrets set FIREBASE_PROJECT_ID=...
supabase secrets set FIREBASE_CLIENT_EMAIL=...
supabase secrets set FIREBASE_PRIVATE_KEY="-----BEGIN PRIVATE KEY-----\n...\n-----END PRIVATE KEY-----\n"
```

(Only `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, and `FIREBASE_PRIVATE_KEY`
are actually read by this function — the other fields in `.env.supabase`
aren't needed here.)

## Not yet tested

I (Claude) wrote this without access to the Supabase CLI or a way to run
Deno/Gemini/Firebase Admin calls in this environment, so it has not been
executed even once. Before relying on it:

1. `supabase functions serve generate-lesson-draft` locally and hit it with
   a real Firebase ID token + a real PDF URL.
2. Watch for `npm:firebase-admin@12` import resolution issues — Supabase's
   Deno runtime generally supports `npm:` specifiers, but version pins can
   need adjusting.
3. Check the Gemini response actually matches `LESSON_RESPONSE_SCHEMA` —
   structured output schemas are somewhat model/version-sensitive, so the
   `gemini-2.0-flash` model id and schema may need tweaking after a real call.
4. Confirm `users/{uid}.userType` is genuinely stored as the short codes
   `'PR'`/`'SS'`/`'SV'` in your Firestore (matches `UserModel.toMap()` in the
   Flutter app as of this writing) — if that ever changes, update
   `SERVANT_CODES`/`PRIEST_CODE` here to match.
