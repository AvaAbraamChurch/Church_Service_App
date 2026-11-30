# نجم الميلاد (Christmas Star) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A seasonal per-child "journey to the star" section: hymns marked by servants, weekly timed quizzes with a first-solver bonus, Koiak/Eid attendance, a profile badge at the star, and coupons paid out once at season end.

**Architecture:** Firestore-first, same patterns as Bible sessions/quizzes. A per-child `nogmProgress` counter doc is updated in the same transaction as each deterministic `nogmEvents` doc (servant devices for hymns/attendance; a new Supabase Edge Function for quizzes, so the timer and "first solver" are decided on the server). Coupons accrue in `pendingCoupons` and are moved to `users.couponPoints` by an admin-triggered, idempotent payout. Every per-child doc carries the `userClass`/`userGender` family stamp so existing family-scoped rules apply.

**Tech Stack:** Flutter 3 (Dart ^3.8.1), flutter_bloc ^9, cloud_firestore ^6.0.3, fake_cloud_firestore (>=4.1.0 <4.5.0) for unit tests, Firestore rules tests (mocha + `@firebase/rules-unit-testing` in `test/firestore_rules`), Supabase Edge Function (Deno/TS).

**Spec:** `docs/superpowers/specs/2026-11-24-nogm-el-milad-design.md`

**Spec adjustments found while reading the code (each marked "adjusted" below; tell Andrew):**
1. Quizzes reuse `BibleQuizQuestion` + the private answer-key pattern of `bibleQuizzes` (answers never reach the client), **not** Competitions' `QuestionModel`, whose scoring is client-trusted.
2. Family stamps (`userClass`/`userGender`) on all per-child docs, because servants (`SV`) are family-scoped in the rules.
3. Quiz doc also has `closesAt`; season doc also has `isActive`.
4. "First solver" = first **perfect** score recorded on the server; quiz stars/coupons are proportional to correct answers; the first solver gets `floor(base * firstBonusPercent / 100)` extra stars and coupons.

## Global Constraints

- Class matching is by class **name** string; family = `userClass` + `userGender` ('M'/'F'), built with `FamilyScope.fromUserData(...).stampFields` (Dart) / `familyStamp(user)` (TS).
- New queries use equality-only `where` + client-side sort; **no new composite index**.
- Reward docs use deterministic ids; points transactions are `type: 'ADDITION'` with an Arabic `reason` (never `MANUAL_*`, so `weeklyManualCouponCap` is untouched).
- Season payout transaction id: `nogm_{seasonId}_{uid}`; badge doc id: `nogm_{seasonId}` at `users/{uid}/badges/{badgeId}`.
- Eid attendance (`kind == 'eid'`) is invisible and unwritable until `nogmSeasons/{id}.eidAttendanceEnabled == true`.
- UI copy is Arabic; the section name is «نجم الميلاد». The home button is shown only while a season is active and `now` is within `startsAt..endsAt`.
- Existing Bible quiz/session behavior and tests must not change. After every task: `flutter analyze` shows no new issues and `flutter test` stays green.
- Never enter secrets for Andrew; tell him the exact deploy commands (Task 5, Task 10).
- Deadline: shippable before 2026-12-10 (Koiak 1).

## Review Focus

Inputs/failure modes the spec implies but a happy path would miss (each has a test in the named task):
1. A child with no `userClass` or no parseable gender: recording must fail with `family_incomplete`, never write an unstamped doc (Task 3).
2. The same hymn/night marked twice, or by two servants at once: counts once (Task 3).
3. A child who has never had a progress doc reads/starts from zero (a missing doc must not raise permission-denied) (Task 2, Task 3).
4. Quiz: submit before `start`, after the deadline, twice, or two perfect submissions at the same instant: exactly one first solver, no double stars (Task 5).
5. Payout run twice, interrupted halfway, or on a child with 0 pending coupons: no duplicate credit (Task 4).

## File Structure

