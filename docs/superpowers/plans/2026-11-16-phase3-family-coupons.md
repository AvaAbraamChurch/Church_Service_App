# Phase 3 — Family Coupons Card Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A "كوبونات المخدومين" card on the attendance home screens opens a screen where a servant sees his family's children with their coupon balances, adds or deducts coupons for one child or many with a reason, and sees each child's recent coupon history.

**Architecture:** `CouponPointsService` first learns to report business-rule failures (weekly cap, insufficient balance, unknown child) instead of silently queueing them as offline. A `FamilyCouponsCubit` owns the data (family choice, children, weekly totals, history, adjustments) on top of existing repositories. A thin `FamilyCouponsScreen` + bottom sheet render it; the three attendance home views get a new "الكوبونات" section.

**Tech Stack:** Flutter 3 / Dart ^3.8.1, flutter_bloc (Cubit), cloud_firestore ^6.0.3, fake_cloud_firestore (tests).

**Spec:** `docs/superpowers/specs/2026-11-11-family-scope-coupons-stats-design.md` §3 (Phase 1 family scope and Phase 2 notifications are in place).

## Global Constraints

- Family = same `userClass` and `gender`. Children = users with `userType == 'CH'` in that family, via `UsersRepository.getUsersByMultipleTypes(userClass, ['CH'], gender)`.
- Who sees which families: servant (`SV`) — only his own, no picker; super servant (`SS`) — families of his own gender; priest (`PR`) / `isAdmin` — every family. Families are the distinct (`userClass`, `gender`) pairs among `CH` users (empty class excluded).
- Weekly cap: `CouponPointsService.weeklyManualCouponCap` (100); week starts Friday (`CouponPointsService.weekStartFriday()`).
- Reads of `pointsTransactions` must carry the family filter (`.inFamily(scope)`), or Phase 1 rules reject them.
- All writes go through `CouponPointsService.setPoints` / `bulkSetPoints` (cap, stamping, notification, offline queue come for free). `adjustedBy` = the acting user's id.
- UI strings (exact):
  - Section title `الكوبونات`; card title `كوبونات المخدومين`; card subtitle `إضافة وخصم الكوبونات وسجل الحركات`.
  - Sheet toggle `إضافة` / `خصم`; quick amounts `5`, `10`, `20`; reason chips `القداس`, `مدارس الأحد`, `الألحان`, `درس الكتاب`, `سلوك`; free-text label `سبب آخر`; save button `حفظ`. Reason is required (chip or text).
  - Errors: weekly cap → `وصل للحد الأسبوعي — المتبقي {r} كوبون`; insufficient → `الرصيد لا يكفي للخصم`; unknown child → `تعذر العثور على المخدوم`.
  - Offline banner: `سيتم الحفظ والمزامنة عند عودة الاتصال`.
  - Bulk summary: `تم لـ {ok}`, then `، و{cap} وصلوا للحد الأسبوعي` if cap > 0, then `، و{fail} فشلوا` if fail > 0.
  - Summary card labels: `إجمالي الكوبونات`, `عدد المخدومين`, `الموزع هذا الأسبوع`. Multi-select: `تحديد`, `تحديد الكل`, `إلغاء`. Search hint `ابحث بالاسم`. History header `آخر الحركات`.
- Preserve each file's line endings; new files LF. Commits are local; the controller copies files to the device.

## Review Focus

1. **Deduction larger than the balance** — expected: nothing written or queued, the servant sees `الرصيد لا يكفي للخصم`. Pinned by Task 1 test `deduction beyond balance throws and queues nothing`.
2. **Real network drop mid-save** — expected: still queued for later sync (existing behavior), not reported as a rule error. Pinned by Task 1 test `transaction timeout still queues`.
3. **Servant whose profile has no class** — expected: empty screen with a clear message, no crash, no query without a family filter. Pinned by Task 2 test `incomplete servant scope yields empty state`.
4. **Bulk action on 30 children where some hit the cap** — expected: the rest are saved; the summary counts each reason correctly. Pinned by Task 1 test `bulk reports reasons per child` and Task 2 test `bulk summary counts`.
5. **Two servants editing the same child at once** — expected: balances shown after an action are re-read from the server, not computed locally. Pinned by Task 2 test `balances reload after adjust`.

---

### Task 1: Report coupon rule failures instead of queueing them

**Files:**
- Modify: `lib/core/services/coupon_points_service.dart`
- Test: `test/coupons/coupon_rules_test.dart`

