# Phase 1 — Family-Scope Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every `attendance`, `pointsTransactions` and `visits` document carries the owning child's family (`userClass` + `userGender`), every read a servant makes is constrained to a family, and Firestore rules stop a servant (`SV`) from reading or writing outside his own family.

**Architecture:** A small value type `FamilyScope` (class + gender) is the single vocabulary for stamping writes and filtering reads. Writes stamp from the child's own user data. Reads about one child filter by *that child's* scope (so the same query passes the rules for the child, his family's servant, and elevated staff); family-wide reads filter by the viewer's scope. A one-shot Node backfill stamps legacy documents; rules are deployed last.

**Tech Stack:** Flutter 3 / Dart ^3.8.1, cloud_firestore ^6.0.3, flutter_bloc, Hive (offline queue), Firestore Security Rules v2, Node 18+ (firebase-admin ^12) for scripts, `@firebase/rules-unit-testing` + Firestore emulator for rules tests, Supabase Edge Function (Deno) `submit-bible-quiz`.

**Spec:** `docs/superpowers/specs/2026-11-11-family-scope-coupons-stats-design.md` — this plan implements §1 (and the visits part of §5.4). Phases 2–6 get their own plans after this one ships.

## Global Constraints

- Family of a servant = same `userClass` **and** same `gender` (`'M'`/`'F'`) as the servant. A servant has exactly one family.
- Stamp field names are exactly `userClass` and `userGender` on `attendance`, `pointsTransactions`, `visits`. (Orders already use `metadata.userClass` / `metadata.userGender`; orders rules are **Phase 4**, not here.)
- `userClass` value = user doc `userClass ?? class`, trimmed. `userGender` = user doc `gender`, trimmed.
- Roles: `PR` priest, `SS` super servant, `SV` servant, `CH` child. Elevated = `isAdmin()` (PR or `isAdmin == true`) or `SS`. Elevated access is unchanged.
- Do not change `users` rules, `attendance_requests` rules, or any `orders` rule in this phase.
- Do not upgrade `cloud_firestore` (stays ^6.0.3). Test fake: `fake_cloud_firestore: ">=4.1.0 <4.5.0"` in `dev_dependencies`.
- Device files keep their existing line endings (the repo uses CRLF). When editing a staged copy, preserve `\r\n`.
- Every Firestore batch ≤ 400 writes.

## Review Focus

1. **A child moved to another class (or whose gender is corrected) loses his history for his new servant** — expected: his attendance/points/visits follow him. Pinned by Task 5 (`restamp moves all four collections`).
2. **A servant whose own `userClass` is empty** — expected: he sees nothing (not everything) and cannot write. Pinned by Task 7 rules test `servant with empty class reads nothing`.
3. **Legacy unstamped documents between app release and backfill** — expected: nothing disappears for users. Handled by the rollout order (backfill *before* app release, again before rules); pinned by Task 6 test `idempotent second run changes nothing`.
4. **Offline attendance queued in Hive and synced later** — expected: the synced document is stamped. Pinned by Task 2 test `pending attendance map round-trips stamps`.
5. **Store-admin servant refunding/cancelling an order writes a `pointsTransactions` doc** — expected: stamped with the buyer's family, so it remains visible to the buyer's servant. Pinned by Task 3 test `order refund transaction is stamped`.

---

### Task 0: Workspace & baseline

The repo lives on the user's Windows machine and is reachable only through `device_stage_files` / `device_commit_files` (no device shell). Work happens on a mirror in the cloud workspace.

**Files:** none changed.

- [ ] **Step 1: Mirror the repo.** Stage (≤50 paths per call) every file under `lib/`, `test/`, `functions/*.js`, `functions/package.json`, `supabase/functions/**`, plus `pubspec.yaml`, `analysis_options.yaml`, `firestore.rules`, `firestore.indexes.json`, `firebase.json`. Use `device_list_dir(recursive)` per subfolder to enumerate. Copy `/mnt/user-data/uploads/church` → `/home/claude/church` and record each file's `mtimeMs` in `/home/claude/church/.mtimes.json` (needed for `expectedMtimeMs` on commit).
- [ ] **Step 2: Install toolchains.** Flutter stable (Dart ≥3.8.1) under `/opt/flutter`; `npm i -g firebase-tools`.
- [ ] **Step 3: Baseline.** Run `cd /home/claude/church && flutter pub get && flutter analyze && flutter test`. Record the counts of pre-existing analyzer issues and failing tests in `.baseline.txt`; later tasks must not increase them.
- [ ] **Step 4: Commit-back convention.** After each task: `device_commit_files` every changed file with `expectedMtimeMs` from `.mtimes.json` (update the record after commit). If a commit is rejected for mtime drift, re-stage that file, re-apply the change, and retry — never `force`. Tell the user which files changed; they run `git commit` themselves with the task's message.

---

### Task 1: `FamilyScope` and the `inFamily` query filter

**Files:**
- Create: `lib/core/models/family_scope.dart`
- Create: `lib/core/utils/family_query.dart`
- Modify: `pubspec.yaml` (dev dependency `fake_cloud_firestore: ">=4.1.0 <4.5.0"`)
- Test: `test/family/family_scope_test.dart`

**Interfaces — Produces:**
```dart
class FamilyScope {
  final String userClass;   // trimmed
  final String userGender;  // 'M' | 'F' (trimmed)
  const FamilyScope({required this.userClass, required this.userGender});
  factory FamilyScope.ofUser(UserModel user);                    // from user.userClass / user.gender.code
  factory FamilyScope.fromUserData(Map<String, dynamic> data);   // userClass ?? class, gender
  static FamilyScope? restrictionFor(UserModel viewer);          // SV -> ofUser(viewer); others -> null
  bool get isComplete;                                           // both non-empty
  Map<String, String> get stampFields;                           // {'userClass': .., 'userGender': ..}
  // value equality (==, hashCode), toString
}
extension FamilyQuery<T> on Query<T> {
  /// Adds equality filters on [classField]/[genderField]; returns `this` when scope is null.
  Query<T> inFamily(FamilyScope? scope,
      {String classField = 'userClass', String genderField = 'userGender'});
}
```

- [ ] **Step 1: Write failing tests** in `test/family/family_scope_test.dart`:
  - `ofUser trims class and uses gender code` — user `userClass: ' أسرة مارمرقس '`, gender male → `FamilyScope(userClass: 'أسرة مارمرقس', userGender: 'M')`.
  - `fromUserData falls back to legacy class key` — `{'class': 'X', 'gender': 'F'}` → `('X','F')`.
  - `restrictionFor returns scope only for servants` — SV → non-null; PR, SS, CH → null.
  - `isComplete false when class empty` — `FamilyScope(userClass: '', userGender: 'M').isComplete == false`.
  - `stampFields keys` — equals `{'userClass': 'X', 'userGender': 'M'}`.
  - `inFamily filters by both fields` — with `FakeFirebaseFirestore`, add docs `(X,M)`, `(X,F)`, `(Y,M)` to `attendance`; `col.inFamily(FamilyScope(userClass:'X',userGender:'M')).get()` returns exactly the `(X,M)` doc.
  - `inFamily(null) leaves query unchanged` — returns all 3.
  - `inFamily honors custom field names` — docs with `metadata.userClass` / `metadata.userGender`, called with `classField: 'metadata.userClass', genderField: 'metadata.userGender'`, returns the match.
- [ ] **Step 2: Run** `flutter test test/family/family_scope_test.dart` — expected FAIL (missing files).
- [ ] **Step 3: Implement** both files to the interfaces above. `ofUser` uses `user.gender.code`.
- [ ] **Step 4: Run** the same command — expected PASS; `flutter analyze` shows no new issues.
- [ ] **Step 5: Commit back** `pubspec.yaml`, the two new files, the test. Message: `feat(family): add FamilyScope and inFamily query filter`.

---

### Task 2: Stamp attendance and visits at write time

**Files:**
- Modify: `lib/core/models/attendance/attendance_model.dart` (fields, `toMap`, `fromMap`, `copyWith`)
- Modify: `lib/core/models/attendance/visit_model.dart` (same)
- Modify construction sites (pass the child's scope):
  - `lib/modules/Attendance/attendance_type_screen.dart:354`
  - `lib/modules/Attendance/servant_view.dart:428`
  - `lib/modules/Attendance/super_servant_view.dart:434`
  - `lib/modules/Attendance/priest_view.dart:252`
  - `lib/core/blocs/attendance/attendance_cubit.dart:557` (request approval — load the child's user doc if not in `users`)
  - `lib/modules/Attendance/visits/visit_servant_view.dart:259`, `visit_super_servant_view.dart:219`, `visit_priest_view.dart:119`
- Test: `test/family/stamped_models_test.dart`

**Interfaces:**
- Consumes: `FamilyScope.ofUser`, `FamilyScope.fromUserData` (Task 1).
- Produces: `AttendanceModel({..., String? userClass, String? userGender})`, `VisitModel({..., String? userClass, String? userGender})`. `toMap()` writes the two keys only when non-null; `fromMap` reads them.

- [ ] **Step 1: Write failing tests:**
  - `attendance toMap includes stamps` — model with `userClass: 'X', userGender: 'M'` → map has both keys with those values.
  - `attendance toMap omits null stamps` — map has neither key.
  - `pending attendance map round-trips stamps` — `AttendanceModel.fromMap(m.toMap(), id: 'a')` keeps both values (this is the shape `LocalAttendanceRepository` stores in Hive).
  - `visit toMap includes stamps` / `visit round-trip keeps stamps` — same for `VisitModel`.
- [ ] **Step 2: Run** `flutter test test/family/stamped_models_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** model fields; then at every construction site listed above pass `userClass:`/`userGender:` from `FamilyScope.ofUser(<the child UserModel>)`. For `VisitRepository.addOrMergeVisit`'s merge branch (`addServantToVisit`), also set the stamp fields on the existing doc if they are missing.
- [ ] **Step 4: Verify** tests PASS; then `grep -rn "AttendanceModel(\|VisitModel(" lib --include=*.dart | grep -v "lib/core/models"` — every hit passes both stamp arguments. `flutter analyze` — no new issues.
- [ ] **Step 5: Commit back.** Message: `feat(family): stamp attendance and visits with child family`.

---

### Task 3: Stamp every `pointsTransactions` write

**Files:**
- Modify: `lib/core/services/coupon_points_service.dart` (`setPoints`, `addPoints`, `deductPoints`)
- Modify: `lib/core/services/points_sync_service.dart` (`_syncSingleTransaction`)
- Modify: `lib/core/repositories/order_repository.dart` (tx writes at ~353, ~443, ~508)
- Modify: `lib/core/repositories/competitions_repository.dart` (reward tx at ~526)
- Modify: `supabase/functions/submit-bible-quiz/index.ts` (tx at ~138, inside the existing transaction)
- Test: `test/family/points_stamping_test.dart`

**Interfaces:**
- Consumes: `FamilyScope.fromUserData(Map)` (Task 1).
- Produces: every new `pointsTransactions` document contains `userClass` and `userGender` taken from the **child's** `users/{userId}` document read in the same transaction.

- [ ] **Step 1: Write failing tests** (inject `FakeFirebaseFirestore` through existing constructor parameters; give `CouponPointsService` a fake `Connectivity` reporting wifi):
  - `setPoints stamps manual transaction` — user `u1` `{userClass:'X', gender:'M', couponPoints:0}`; `setPoints('u1', 5, 'القداس', 'sv1')` → the single tx doc has `userClass:'X'`, `userGender:'M'`, `type:'MANUAL_ADDITION'`.
  - `addPoints with orderId stamps` and `deductPoints with orderId stamps` — same assertion.
  - `sync of pending manual transaction stamps` — seed a pending item in a fake `LocalPointsRepository`; `syncPendingTransactions()` → created doc stamped.
  - `order refund transaction is stamped` — run the order-cancel path that writes a tx; assert stamp equals the **buyer's** family.
- [ ] **Step 2: Run** `flutter test test/family/points_stamping_test.dart` — expected FAIL.
- [ ] **Step 3: Implement.** In each transaction, spread `FamilyScope.fromUserData(userDoc.data()!).stampFields` into the tx map. Where the code does not already read the user doc inside the transaction (competitions reward, order paths), read it there. In `submit-bible-quiz/index.ts`, add `userClass`/`userGender` from `userSnap.data()` (same `userClass ?? class`, trimmed) to the tx document.
- [ ] **Step 4: Verify** tests PASS; `grep -rn "collection('pointsTransactions')" lib --include=*.dart` — every `.doc()` write site is covered by the change; `deno check supabase/functions/submit-bible-quiz/index.ts` (install Deno if missing) passes.
- [ ] **Step 5: Commit back.** Message: `feat(family): stamp pointsTransactions with child family`. Tell the user the Edge Function must be redeployed: `supabase functions deploy submit-bible-quiz --no-verify-jwt`.

---

### Task 4: Constrain per-child reads to the child's family

**Files:**
- Modify: `lib/core/repositories/attendance_repository.dart` — `getAttendanceByUserAndDate`, `getAttendanceByUserIdStream`, `getAttendanceByUserIdFuture`
- Modify: `lib/core/repositories/visit_repository.dart` — `getVisitsByChildIdStream`, `getVisitsByChildIdFuture`, `getVisitForChildByDateAndType`, `addOrMergeVisit`
- Modify: `lib/core/services/coupon_points_service.dart` — `weeklyNetManualPoints`, `watchUserTransactions`, `getUserTransactionHistory`
- Modify: every caller (`attendance_cubit.dart` incl. `getUserAttendanceHistory`/`getVisitsForChild`, attendance & visit views, `points_history_screen.dart`, `user_detail_screen.dart`, any other hit `flutter analyze` reports)
- Modify: `firestore.indexes.json`
- Test: `test/family/scoped_reads_test.dart`

**Interfaces:**
- Consumes: `inFamily` (Task 1); stamped docs (Tasks 2–3).
- Produces (new required named parameter on each method above): `{required FamilyScope scope}` — the scope of the **child being read**, not the viewer. `CouponPointsService.setPoints` keeps its signature; it reads the child's user doc once before the weekly-cap check to build the scope.
- `AttendanceCubit.getUserAttendanceHistory(UserModel user)` and `getVisitsForChild(UserModel child)` now take the model instead of an id.

- [ ] **Step 1: Write failing tests** (fake Firestore with stamped docs for child `c1` in `(X,M)` plus one mis-stamped `(Y,M)` doc for `c1`):
  - `attendance history excludes other-family docs` — `getAttendanceByUserIdStream('c1', scope: (X,M))` first emission has only the `(X,M)` docs.
  - `attendance by user and date respects scope` — returns the `(X,M)` record, never the `(Y,M)` one.
  - `visits by child respects scope`.
  - `weekly net manual points counts only scoped docs` — `(X,M)` +30 and `(Y,M)` +50 this week → `30`.
  - `transaction history respects scope`.
- [ ] **Step 2: Run** `flutter test test/family/scoped_reads_test.dart` — expected FAIL.
- [ ] **Step 3: Implement** by appending `.inFamily(scope)` to each query; update callers (they already hold the child `UserModel`). Add composite indexes to `firestore.indexes.json`:
  - `attendance`: `userId ASC, userClass ASC, userGender ASC, date ASC`
  - `pointsTransactions`: `userId ASC, userClass ASC, userGender ASC, createdAt DESC`
  - `visits`: `childId ASC, userClass ASC, userGender ASC, visitType ASC, date ASC`
- [ ] **Step 4: Verify** tests PASS; `flutter analyze` no new issues; `flutter test` overall no new failures vs `.baseline.txt`.
- [ ] **Step 5: Commit back.** Message: `feat(family): scope per-child reads to the child's family`.

---

### Task 5: Restamp a child's history when his class or gender changes

**Files:**
- Create: `lib/core/services/family_restamp_service.dart`
- Modify: `lib/core/repositories/users_reopsitory.dart` (`transferUsersToClass`)
- Modify: `lib/core/repositories/admin_repository.dart` (`updateUser`, when `userClass`/`class`/`gender` is in the update)
- Test: `test/family/family_restamp_test.dart`

**Interfaces:**
- Produces:
```dart
class FamilyRestampService {
  FamilyRestampService({FirebaseFirestore? firestore});
  /// Rewrites the stamp on all of [userId]'s attendance (userId), pointsTransactions (userId),
  /// visits (childId) and orders (userId → metadata.userClass/metadata.userGender).
  /// Skips docs already matching [scope]. Batches ≤ 400. Returns docs updated.
  Future<int> restampUser(String userId, FamilyScope scope);
}
```
- Callers run as elevated staff (transfer and edit-user screens are admin-only), so unscoped `where('userId'...)` queries are allowed by the rules.

- [ ] **Step 1: Write failing tests:**
  - `restamp moves all four collections` — child `c1` has 2 attendance, 2 tx, 1 visit, 1 order stamped `(X,M)`; `restampUser('c1', (Y,M))` returns 6 and every doc now reads `(Y,M)` (orders via `metadata.*`).
  - `restamp skips already-matching docs` — second call returns 0.
  - `transferUsersToClass restamps moved children` — after transfer of `[c1]` to `Y`, `c1`'s attendance reads `(Y, <c1's gender>)`.
  - `updateUser without class or gender change does not restamp` — docs unchanged.
- [ ] **Step 2: Run** `flutter test test/family/family_restamp_test.dart` — expected FAIL.
- [ ] **Step 3: Implement.** `transferUsersToClass` reads each moved user's `gender` (it already has the ids) and calls `restampUser` after its user batch commits. `updateUser` compares old vs new class/gender (read the doc first) and restamps only on change.
- [ ] **Step 4: Verify** tests PASS; analyzer clean.
- [ ] **Step 5: Commit back.** Message: `feat(family): restamp history when a child changes class or gender`.

---

### Task 6: Backfill script for legacy documents

**Files:**
- Create: `functions/lib/family_stamp.js` (pure logic)
- Create: `functions/backfill_family_stamps.js` (CLI; same `.env.supabase` loading and admin init as `backfill_order_classes.js`)
- Test: `functions/test/family_stamp.test.js` (`node --test`)

**Interfaces:**
```js
// family_stamp.js
function stampFromUser(userData)            // -> {userClass, userGender} | null (null if class empty)
function planUpdates(docs, usersById, ownerField)
  // docs: [{id, data}], ownerField: 'userId' | 'childId'
  // -> {updates: [{id, userClass, userGender}], alreadyOk, orphans, noClass}
module.exports = { stampFromUser, planUpdates };
```
CLI: `node functions/backfill_family_stamps.js [--dry-run] [--collection=attendance|pointsTransactions|visits]` (default all three; `visits` uses `childId`). Prints per-collection `updated / alreadyOk / orphans / noClass`, writes orphan ids to `functions/backfill_family_stamps.orphans.json`.

- [ ] **Step 1: Write failing tests:**
  - `stampFromUser trims and falls back to class` — `{class:' X ', gender:'M'}` → `{userClass:'X', userGender:'M'}`.
  - `stampFromUser null when no class`.
  - `planUpdates stamps missing and mismatched docs` — one unstamped, one stamped wrong, one correct → 2 updates, `alreadyOk: 1`.
  - `planUpdates counts orphans` — owner not in `usersById` → `orphans: 1`, no update.
  - `idempotent second run changes nothing` — apply the updates to the docs, plan again → 0 updates.
- [ ] **Step 2: Run** `cd functions && node --test test/` — expected FAIL.
- [ ] **Step 3: Implement** both files. CLI loads all users once into a map, pages each collection with `.orderBy('__name__').limit(1000)` + `startAfter`, commits batches of ≤ 400.
- [ ] **Step 4: Verify** `node --test test/` PASS; `node --check backfill_family_stamps.js`.
- [ ] **Step 5: Commit back.** Message: `feat(family): add backfill script for family stamps`.

---

### Task 7: Security rules, rules tests

**Files:**
- Modify: `firestore.rules` (`attendance`, `pointsTransactions`, `visits` blocks + helpers)
- Create: `test/firestore_rules/package.json`, `test/firestore_rules/rules.test.js`

**Rules (exact semantics):**
```
function isElevated() { return isAdmin() || (currentUserExists() && currentUserData().userType == 'SS'); }
function isFamilyServantOf(d) {
  return currentUserExists() && currentUserData().userType == 'SV'
    && currentUserData().userClass is string && currentUserData().userClass.size() > 0
    && d.userClass == currentUserData().userClass && d.userGender == currentUserData().gender;
}
```
- `attendance`: read = owner (`userId == auth.uid`) ‖ elevated ‖ `isFamilyServantOf(resource.data)`; create = elevated ‖ `isFamilyServantOf(request.resource.data)`; update = elevated ‖ (family on `resource.data` **and** `request.resource.data`); delete = elevated ‖ family on `resource.data`.
- `pointsTransactions`: same, owner field `userId`; create additionally keeps `isOwnCompetitionRewardTx(transactionId)`.
- `visits`: same, owner field `childId`.
- `isChurchStaff()` stays defined (other blocks use it).

- [ ] **Step 1: Write failing tests** in `rules.test.js` (seed users with `withSecurityRulesDisabled`: `sv1` SV `(X,M)`, `sv2` SV `(Y,M)`, `svEmpty` SV class `''`, `ss1` SS, `pr1` PR, `c1` CH `(X,M)`, `c2` CH `(Y,M)`; seed docs stamped accordingly plus one unstamped legacy doc for `c1`):
  - `servant reads own-family attendance query` — `sv1` query `where userClass==X, userGender==M` → succeeds.
  - `servant unfiltered attendance query denied` — `sv1` query with no family filter → fails.
  - `servant cannot read other family doc` — `sv1` get `c2`'s doc → fails.
  - `servant cannot create stamped for other family` — `sv1` create attendance `(Y,M)` → fails; `(X,M)` → succeeds; unstamped → fails.
  - `servant cannot restamp a doc into his family` — `sv1` update `c2`'s doc to `(X,M)` → fails.
  - `servant with empty class reads nothing` — `svEmpty` query `where userClass=='', userGender=='M'` → fails.
  - `child reads own history with family filter` — `c1` query `userId==c1, userClass==X, userGender==M` → succeeds.
  - `super servant and priest read everything` — unfiltered queries succeed for `ss1`, `pr1`.
  - `competition reward create still allowed for child` — keep the existing `isOwnCompetitionRewardTx` behavior.
  - Repeat read/create/denied cases for `pointsTransactions` and `visits` (`childId`).
- [ ] **Step 2: Run** `cd /home/claude/church && firebase emulators:exec --only firestore --project demo-church "npm --prefix test/firestore_rules test"` — expected FAIL on the servant-restriction cases (old rules allow all staff).
- [ ] **Step 3: Implement** the rules above.
- [ ] **Step 4: Verify** the same command — all PASS.
- [ ] **Step 5: Commit back** `firestore.rules` and `test/firestore_rules/*`. Message: `feat(rules): restrict servants to their own family`. **Do not deploy** — deployment follows the runbook below.

---

## Rollout runbook (user executes; order is mandatory)

1. `firebase deploy --only firestore:indexes` — wait until all indexes show **Enabled** in the console.
2. Normalise the users first: `node functions/backfill_family_stamps.js --users --dry-run`, review, then `node functions/backfill_family_stamps.js --users`. Then the collection backfill: `node functions/backfill_family_stamps.js --dry-run`, review counts and orphans, then without `--dry-run`. Orders: `node functions/backfill_order_classes.js`.
   **Gate before step 6:** the `--users` dry run must report **0 users with unparseable gender**. Fix those profiles by hand first (admin Edit-User screen, which also restamps their history), then re-run the dry run.
3. Release the app build containing Tasks 1–5; redeploy `submit-bible-quiz`.
4. Raise Remote Config `min_required_version` (already read by `VersionService`) to the new build's version so older builds must update.
5. After the bulk of staff have updated (check a day later), repeat: `--users` (dry run, then real), then the collection backfill (dry run, then real), and `node functions/backfill_order_classes.js` (catches docs written by old builds, users created by `bulk-create-users`, and orders of children moved by a super servant, whose orders restamp is skipped). Re-check the gate: 0 unparseable genders.
6. `firebase deploy --only firestore:rules`. (Task 8's users-rule hardening ships in this same deploy, so deploy rules **only after step 5** and its gate.)
7. Smoke test on a real servant account: open attendance for each type, record attendance, open a child's points history and visits — no `permission-denied`, no `failed-precondition` (missing index) in logs.

Rollback: redeploy the previous `firestore.rules` (kept in git); stamps are additive and harmless.

## Following plans
Phase 2 (coupon notification) will note from `send-notification/source/index.ts`: FCM `data` values must all be **strings**, include `inboxSaved: 'true'` to avoid a duplicate inbox entry, and resolve tokens from `fcmTokens`/`fcmToken`/legacy `fcm_token` like `SendNotificationScreen` does (the Edge Function itself does not read `fcm_token`).

---

### Task 8: Lock privilege and family fields on `users` (added during execution)

Added after Task 7's review: the existing `users` update rule lets any church staff (SS/SV) update any users doc — including their own `userType`, `isAdmin`, `storeAdmin`, `userClass`, `gender`. That is a pre-existing privilege escalation, and it lets a servant move himself into another family, which defeats Task 7.

**Files:**
- Modify: `firestore.rules` (`match /users/{userId}` update rule + a helper; `pointsTransactions` orderId create branch)
- Modify: `test/firestore_rules/rules.test.js`

**Protected fields:** `userType`, `isAdmin`, `storeAdmin`, `storeAdminClasses`, `curriculumClasses`, `userClass`, `class`, `gender`, `isActive`.

**Rules (exact semantics):**
```
function changesProtectedUserFields() {
  return request.resource.data.diff(resource.data).affectedKeys()
    .hasAny(['userType','isAdmin','storeAdmin','storeAdminClasses','curriculumClasses','userClass','class','gender','isActive']);
}
```
- `users` update: every existing allowed branch stays, but a branch that is NOT `isAdmin()` additionally requires `!changesProtectedUserFields()` — EXCEPT the existing self-service branch (`canSelfUpdateUser`) may keep whatever it already allows for the user's own doc only if an app flow needs it (profile completion). Audit first: grep every `users` write in `lib/` that sets a protected field and list who runs it; any flow run by non-admin staff that writes a protected field on *another* user is reported, not silently broken.
- `pointsTransactions` create orderId branch becomes `isStoreAdmin() && isChurchStaff() && request.resource.data.orderId is string`.

- [ ] **Step 1: Write failing tests:** `servant cannot change own userType`, `servant cannot set own isAdmin`, `servant cannot set own storeAdmin`, `servant cannot change own userClass or gender`, `servant cannot change a child's userClass`, `servant can still update a child's couponPoints`, `super servant cannot grant isAdmin`, `priest can change userClass and userType`, `non-staff store admin cannot create orderId tx`, plus one test per legitimate self-service flow found in the audit (e.g. profile completion still works).
- [ ] **Step 2: Run** the rules suite — new tests FAIL on current rules.
- [ ] **Step 3: Implement** the rules.
- [ ] **Step 4: Run** the full rules suite — all PASS (Task 7's 55 tests included).
- [ ] **Step 5: Commit** `fix(rules): only admins can change user roles and family fields`.