- `lib/core/models/nogm/nogm_models.dart` — `NogmSeason`, `NogmItem`, `NogmProgress`, `NogmEventType`, `NogmQuizModel`, `NogmQuizAttempt` (the last two are added in Task 6).
- `lib/core/models/nogm/nogm_award_math.dart` — pure functions (no Flutter/Firestore imports).
- `lib/core/repositories/nogm_repository.dart` — seasons, items, progress, events, badges, payout.
- `lib/core/repositories/nogm_quiz_repository.dart` — quizzes, key, start/submit via the Edge Function.
- `supabase/functions/nogm-quiz/` — `index.ts`, `award.ts`, `grading.ts` + `family.ts` (copies from `submit-bible-quiz`), `award_test.ts`, `README.md`.
- `lib/modules/Home/Nogm/` — `nogm_home_screen.dart` (child path + tabs), `nogm_path_widget.dart`, `nogm_quiz_take_screen.dart`, `nogm_servant_screen.dart`, `nogm_admin_screen.dart`, `nogm_quiz_editor_screen.dart`, `nogm_season_gate.dart`.
- Modify: `firestore.rules`, `test/firestore_rules/package.json`, `lib/modules/Home/home_screen.dart`, `lib/modules/Profile/profile_screen.dart`.
- Tests: `test/nogm/*`, `test/nogm_award_cases.json`, `test/firestore_rules/nogm.rules.test.js`.

---

### Task 1: Models and award math

**Files:**
- Create: `lib/core/models/nogm/nogm_models.dart`, `lib/core/models/nogm/nogm_award_math.dart`
- Create: `test/nogm_award_cases.json`, `test/nogm/nogm_award_math_test.dart`

**Interfaces:**
- Produces (math, pure):
  - `class NogmAward { final int stars; final int coupons; const NogmAward(this.stars, this.coupons); }`
  - `class NogmApplyResult { final int starPoints; final int pendingCoupons; final bool reachedNow; }`
  - `NogmApplyResult applyAward({required int starPoints, required int pendingCoupons, required bool alreadyReached, required NogmAward award, required int starTarget})` — `reachedNow` is true only when this call crosses `starTarget` and `alreadyReached` is false.
  - `NogmApplyResult reverseAward({...same params})` — subtracts, clamps at 0, `reachedNow` always false.
  - `List<int> milestones(int starTarget)` → `[ceil(25%), ceil(50%), ceil(75%), starTarget]`.
  - `int stationIndex(int starPoints, int starTarget)` → how many milestones are reached (0..4).
  - `NogmAward quizAward({required int baseStars, required int baseCoupons, required int correct, required int total, required bool isFirst, required int firstBonusPercent})` — proportional (`round(base * correct / total)`); the bonus `floor(base * pct / 100)` is added only if `isFirst` (caller guarantees `correct == total`).
- Produces (models): `NogmSeason{id,title,isActive,startsAt,endsAt,starTarget,eidAttendanceEnabled,couponsPaidOut; bool isRunning(DateTime now); fromDoc; toMap}`, `NogmItem{id,seasonId,title,stars,coupons,order,kind(night|eid|hymn),date,hymnId}`, `NogmProgress{id,seasonId,userId,userClass,userGender,starPoints,pendingCoupons,starReached,couponsPaid,counters; fromDoc}`, `enum NogmEventType{hymn,night,eid,quiz}` with `String get key`.

- [ ] **Step 1: Write the failing test** `test/nogm/nogm_award_math_test.dart` that loads `test/nogm_award_cases.json` (shared with Task 5) and asserts each case, plus: `milestones(100) == [25,50,75,100]`, `milestones(10) == [3,5,8,10]`, `stationIndex(0,100)==0`, `stationIndex(50,100)==2`, `stationIndex(100,100)==4`, `applyAward` crossing the target sets `reachedNow` once and not again when `alreadyReached`, `reverseAward` never goes below 0.
- [ ] **Step 2: Create `test/nogm_award_cases.json`** with at least: quiz perfect+first (base 30/15, pct 20 → 36 stars/18 coupons), quiz 3 of 4 not first (30/15 → 23/11), quiz 0 of 4 (0/0), apply crossing target (99+10, target 100), apply when already reached.
- [ ] **Step 3: Run** `flutter test test/nogm/nogm_award_math_test.dart` — expected FAIL (files missing).
- [ ] **Step 4: Implement** the math and models above. `NogmSeason.isRunning` = `isActive && now ∈ [startsAt, endsAt]`. Models follow the `fromDoc`/`toMap` style of `BibleSessionModel`.
- [ ] **Step 5: Run** the test — expected PASS.
- [ ] **Step 6: Commit** `feat(nogm): models and award math`.

---

### Task 2: Firestore rules and rules tests