**Interfaces — Produces:**
```dart
class CouponInsufficientBalanceException implements Exception { final int balance; final int requested; }
class CouponChildNotFoundException implements Exception { final String userId; }
// setPoints: unchanged signature. Online path: reads users/{userId} first (both signs);
//   missing doc → CouponChildNotFoundException; balance + delta < 0 → CouponInsufficientBalanceException;
//   cap rule unchanged (CouponWeeklyLimitException). These three are rethrown, never queued.
//   The in-transaction checks throw the same typed exceptions and are rethrown too.
//   Any other failure (timeout, network, FirebaseException other than permission-denied) → queued as today.
//   permission-denied → rethrown (not queued: it will never succeed on sync).
// bulkSetPoints: same return map as today PLUS
//   'failureReasons': Map<String, String>  // userId → 'weekly_limit' | 'insufficient_balance' | 'not_found' | 'permission_denied' | 'error'
```

- [ ] **Step 1: Write failing tests** (FakeFirebaseFirestore, online connectivity fake, no-op notifier — see `test/coupons/coupon_notification_wiring_test.dart`):
  - `deduction beyond balance throws and queues nothing` — balance 3, `setPoints('c1', -5, ...)` → throws `CouponInsufficientBalanceException(balance: 3, requested: -5)`; local pending queue empty; balance still 3.
  - `unknown child throws not found` — no user doc → `CouponChildNotFoundException`; queue empty.
  - `weekly cap still throws` — existing behavior kept.
  - `transaction timeout still queues` — make the transaction step fail with a `TimeoutException` (inject or simulate) → no throw, one pending item.
  - `bulk reports reasons per child` — `[ok, capped, poor, missing]` → `successCount 1`, `failCount 3`, `failureReasons == {capped: 'weekly_limit', poor: 'insufficient_balance', missing: 'not_found'}`.
- [ ] **Step 2: Run** `flutter test test/coupons/coupon_rules_test.dart` — FAIL.
- [ ] **Step 3: Implement.** Check existing callers (`servant_view.dart`, `super_servant_view.dart`, `attendance_type_screen.dart`, `priest_view.dart`, `cart_screen.dart`) still compile and that their existing `catch` shows a message; where a caller already special-cases `CouponWeeklyLimitException`, add the same style of message for the two new exceptions using the exact strings above.
- [ ] **Step 4: Run** `flutter test test/coupons test/family` — PASS; full `flutter test` once; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `fix(coupons): report rule failures instead of queueing them`.

---

### Task 2: `FamilyCouponsCubit`

**Files:**
- Create: `lib/core/blocs/coupons/family_coupons_cubit.dart`, `lib/core/blocs/coupons/family_coupons_state.dart`
- Modify: `firestore.indexes.json` (composite index `pointsTransactions`: `userClass ASC, userGender ASC, createdAt ASC`)
- Test: `test/coupons/family_coupons_cubit_test.dart`

**Interfaces — Produces:**
```dart
class FamilyOption { final FamilyScope scope; String get label; } // label = '<class> — بنين' / '<class> — بنات'
class ChildCoupons { final UserModel child; final int balance; final int weeklyGiven; int get weeklyRemaining; }
class CouponHistoryEntry { final DateTime createdAt; final int points; final String reason; final String adjustedByName; }
class AdjustResult { final int ok; final int capped; final int insufficient; final int failed; final bool queuedOffline; String get message; } // message per Global Constraints
class FamilyCouponsState { // single immutable state with copyWith
  final bool loading; final List<FamilyOption> families; final FamilyOption? selected;
  final List<ChildCoupons> children; final String query; final Set<String> selectedIds;
  final bool selecting; final String? error; final bool offline;
  int get totalCoupons; int get childCount; int get weeklyDistributed; List<ChildCoupons> get visible; // filtered by query (case/diacritics-insensitive contains on fullName)
}
class FamilyCouponsCubit extends Cubit<FamilyCouponsState> {
  FamilyCouponsCubit({required UserModel viewer, FirebaseFirestore? firestore,
      UsersRepository? users, CouponPointsService? points, Future<bool> Function()? isOnline});
  Future<void> load();                         // families for the viewer, select the first (servant: his own)
  Future<void> selectFamily(FamilyOption f);   // children + one family-wide weekly query
  void search(String q); void toggleSelecting(); void toggleChild(String id); void selectAll();
  Future<AdjustResult> adjust({required List<String> childIds, required int delta, required String reason});
  Future<List<CouponHistoryEntry>> history(String childId, {int limit = 20});
}
```
Weekly totals: ONE query per family — `pointsTransactions.inFamily(scope).where('createdAt', isGreaterThanOrEqualTo: weekStartFriday())` — summing `MANUAL_ADDITION` / `MANUAL_DEDUCTION` points per `userId`. History names: resolve `adjustedBy` ids to `fullName` with one `users` read per distinct id (cache in the cubit); unknown → `—`.

