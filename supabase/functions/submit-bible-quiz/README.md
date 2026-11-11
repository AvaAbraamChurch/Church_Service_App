# submit-bible-quiz

Grades a child's Bible-study quiz (opened by scanning the printed QR) on the
server and credits their coupon points instantly. Called by
`BibleQuizRepository.submit` in `lib/core/repositories/bible_quiz_repository.dart`.

## Deploy

```
supabase functions deploy submit-bible-quiz --no-verify-jwt
```

`--no-verify-jwt` is required: the app sends a **Firebase** ID token, which
this function verifies itself (Supabase would otherwise reject it).

## Secrets

Same Firebase service account already set for `generate-lesson-draft`
(`FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`).
Secrets are per project, so if those are set nothing else is needed.

## Why no firebase-admin

`firebase-admin` is too heavy for Supabase Edge workers: loading it and
verifying a token exceeded the worker's CPU limit (546 `WORKER_RESOURCE_LIMIT`).
`firebase_rest.ts` instead verifies ID tokens with `jose` against Google's
public keys and calls Firestore's REST API with an OAuth token minted from
the service account (cached while the worker is warm).

## Behaviour

- 200 `{success, correctCount, total, awardedPoints, correctAnswers}`
- 401 bad token · 403 `quiz_closed` / `wrong_code` / `class_not_allowed` ·
  404 `quiz_not_found` · 409 `already_submitted` · 400 `wrong_answer_count`
- Points = correct × `pointsPerCorrect`, children (`CH`) only, once per quiz
  (`pointsTransactions/bibleQuiz_{quizId}_{uid}`).

If the function is not deployed (plain 404 without a `success` field) the app
falls back to writing the answers directly; a servant's device grades them.

## Question types

`grading.ts` grades single choice, true/false, multi-select (all right
options, no wrong ones), fill-in (lenient Arabic match: ignores tashkeel,
hamza forms, ى/ي, ة/ه, punctuation, spaces; several accepted answers) and
order-the-events. It must stay identical to `BibleQuizAnswers` in
`lib/core/models/bible/bible_quiz_model.dart`; both are checked against
`test/bible_quiz_cases.json` (`flutter test test/bible_quiz_answers_test.dart`).

## Tested

Run locally with Deno 2 against the Firestore + Auth emulators (12 checks:
token, wrong code, other class, closed quiz, wrong answer count, missing quiz,
grading a quiz with all five question types + points, single attempt, staff gets 0 points, balance/transaction
written). Not yet run on the live Supabase project.