**Files:**
- Modify: `firestore.rules`, `test/firestore_rules/package.json` (test script runs `rules.test.js nogm.rules.test.js`)
- Create: `test/firestore_rules/nogm.rules.test.js` (reuse the `USERS` fixtures/`seed` approach of `rules.test.js`)

**Interfaces:**
- Consumes: existing helpers `isElevated()`, `isAdmin()`, `isChurchStaff()`, `isFamilyServantOf(d)`, `isSelf(uid)`.
- Produces collections: `nogmSeasons`, `nogmHymns`, `nogmNights`, `nogmProgress`, `nogmEvents`, `nogmQuizzes` (+ `private/{doc}`, `attempts/{uid}`), `users/{uid}/badges/{badgeId}`.

Rules to add (adjusted for the family stamps):
- `nogmSeasons`: read signedIn; write `isAdmin()`.
- `nogmHymns`, `nogmNights`: write `isAdmin()`; read signedIn, except a night with `kind == 'eid'` is readable only if its season has `eidAttendanceEnabled == true` or the reader `isAdmin()`.
- `nogmProgress`, `nogmEvents`: `get/list`/read if `resource == null || resource.data.userId == request.auth.uid || isElevated() || isFamilyServantOf(resource.data)`; create/update/delete if `isElevated() || isFamilyServantOf(<the written doc>)`; an event with `type == 'eid'` additionally requires the season flag true.
- `users/{uid}/badges/{badgeId}`: read `isSelf(uid) || isChurchStaff()`; create `isElevated() || isFamilyServantOf(request.resource.data)`; update/delete `isAdmin()`.
- `nogmQuizzes`: read signedIn; write `isElevated()`; `private/{doc}` read/write `isElevated()`; `attempts/{uid}` read `isSelf(uid) || isChurchStaff()`, client writes denied (the Edge Function uses the admin SDK).

- [ ] **Step 1: Write the failing tests** in `nogm.rules.test.js`:
  - child `c1` reads own missing `nogmProgress/2026_c1` → succeeds; child cannot create/update progress, events, badges for self; child cannot read another child's progress.
  - servant `sv1` (class X, M) creates stamped progress+event for `c1` → succeeds; same for `c2` (class Y) → fails; unstamped doc → fails; `ss1`/`pr1` succeed for any family.
  - `eid` event create fails while `eidAttendanceEnabled` is false and succeeds once true; `eid` night is unreadable by `c1`/`sv1` while false, readable by `pr1`.
  - only `pr1`/admin writes `nogmSeasons`; `sv1` cannot flip `eidAttendanceEnabled`.
  - `nogmQuizzes/{id}/private/key` unreadable by `c1`; `attempts/{uid}` not writable by anyone client-side.
  - payout: `pr1` can create `pointsTransactions/nogm_2026_c1` and raise `users/c1.couponPoints`; `c1` cannot.
- [ ] **Step 2: Run** `firebase emulators:exec --only firestore --project demo-church "npm --prefix test/firestore_rules test"` — expected FAIL on the new tests (default deny).
- [ ] **Step 3: Add the rules** to `firestore.rules` (before the default-deny block) as specified. Add helper `nogmSeasonData(seasonId)` via `get(...)`.
- [ ] **Step 4: Run** the same command — expected all (old + new) PASS.
- [ ] **Step 5: Commit** `feat(nogm): firestore rules and rules tests`.

---

### Task 3: NogmRepository — progress, events, badge

**Files:**
- Create: `lib/core/repositories/nogm_repository.dart`, `test/nogm/nogm_repository_test.dart` (`FakeFirebaseFirestore`, style of `test/family/points_stamping_test.dart`)