- [ ] **Step 1: Write failing tests** (FakeFirebaseFirestore seeded with users and transactions; online fake):
  - `servant sees only his family` — SV `(X,M)`; children in `(X,M)`, `(X,F)`, `(Y,M)` → `families.length == 1`, children only `(X,M)`.
  - `super servant sees families of his gender` — SS `M` → families `(X,M)`, `(Y,M)`; never `F`.
  - `priest sees all families` — 3 families.
  - `incomplete servant scope yields empty state` — SV with class `''` → no families, `children` empty, `error` set; no query issued without a family filter (assert via the fake's data access or by structure).
  - `weekly totals per child` — this week +10, -3 for c1; last week +50 → `weeklyGiven == 7`, `weeklyRemaining == 93`; `weeklyDistributed` sums children.
  - `search filters by name` — query `'مار'` keeps matching names only.
  - `bulk summary counts` — adjust 3 children where 1 is over cap → `AdjustResult(ok: 2, capped: 1)`, `message == 'تم لـ 2، و1 وصلوا للحد الأسبوعي'`.
  - `balances reload after adjust` — after `adjust`, a balance changed in Firestore by another writer appears in state.
  - `history resolves servant names` — entries newest first, `adjustedByName` from `users/{id}.fullName`, unknown id → `—`, max 20.
  - `offline adjust reports queued` — online fake false → `queuedOffline == true`, `state.offline == true`.
- [ ] **Step 2: Run** `flutter test test/coupons/family_coupons_cubit_test.dart` — FAIL.
- [ ] **Step 3: Implement** to the interfaces; add the index.
- [ ] **Step 4: Run** `flutter test test/coupons` — PASS; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(coupons): add FamilyCouponsCubit`.

---

### Task 3: Family coupons screen and the home card

**Files:**
- Create: `lib/modules/Coupons/family_coupons_screen.dart`, `lib/modules/Coupons/widgets/coupon_adjust_sheet.dart`, `lib/modules/Coupons/widgets/child_coupon_tile.dart`, `lib/modules/Coupons/widgets/family_coupons_summary.dart`
- Modify: `lib/modules/Attendance/servant_home_view.dart`, `lib/modules/Attendance/super_servant_home_View.dart`, `lib/modules/Attendance/priest_home_view.dart` (new section `الكوبونات` between the attendance types and the communication section, one card `كوبونات المخدومين` that pushes `FamilyCouponsScreen(viewer: currentUser)`; same "loading your data" guard as the send-notification card when the user isn't loaded)
- Test: `test/coupons/coupon_adjust_sheet_test.dart`

**Interfaces:**
- Consumes: `FamilyCouponsCubit` (Task 2).
- Produces: `FamilyCouponsScreen({required UserModel viewer})`; `CouponAdjustSheet({required String title, int? remainingThisWeek, int? balance, required Future<List<CouponHistoryEntry>> Function()? loadHistory, required void Function(int delta, String reason) onSubmit})` — pure widget, no Firebase.

Screen layout: family dropdown (hidden for SV) → summary card (3 numbers) → search field → offline banner when `state.offline` → list of `ChildCouponTile` (name, balance, `المتبقي هذا الأسبوع: {r}`) → app-bar action `تحديد` toggles multi-select with `تحديد الكل` / `إلغاء` and a bottom button that opens the sheet for all selected. Tapping a tile opens the sheet for that child with its history. After submit: SnackBar with `AdjustResult.message`, or the exact error string from Global Constraints. Use the app's existing scaffold/colors (`ThemedScaffold`, `AppColors`) like neighbouring screens; RTL.

- [ ] **Step 1: Write failing widget tests** for `CouponAdjustSheet` (wrap in `MaterialApp` + `Directionality(rtl)`):
  - `save disabled until amount and reason` — no amount → disabled; amount but no reason → disabled.
  - `quick amount and chip submit addition` — tap `10`, tap `القداس`, tap `حفظ` → `onSubmit(10, 'القداس')`.
  - `deduction submits negative` — toggle `خصم`, type `3`, type `سبب آخر` text `تأخير` → `onSubmit(-3, 'تأخير')`.
  - `addition over remaining shows warning and blocks` — `remainingThisWeek: 4`, amount `5` → shows `وصل للحد الأسبوعي — المتبقي 4 كوبون`, save disabled.
  - `deduction over balance blocks` — `balance: 2`, `خصم` `5` → shows `الرصيد لا يكفي للخصم`, save disabled.
  - `history renders entries` — two entries → both reasons visible under `آخر الحركات`.
- [ ] **Step 2: Run** `flutter test test/coupons/coupon_adjust_sheet_test.dart` — FAIL.
- [ ] **Step 3: Implement** the sheet, tile, summary, screen, and the three home-view cards.
- [ ] **Step 4: Run** `flutter test test/coupons` — PASS; full `flutter test` once; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(coupons): family coupons screen and attendance card`.

---

## Manual check (user, on a device)
As a servant: open Attendance → `كوبونات المخدومين`; only your family shows. Add 5 to one child (child gets the Phase 2 notification), deduct more than a child has (error, nothing saved), select 3 children and add 10 (summary SnackBar). As a super servant and a priest: switch families with the dropdown. Deploy the new index (`firebase deploy --only firestore:indexes`) before testing.
