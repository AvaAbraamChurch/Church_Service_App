# Phase 2 — Coupon Notification Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every manual coupon addition or deduction saved to the server sends the child a push + inbox notification ("تم إضافة/خصم N كوبون" with the reason and new balance), and tapping it opens the child's coupon history.

**Architecture:** A small `CouponNotifier` builds the message and sends it through the existing `NotificationService.createUserNotification` → Supabase `send-notification` path, with device tokens resolved client-side by a helper shared with `SendNotificationScreen`. `CouponPointsService.setPoints` and `PointsSyncService` call it fire-and-forget after a successful server write. A `CouponNotificationRouter` opens `PointsHistoryScreen` from a push tap, a local-notification tap, or the inbox.

**Tech Stack:** Flutter 3 / Dart ^3.8.1, cloud_firestore ^6.0.3, firebase_messaging, flutter_local_notifications, fake_cloud_firestore (tests), Supabase Edge Function `send-notification` (unchanged).

**Spec:** `docs/superpowers/specs/2026-11-11-family-scope-coupons-stats-design.md` §2 (incl. §2.4 findings from `send-notification`).

## Global Constraints

- Notify only for `MANUAL_ADDITION` / `MANUAL_DEDUCTION` actually written to Firestore. Never for `ADDITION`, `DEDUCTION` (orders), cashback, competition, bible session/quiz rewards.
- Title exactly `🎟️ تم إضافة {n} كوبون` (addition) / `🎟️ تم خصم {n} كوبون` (deduction); `{n}` = absolute delta as an integer.
- Body exactly `السبب: {reason} • رصيدك الآن: {newBalance}`; when the trimmed reason is empty, body is `رصيدك الآن: {newBalance}`.
- Notification `type`: `coupon_update`.
- `data` values are ALL strings: `{'screen': 'points_history', 'points': '<signed delta>', 'reason': '<reason>', 'newBalance': '<int>', 'inboxSaved': 'true'}`. (`inboxSaved: 'true'` prevents a duplicate inbox entry; non-string values make FCM reject the push.)
- Tokens: union of `fcmTokens` (array) + `fcmToken`; only if empty, legacy `fcm_token` — same rule as `SendNotificationScreen._fetchTokens`.
- A notification failure must never fail, delay, or roll back a coupon write. Calls are `unawaited`, errors only logged.
- Delta 0 → no notification.
- Preserve each file's existing line endings; new files LF. Commits are local in the mirror; the controller copies files to the device.

## Review Focus

1. **Bulk award to 30 children** — expected: 30 separate notifications, each with that child's own balance; the bulk call returns as fast as before. Pinned by Task 2 test `bulk sends one notification per successful child`.
2. **Coupon write saved offline** — expected: no notification at save time; exactly one after `PointsSyncService` syncs it, with the balance at sync time. Pinned by Task 2 tests `offline setPoints does not notify` and `sync notifies with synced balance`.
3. **Edge function down / no API key / no tokens** — expected: coupons still saved, no exception surfaces to the UI. Pinned by Task 2 test `notifier failure does not fail setPoints`.
4. **Weekly cap rejection or insufficient balance** — expected: nothing written, nothing sent. Pinned by Task 2 test `rejected setPoints does not notify`.
5. **Child taps the push while logged out or on a different account** — expected: no crash; the router opens history only when the signed-in user is the notification's recipient, otherwise it does nothing. Pinned by Task 3 test `router ignores when signed-in user differs`.

---

### Task 1: `CouponNotifier` and the shared token helper

**Files:**
- Create: `lib/core/utils/fcm_tokens.dart`
- Create: `lib/core/services/coupon_notifier.dart`
- Modify: `lib/core/services/notification_service.dart` (`createUserNotification` gains `List<String>? fcmTokens`, passed through to `createNotificationViaEdge`)
- Modify: `lib/modules/Notifications/send_notification_screen.dart` (`_fetchTokens` uses `tokensFromUserData`; behavior unchanged)
- Test: `test/coupons/coupon_notifier_test.dart`