**Interfaces:**
- Consumes: Task 1 models/math; `FamilyScope`, `UserModel`.
- Produces:
  - `class NogmException implements Exception { final String code; }` — codes `family_incomplete`, `season_inactive`, `eid_disabled`, `not_child`.
  - `static String progressId(String seasonId, String uid)` = `'${seasonId}_$uid'`; `static String eventId(String seasonId, NogmEventType t, String itemId, String uid)` = `'${seasonId}_${t.key}_${itemId}_$uid'`; `static String badgeId(String seasonId)` = `'nogm_$seasonId'`.
  - `Stream<NogmSeason?> watchActiveSeason()` (equality `isActive == true`, first by `startsAt`).
  - `Stream<NogmProgress?> watchProgress(String seasonId, String uid)`; `Stream<Set<String>> watchRecordedItemIds(String seasonId, String uid)` (events `where userId ==` + `where seasonId ==`, ids of items done).
  - `Stream<List<NogmItem>> watchHymns(String seasonId)`; `Stream<List<NogmItem>> watchNights(String seasonId, {required bool includeEid})`.
  - `Future<bool> recordEvent({required NogmSeason season, required NogmEventType type, required NogmItem item, required UserModel child, required String recordedBy})` — one transaction: reads event + progress + child user; returns false if the event already exists; otherwise creates the event (family-stamped), upserts progress via `applyAward`, bumps the matching counter, and when `reachedNow` writes `users/{uid}/badges/nogm_{seasonId}` (stamped, `title: 'نجم الميلاد'`, `seasonId`, `awardedAt`).
  - `Future<bool> undoEvent({same})` — deletes the event and applies `reverseAward`; the badge is **kept** (sticky, my call).

- [ ] **Step 1: Write the failing tests:** `recordEvent` creates event+progress with stamps and returns true; second call returns false and leaves totals unchanged (Review Focus 2); two concurrent calls via `Future.wait` count once; a child with empty `userClass` or unparseable gender throws `NogmException('family_incomplete')` and writes nothing (Review Focus 1); `eid` throws `eid_disabled` when the season flag is false; reaching `starTarget` writes the badge exactly once; `undoEvent` restores totals, never below 0, badge stays; first-ever call works with no existing progress doc (Review Focus 3).
- [ ] **Step 2: Run** `flutter test test/nogm/nogm_repository_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** `NogmRepository` as specified (constructor `NogmRepository({FirebaseFirestore? firestore})`; transaction timeout 10 s like `BibleSessionRepository.awardAttendance`).
- [ ] **Step 4: Run** the tests — expected PASS.
- [ ] **Step 5: Commit** `feat(nogm): repository with idempotent event recording`.

---

### Task 4: Season coupon payout

**Files:**
- Modify: `lib/core/repositories/nogm_repository.dart`; Test: `test/nogm/nogm_payout_test.dart`

**Interfaces:**
- Produces: `Future<NogmPayoutResult> payoutSeasonCoupons({required String seasonId, required String paidBy, void Function(int done, int total)? onProgress})` where `NogmPayoutResult{ int paid; int skipped; int failed; }`; `Future<void> markSeasonPaidOut(String seasonId, String paidBy)` sets `couponsPaidOut`, `paidOutAt`, `paidOutBy` and is called by the admin UI only when `failed == 0`.

Per progress doc with `pendingCoupons > 0 && couponsPaid != true`: one transaction creates `pointsTransactions/nogm_{seasonId}_{uid}` (`type: 'ADDITION'`, family stamp, `reason: 'مكافآت نجم الميلاد'`, `previousBalance`, `newBalance`), increments `users.couponPoints`, sets `couponsPaid: true`. If the tx doc already exists, only sets the flag (no second credit).

- [ ] **Step 1: Write the failing tests:** pays N children once and balances/tx rows are right; running twice credits nothing more (Review Focus 5); a tx doc that exists but flag false → flag fixed, balance unchanged; child with `pendingCoupons == 0` is skipped; one failing user doc counts `failed` and the others still pay (resume-safe); `ADDITION` type and family stamp present.
- [ ] **Step 2: Run** `flutter test test/nogm/nogm_payout_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** by querying `nogmProgress` with `where('seasonId', isEqualTo:)` and processing sequentially.
- [ ] **Step 4: Run** — expected PASS.
- [ ] **Step 5: Commit** `feat(nogm): idempotent season coupon payout`.

---

### Task 5: Edge Function `nogm-quiz`

**Files:**
- Create: `supabase/functions/nogm-quiz/{index.ts,award.ts,grading.ts,family.ts,award_test.ts,README.md}`
  (`grading.ts` and `family.ts` are verbatim copies from `submit-bible-quiz`; the README must say they have to stay in sync.)

