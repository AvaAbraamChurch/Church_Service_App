# nogm-quiz

Server side of the «نجم الميلاد» weekly competition: starts the timer, grades
the answers, gives the first-solver bonus and writes stars/coupons/badge. The
answer key and the clock never leave the server. Called by
`NogmQuizRepository` (`lib/core/repositories/nogm_quiz_repository.dart`).

## Deploy (Andrew runs this)

```
supabase functions deploy nogm-quiz --no-verify-jwt
```

`--no-verify-jwt` is required: the app sends a **Firebase** ID token, which
this function verifies itself.

## Secrets

The same three as `submit-bible-quiz` (`FIREBASE_PROJECT_ID`,
`FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`). Nothing new if those are set.

## API

`POST { action: 'start' | 'submit', quizId, answers?: string[] }`

- `start` → `{ success, startedAt, deadlineMs, serverNowMs }` (ms). Idempotent:
  a second call returns the original `startedAt`.
- `submit` → `{ success, correctCount, total, starsAwarded, couponsAwarded,
  firstSolver, starReached, correctAnswers }`.
- Errors: `quiz_not_found` 404 · `quiz_closed` 403 · `class_not_allowed` 403 ·
  `season_inactive` 403 · `family_incomplete` 403 · `not_started` 409 ·
  `time_up` 403 (after `startedAt + durationSec + 5 s`) · `already_submitted`
  409 · `wrong_answer_count` 400 · `busy_try_again` 503.
- Only children (`CH`) earn; staff may attempt for 0 stars and never become
  first solver.

## Files that must stay in sync

- `grading.ts`, `family.ts` — verbatim copies from `submit-bible-quiz`.
  If you change one there, change it here.
- `firebase_rest.ts` — verbatim copy from `submit-bible-quiz` (REST client; no
  `firebase-admin`, which exceeds the Edge worker's CPU limit).
- `award.ts` — mirrors `lib/core/models/nogm/nogm_award_math.dart`; both are
  tested against `test/nogm_award_cases.json`.

## Tests

```
deno test --allow-read supabase/functions/nogm-quiz/award_test.ts

firebase emulators:exec --only firestore --project demo-church \
  "deno run -A supabase/functions/nogm-quiz/emulator_check.ts"
```

The emulator check starts the function itself and runs 30 checks: auth,
class/family/season/closed gates, single `startedAt`, `not_started`,
`time_up`, `already_submitted`, **two perfect submissions fired at once give
exactly one first solver**, totals and stamps, badge written once, staff
attempts. Not yet run against the live Supabase project.
