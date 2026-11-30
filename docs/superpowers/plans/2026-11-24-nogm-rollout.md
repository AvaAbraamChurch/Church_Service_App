# نجم الميلاد — rollout checklist

Target: live before Koiak (~2026-12-10).

## 1. Files to copy / commit (in your repo)
New: `lib/core/models/nogm/*`, `lib/core/repositories/nogm_*.dart`, `lib/modules/Home/Nogm/*`,
`supabase/functions/nogm-quiz/*`, `test/nogm/*`, `test/firestore_rules/nogm.rules.test.js`, `test/nogm_award_cases.json`.
Edited: `firestore.rules`, `lib/modules/Home/home_screen.dart` (button after «الكتاب المقدس»),
`lib/modules/Profile/profile_screen.dart` (`NogmBadgesRow` under the coupons card),
`test/firestore_rules/package.json`.
Check `lib/core/styles/colors.dart`, `app_dimens.dart`, `utils/family_query.dart` — scratch copies were used only for compiling; keep your originals.

## 2. Deploy (order matters)
1. `firebase deploy --only firestore:rules`
2. `supabase functions deploy nogm-quiz --no-verify-jwt`
   Secrets: the same ones `submit-bible-quiz` uses (see `supabase/functions/nogm-quiz/README.md`).
   **Confirm which version of `submit-bible-quiz` is actually deployed** — nogm-quiz uses a REST Firestore client, not firebase-admin.
3. Run the app-side tests: `flutter test test/nogm`, and rules tests:
   `firebase emulators:exec --only firestore --project demo-church "npm --prefix test/firestore_rules test"`.

## 3. Start the season (admin screen)
1. Create season: title, `starTarget` (screen shows max attainable stars and an 80% suggestion), dates, mark active.
2. Add hymns, Koiak night vigils; add the Eid liturgy item (stays hidden from children).
3. Create weekly quizzes (single-choice / true-false), target classes, duration, first-solver bonus.

## 4. During the season
- Servants mark hymns / attendance from «تسجيل الألحان والحضور» (undo is supported).
- Eid liturgy: flip «تفعيل حضور قداس العيد» in the admin screen when you want it to appear.

## 5. End of season
- Admin screen → «صرف الكوبونات»: pays every child's pending coupons (idempotent, safe to re-run if some fail), then marks the season paid out.
- Children who reached the star keep the «نجم الميلاد» badge in their profile.

## 6. Rollback
The home button only shows while an active season is inside its date window; deactivate the season to hide the whole section.