**Interfaces:**
- Request: `POST { action: 'start' | 'submit', quizId: string, answers?: string[] }`, `Authorization: Bearer <Firebase ID token>`; copy the auth/Firestore bootstrap of `supabase/functions/submit-bible-quiz/index.ts` unchanged (that is what is deployed).
- Responses: `{ success: true, startedAt: <ms>, deadlineMs: <ms>, serverNowMs: <ms> }` for `start`; `{ success: true, correctCount, total, starsAwarded, couponsAwarded, firstSolver: boolean, starReached: boolean, correctAnswers }` for `submit`. Errors `{ success: false, error }`: `quiz_not_found` 404, `quiz_closed` 403 (outside `opensAt..closesAt`), `class_not_allowed` 403, `season_inactive` 403, `family_incomplete` 403, `not_started` 409, `time_up` 403, `already_submitted` 409, `wrong_answer_count` 400.
- `award.ts` exports `quizAward(...)`, `applyAward(...)` mirroring Task 1 exactly; `award_test.ts` runs them against `test/nogm_award_cases.json`.
- `start` creates `nogmQuizzes/{id}/attempts/{uid}` with a server `startedAt` only if absent (a second call returns the original). `submit` rejects when `now > startedAt + durationSec + 5s`. In **one transaction**: grade, and if `correct == total && quiz.firstSolverUid` is empty → set `firstSolverUid/firstSolverName` and add the bonus; create `nogmEvents/{seasonId}_quiz_{quizId}_{uid}`; upsert `nogmProgress` and the badge when the target is crossed (stamped from `familyStamp(user)`). Staff (`PR/SS/SV`) may attempt for 0 stars (no progress writes). Only `CH` earn.

- [ ] **Step 1: Write the failing test** `award_test.ts` (`Deno.test`) driving `quizAward`/`applyAward` from the shared JSON — run `deno test --allow-read supabase/functions/nogm-quiz/award_test.ts`, expected FAIL.
- [ ] **Step 2: Implement `award.ts`**, re-run — expected PASS.
- [ ] **Step 3: Implement `index.ts`** (`start` and `submit`) per the interface.
- [ ] **Step 4: Emulator check** (Firestore + Auth emulators, as in `submit-bible-quiz/README.md`): start twice → same `startedAt`; submit before start → `not_started`; submit after deadline → `time_up`; submit twice → `already_submitted`; **two perfect submissions fired concurrently → exactly one has `firstSolver: true` and the quiz has one `firstSolverUid`** (Review Focus 4); star target crossed → badge doc exists once.
- [ ] **Step 5: README** with deploy command `supabase functions deploy nogm-quiz --no-verify-jwt` and the same three secrets as `submit-bible-quiz`. Andrew runs the deploy himself.
- [ ] **Step 6: Commit** `feat(nogm): nogm-quiz edge function`.

---

### Task 6: Quiz repository (client)

**Files:**
- Create: `lib/core/repositories/nogm_quiz_repository.dart`; Test: `test/nogm/nogm_quiz_repository_test.dart`

**Interfaces:**
- Consumes: `BibleQuizQuestion`, `BibleQuizKey` from `lib/core/models/bible/bible_quiz_model.dart`.
- Produces: `NogmQuizRepository({FirebaseFirestore? firestore, http.Client? client})`; `Future<String> createQuiz({required UserModel host, required String seasonId, required int week, required String title, required List<String> targetClasses, required List<BibleQuizQuestion> questions, required List<String> answers, required DateTime opensAt, required DateTime closesAt, required int durationSec, required int baseStars, required int baseCoupons, required int firstBonusPercent})` (writes the quiz without answers and `private/key` with answers in one batch; no QR code); `updateQuiz(...)`, `deleteQuiz`, `watchQuizzes(String seasonId)`, `Stream<NogmQuizAttempt?> watchMyAttempt(String quizId, String uid)`, `Future<NogmQuizStart> start(String quizId)` (`NogmQuizStart{startedAt, deadlineMs, serverNowMs}`), `Future<NogmQuizResult> submit(String quizId, List<String> answers)` (`NogmQuizResult{correctCount,total,starsAwarded,couponsAwarded,firstSolver,starReached,correctAnswers}`); this task also adds `NogmQuizModel` and `NogmQuizAttempt` to `nogm_models.dart`; `class NogmQuizException { final String code; String get messageAr; }` with Arabic text for every error code of Task 5. `static const String functionUrl = String.fromEnvironment('SUPABASE_NOGM_QUIZ_URL', defaultValue: '<the submit-bible-quiz URL with nogm-quiz>')`.