**Interfaces — Produces:**
```dart
// fcm_tokens.dart
List<String> tokensFromUserData(Map<String, dynamic> data);

// coupon_notifier.dart
typedef CouponPushSender = Future<void> Function({
  required String userId, required String title, required String body,
  required Map<String, String> data, required String type, List<String>? fcmTokens});

class CouponNotifier {
  CouponNotifier({FirebaseFirestore? firestore, CouponPushSender? sender});
  // default sender wraps NotificationService().createUserNotification, created lazily on first send
  static ({String title, String body}) compose({required int delta, required String reason, required int newBalance});
  static Map<String, String> payload({required int delta, required String reason, required int newBalance});
  /// Reads users/{userId} for tokens, then sends. Never throws (logs instead). No-op when delta == 0.
  Future<void> notify({required String userId, required int delta, required String reason, required int newBalance});
}
```

- [ ] **Step 1: Write failing tests:**
  - `compose addition` — `(delta: 5, reason: 'القداس', newBalance: 45)` → title `🎟️ تم إضافة 5 كوبون`, body `السبب: القداس • رصيدك الآن: 45`.
  - `compose deduction uses absolute value` — `delta: -3` → title `🎟️ تم خصم 3 كوبون`.
  - `compose empty reason` — reason `'  '` → body `رصيدك الآن: 45`.
  - `payload is all strings` — every value `is String`; equals `{'screen':'points_history','points':'-3','reason':'سلوك','newBalance':'12','inboxSaved':'true'}`.
  - `tokensFromUserData union and legacy fallback` — `{fcmTokens:['a','',1], fcmToken:'b'}` → `['a','b']` (any order); `{fcm_token:'z'}` → `['z']`; `{fcmTokens:['a'], fcm_token:'z'}` → `['a']`.
  - `notify sends via sender with tokens` — fake Firestore user `c1` with `fcmTokens:['t1']`; fake sender records the call → userId `c1`, type `coupon_update`, fcmTokens `['t1']`, data from `payload`.
  - `notify delta 0 sends nothing`.
  - `notify swallows sender errors` — sender throws → `notify` completes normally.