- [ ] **Step 1: Write the failing tests:** `createQuiz` stores no answers in the quiz doc and the answers in `private/key`; `watchQuizzes` filters by season, sorted by `week`; `submit`/`start` with `MockClient` (`package:http/testing.dart`): 200 parses the result, 409 `already_submitted` and 403 `time_up` throw `NogmQuizException` with those codes, network failure → code `network`.
- [ ] **Step 2: Run** `flutter test test/nogm/nogm_quiz_repository_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** the repository and `NogmQuizModel`/`NogmQuizAttempt` in `nogm_models.dart`. There is no direct-Firestore fallback (the timer and bonus must be server-side).
- [ ] **Step 4: Run** — expected PASS.
- [ ] **Step 5: Commit** `feat(nogm): quiz repository`.

---

### Task 7: Admin screens

**Files:**
- Create: `lib/modules/Home/Nogm/nogm_admin_screen.dart`, `nogm_quiz_editor_screen.dart`; Test: `test/nogm/nogm_admin_screen_test.dart`

**Interfaces:**
- Produces: `NogmAdminScreen({required UserModel user})` — reachable only for `priest` or `isAdmin`; sections: season (title, dates, `starTarget`, `isActive`), the **Eid switch** «تفعيل حضور قداس العيد», items (hymns, nights, eid night) with stars/coupons, quizzes list, and the button «صرف كوبونات الموسم» (confirm dialog, progress count, then `markSeasonPaidOut` only if `failed == 0`). `NogmQuizEditorScreen({required UserModel host, required NogmSeason season, NogmQuizModel? quiz})` returns the new quiz id via `Navigator.pop`.
- Reuse the question-editing UI of `bible_quiz_editor_screen.dart`: if its widgets are private, extract them into a shared public file and make `BibleQuizEditorScreen` use it; its behavior and tests must not change. Show the maximum attainable stars and suggest `starTarget` ≈ 80 % of it.

- [ ] **Step 1: Write the failing widget tests:** a non-admin servant sees no payout button; toggling the Eid switch writes `eidAttendanceEnabled`; the payout button asks for confirmation and calls the repository once; a payout with `failed > 0` does not mark the season paid.
- [ ] **Step 2: Run** `flutter test test/nogm/nogm_admin_screen_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** the screens.
- [ ] **Step 4: Run** the new tests and `flutter test test/bible_test.dart` — expected PASS.
- [ ] **Step 5: Commit** `feat(nogm): admin screens`.

---

### Task 8: Servant screen (hymns and attendance)

**Files:**
- Create: `lib/modules/Home/Nogm/nogm_servant_screen.dart`; Test: `test/nogm/nogm_servant_screen_test.dart`

**Interfaces:**
- Consumes: `NogmRepository.recordEvent/undoEvent/watchHymns/watchNights/watchRecordedItemIds`; load children the way the servant attendance view does (`lib/modules/Attendance/servant_view.dart`), restricted by `FamilyScope.restrictionFor(viewer)`.
- Produces: `NogmServantScreen({required UserModel user, required NogmSeason season})` with two tabs: «الألحان» (pick a hymn → list of the servant's children with a checkbox per child, tap = record, untap = undo) and «الحضور» (pick a night → same). The Eid night appears only when `season.eidAttendanceEnabled`. A child with an incomplete family shows disabled with the message «بيانات الأسرة ناقصة».

- [ ] **Step 1: Write the failing widget tests** with a fake repository: tapping a child records once; tapping again undoes; the Eid night is absent while the flag is false; an incomplete-family child is disabled.
- [ ] **Step 2: Run** `flutter test test/nogm/nogm_servant_screen_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** the screen (errors from `NogmException` shown as Arabic snackbars).
- [ ] **Step 4: Run** — expected PASS.
- [ ] **Step 5: Commit** `feat(nogm): servant hymn and attendance marking`.

---

### Task 9: Child screens (path, tabs, timed quiz)

**Files:**
- Create: `lib/modules/Home/Nogm/nogm_home_screen.dart`, `nogm_path_widget.dart`, `nogm_quiz_take_screen.dart`; Test: `test/nogm/nogm_path_widget_test.dart`, `test/nogm/nogm_quiz_take_test.dart`

**Interfaces:**
- Produces: `NogmPathWidget({required int starPoints, required int starTarget})` — vertical path cave → 3 stations → star; uses `stationIndex`; the star is highlighted at 100 %. `NogmHomeScreen({required UserModel user})` — staff get an entry to `NogmServantScreen`/`NogmAdminScreen`; children get the path, a line «كوبونات هتاخدها في آخر الموسم: N», and tabs «الألحان» (done/not done), «مسابقة الأسبوع», «حضوري» (Eid hidden unless enabled). `NogmQuizTakeScreen({required UserModel user, required NogmQuizModel quiz})` — «ابدأ» calls `start`, then counts down to `startedAt + durationSec` (from the server response, not the device clock), auto-submits at zero, reuses the question widgets of `bible_quiz_take_screen.dart` (extract shared parts if needed, without changing Bible quiz behavior), and shows the result with «أنت الأول! 🌟» when `firstSolver`.

- [ ] **Step 1: Write the failing tests:** the path highlights station k for `(starPoints, target)` pairs `(0,100)→0`, `(50,100)→2`, `(100,100)→4`; the take screen with a fake repository starts the timer from the server `deadlineMs`, auto-submits when it reaches zero, and shows the first-solver banner only when the result says so.
- [ ] **Step 2: Run** both files — expected FAIL.
- [ ] **Step 3: Implement** the screens. Timer uses `Timer.periodic(1s)`; the remaining time is `deadlineMs - serverNowMs` from the `start` response, then counted down locally (never compare with the device clock).
- [ ] **Step 4: Run** — expected PASS.
- [ ] **Step 5: Commit** `feat(nogm): child path, tabs and timed quiz`.

---

### Task 10: Wiring (home button, profile badges) and release notes

**Files:**
- Create: `lib/modules/Home/Nogm/nogm_season_gate.dart`; Test: `test/nogm/nogm_season_gate_test.dart`
- Modify: `lib/modules/Home/home_screen.dart` (after the «الكتاب المقدس» button, ~line 331), `lib/modules/Profile/profile_screen.dart`

**Interfaces:**
- Produces: `NogmSeasonGate({required Widget Function(NogmSeason season) builder, NogmRepository? repository, DateTime Function()? now})` — renders `SizedBox.shrink()` unless an active season `isRunning(now())`. In `home_screen.dart`: `NogmSeasonGate(builder: (_) => _buildActivityButton(title: 'نجم الميلاد', subtitle: ..., icon: Icons.star_rounded, color: AppColors.primary, onTap: () => navigateTo(context, NogmHomeScreen(user: cubit.currentUser))))`. Profile: a «الأوسمة» row listing `users/{uid}/badges` (title + year), empty state hidden; generic so future badges render.

- [ ] **Step 1: Write the failing tests:** the gate hides outside `startsAt..endsAt`, hides when no active season, shows inside; the profile badges row shows a `nogm_2026` badge and nothing when none.
- [ ] **Step 2: Run** `flutter test test/nogm/nogm_season_gate_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** the gate and the two edits.
- [ ] **Step 4: Full verification:** `flutter analyze` (no new issues), `flutter test`, rules tests command from Task 2 — all PASS.
- [ ] **Step 5: Write the rollout note** in `docs/superpowers/plans/` or the repo README section: order = `firebase deploy --only firestore:rules` → `supabase functions deploy nogm-quiz --no-verify-jwt` (Andrew) → create the 2026 season doc from `NogmAdminScreen` → release the app. Rules must be live before the app so servants' writes succeed.
- [ ] **Step 6: Commit** `feat(nogm): home entry, profile badges, rollout notes`.

---

### Task 11: Final phase — explainer video

**Files:**
- Create: a Remotion project `promo/nogm-video/` (use the `remotion:remotion-create` skill), `promo/nogm-video/script.md`

**Interfaces:**
- Produces: `promo/nogm-video/out/nogm-el-milad.mp4`, 30–60 s, Arabic (RTL) captions, scenes in this order: child path to the star → hymns marked by the servant → weekly quiz with timer and first-solver bonus → Koiak/Eid attendance → badge on the profile → coupons paid at season end. Use real screenshots/recordings of the finished app screens or faithful recreations of them (Task 9 widgets), not mockups of a different design.

- [ ] **Step 1: Write `script.md`** (scene list, on-screen Arabic text, duration per scene, total ≤ 60 s) and show it to Andrew.
- [ ] **Step 2: Build the composition**, preview with the Remotion studio, check RTL text and timing.
- [ ] **Step 3: Render** with `npx remotion render` — expected: exit code 0 and an `.mp4` of the stated length (`ffprobe` shows duration 30–60 s).
- [ ] **Step 4: Send the video to Andrew** for the portfolio; commit the project without `node_modules`/`out` (git-ignored) as `docs: nogm explainer video project`.