- [ ] **Step 2: Run** `flutter test test/coupons/coupon_notifier_test.dart` — expected FAIL (missing files).
- [ ] **Step 3: Implement** to the interfaces. Refactor `SendNotificationScreen._fetchTokens` to call `tokensFromUserData`.
- [ ] **Step 4: Run** the test file — PASS; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(coupons): add CouponNotifier and shared FCM token helper`.

---

### Task 2: Send the notification after manual coupon writes

**Files:**
- Modify: `lib/core/services/coupon_points_service.dart` (constructor gains `CouponNotifier? notifier`; `setPoints` notifies after the server transaction succeeds — the transaction already knows the new balance)
- Modify: `lib/core/services/points_sync_service.dart` (constructor gains `CouponNotifier? notifier`; after a pending `MANUAL_ADDITION`/`MANUAL_DEDUCTION` syncs, notify with the balance written by that sync)
- Modify: existing tests under `test/family/` that construct these services → pass a no-op/fake notifier so no real `NotificationService` is created in tests
- Test: `test/coupons/coupon_notification_wiring_test.dart`

**Interfaces:**
- Consumes: `CouponNotifier.notify(...)` (Task 1).
- Produces: `CouponPointsService({..., CouponNotifier? notifier})`, `PointsSyncService({..., CouponNotifier? notifier})`. Default notifier constructed lazily (must not touch `FirebaseAuth.instance` / `NotificationService` at construction).

- [ ] **Step 1: Write failing tests** (FakeFirebaseFirestore, fake connectivity as in `test/family/points_stamping_test.dart`, a recording fake notifier):
  - `setPoints addition notifies once with new balance` — user `couponPoints: 40`, `setPoints('c1', 5, 'القداس', 'sv1')` → one call `(c1, 5, 'القداس', 45)`.
  - `setPoints deduction notifies with negative delta`.
  - `rejected setPoints does not notify` — weekly cap exceeded → `CouponWeeklyLimitException`, zero calls; insufficient balance deduction → zero calls.
  - `offline setPoints does not notify` — connectivity none → saved locally, zero calls.
  - `sync notifies with synced balance` — pending manual +5 for a user at 40 → after sync, one call with `newBalance: 45`.
  - `sync does not notify non-manual pending items` (if the queue can hold them; otherwise assert by type filter in a unit-level check).
  - `bulk sends one notification per successful child` — `bulkSetPoints` for 3 children, one of them over the cap → exactly 2 calls, each with that child's balance.
  - `notifier failure does not fail setPoints` — notifier throws → `setPoints` completes and the tx doc exists.
- [ ] **Step 2: Run** `flutter test test/coupons/coupon_notification_wiring_test.dart` — FAIL.
- [ ] **Step 3: Implement** with `unawaited(notifier.notify(...))` after the successful write, in both services. Update existing test constructions.
- [ ] **Step 4: Run** `flutter test test/coupons test/family` — PASS; full `flutter test` once (only `test/bible_test.dart` may fail — mirror asset); `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(coupons): notify the child after manual coupon changes`.

---

### Task 3: Open coupon history from the notification

**Files:**
- Create: `lib/core/services/coupon_notification_router.dart`
- Modify: `lib/main.dart` (global `navigatorKey` on `MaterialApp`; `FirebaseMessaging.onMessageOpenedApp` + `getInitialMessage()` → router; `showLocalNotification` sets payload `coupon_update` for that type; the local-notification `onDidReceiveNotificationResponse` → router)
- Modify: `lib/modules/Notifications/notifications_screen.dart` (`coupon_update` gets its own icon/color in the existing type switches; the details sheet shows a "عرض سجل الكوبونات" button that calls the router)
- Test: `test/coupons/coupon_notification_router_test.dart`

**Interfaces — Produces:**
```dart
class CouponNotificationRouter {
  CouponNotificationRouter({required GlobalKey<NavigatorState> navigatorKey,
      FirebaseFirestore? firestore, FirebaseAuth? auth});
  static bool isCouponUpdate(Map<String, dynamic> data); // data['type']=='coupon_update' || data['screen']=='points_history'
  /// Opens PointsHistoryScreen for the signed-in user (childId = uid, childName = full name,
  /// scope = FamilyScope.fromUserData(users/{uid})). Does nothing when not a coupon update,
  /// when nobody is signed in, or when data['userId'] is present and differs from the uid.
  Future<void> open(Map<String, dynamic> data);
}
```

- [ ] **Step 1: Write failing tests** (widget tests with a `MaterialApp(navigatorKey: key)`, FakeFirebaseFirestore, `firebase_auth_mocks` only if already a dependency — otherwise inject a `String? Function() currentUid` instead of `FirebaseAuth`, and say so in the report):
  - `isCouponUpdate` true for `{'type':'coupon_update'}` and `{'screen':'points_history'}`, false for `{'type':'message'}`.
  - `router opens PointsHistoryScreen for signed-in child` — after `open(...)` + `pumpAndSettle`, `find.byType(PointsHistoryScreen)` finds one, with `childId == uid`.
  - `router ignores non-coupon data`.
  - `router ignores when signed-in user differs` — `data['userId']='other'` → no navigation.
  - `router ignores when signed out`.
- [ ] **Step 2: Run** `flutter test test/coupons/coupon_notification_router_test.dart` — FAIL.
- [ ] **Step 3: Implement** the router and wire the four entry points (push tap, cold-start push, local notification tap, inbox details button).
- [ ] **Step 4: Run** `flutter test test/coupons` — PASS; full `flutter test` once; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(coupons): open coupon history from the notification`.

---

## Manual check (user, after the app build)
On a test child account: a servant adds 5 coupons from the Mass attendance screen → the child's phone shows `🎟️ تم إضافة 5 كوبون` once (not twice in the inbox); tapping it opens the coupon history. Repeat with a deduction, and once with the servant's phone offline then back online.
