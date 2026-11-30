# Phase 4 — Store: Family Orders Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A servant (`SV`) with store access sees, counts, and manages only his own family's orders in the store dashboard, and Firestore rules enforce it.

**Architecture:** Orders already carry `metadata.userClass` / `metadata.userGender`. Add a family-scoped orders stream, use it in the dashboard's overview and orders tabs when the viewer is a servant, and restrict the `orders` rules (and the store-refund branch of `pointsTransactions`) to the servant's family.

**Tech Stack:** Flutter 3 / Dart ^3.8.1, cloud_firestore ^6.0.3, fake_cloud_firestore, Firestore rules + `@firebase/rules-unit-testing` suite in `test/firestore_rules/`.

**Spec:** `docs/superpowers/specs/2026-11-11-family-scope-coupons-stats-design.md` §4. Phase 1 (`FamilyScope`, `inFamily`, rules helpers `isElevated()`, `isFamilyServantOf(d)`) is in place.

## Global Constraints

- Store access is unchanged: dashboard opens for `storeAdmin == true` with PR/SS/SV (`profile_screen.dart`). Servants without `storeAdmin` get nothing new.
- Servant view: orders where `metadata.userClass == viewer.userClass` AND `metadata.userGender == viewer.gender` only, via `FamilyScope.restrictionFor(viewer)` + `inFamily(scope, classField: 'metadata.userClass', genderField: 'metadata.userGender')`. Gender filter UI hidden for servants. Products tab unchanged.
- PR / SS / `isAdmin`: unchanged (all orders, existing gender filter).
- Overview numbers (counts, pending, revenue) computed from the same stream the viewer is allowed to see.
- Rules:
  - `orders` read: owner (`userId == uid`) ‖ `isAdmin()` ‖ (`isStoreAdmin()` && (`isElevated()` ‖ `isFamilyServantOf(resource.data.get('metadata', {}))`)).
  - `orders` update/delete: `isAdmin()` ‖ (`isStoreAdmin()` && (`isElevated()` ‖ (family on `resource.data.metadata` AND on `request.resource.data.metadata`))).
  - `orders` create unchanged.
  - `pointsTransactions` create store branch becomes: `isStoreAdmin() && isChurchStaff() && request.resource.data.orderId is string && (isElevated() || isFamilyServantOf(request.resource.data))`.
- Preserve line endings; commits local; the controller copies files to the device. Never deploy.

## Review Focus

1. **Order placed before class stamping (no metadata)** — expected: invisible to servants, visible to PR/SS; `backfill_order_classes.js` fixes it. Pinned by Task 2 test `servant cannot read unstamped order`.
2. **Servant tries to move an order into his family by editing metadata** — expected: denied. Pinned by Task 2 test `servant cannot restamp order metadata`.
3. **Servant cancels a family order (refund tx for the buyer)** — expected: allowed end-to-end (order update + refund `pointsTransactions` create). Pinned by Task 2 test `store servant refunds family order`.
4. **Servant with empty class** — expected: no orders, no rejected query. Pinned by Task 1 test `incomplete servant scope shows no orders`.
5. **Super servant with store access** — expected: still all orders. Pinned by Task 2 test `store super servant reads all orders`.

---

### Task 1: Family-scoped orders in the store dashboard

**Files:**
- Modify: `lib/core/repositories/order_repository.dart` (add `Stream<List<OrderModel>> watchFamilyOrders(FamilyScope scope)`, ordered by `createdAt` desc)
- Modify: `lib/modules/Store/admin_dashboard.dart` (overview tab ~line 233 and `_AdminOrdersTab` ~line 2231 use `watchFamilyOrders` when `FamilyScope.restrictionFor(currentUser) != null`; incomplete scope → empty list with message `بيانات أسرتك غير مكتملة`; gender dropdown hidden for servants)
- Modify: `firestore.indexes.json` (`orders`: `metadata.userClass ASC, metadata.userGender ASC, createdAt DESC`)
- Test: `test/store/family_orders_test.dart`

- [ ] **Step 1: Write failing tests** (FakeFirebaseFirestore): `watchFamilyOrders returns only family orders, newest first` (orders `(X,M)` ×2, `(X,F)`, `(Y,M)`, one without metadata → 2, desc by createdAt); `incomplete servant scope shows no orders` (extract the stream-choice logic into a small testable function, e.g. `ordersStreamFor(UserModel viewer, OrderRepository repo)` returning an empty stream for an incomplete servant scope and `watchAllOrders()` for elevated viewers; assert both).
- [ ] **Step 2: Run** `flutter test test/store/family_orders_test.dart` — FAIL.
- [ ] **Step 3: Implement**; wire the dashboard.
- [ ] **Step 4: Run** `flutter test test/store` — PASS; full `flutter test` once; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(store): servants see only their family's orders`.

### Task 2: Orders rules

**Files:**
- Modify: `firestore.rules` (`match /orders/{orderId}`, `pointsTransactions` store branch)
- Modify: `test/firestore_rules/rules.test.js`

- [ ] **Step 1: Write failing tests:** `store servant reads family order`; `store servant cannot read other-family order`; `servant cannot read unstamped order`; `store servant lists family orders with metadata filters` (query with both `metadata.*` equality filters succeeds; unfiltered fails); `non-store servant cannot read family order`; `store super servant reads all orders`; `store servant updates family order status`; `servant cannot restamp order metadata` (update setting metadata to his family on an other-family order → fails); `store servant refunds family order` (order update + tx create with orderId stamped buyer family → both succeed); `store servant cannot create refund tx for other-family buyer`; `owner still reads own order`; existing tests stay green.
- [ ] **Step 2: Run** `cd /home/claude/church && firebase emulators:exec --only firestore --project demo-church "npm --prefix test/firestore_rules test"` — new servant-restriction tests FAIL.
- [ ] **Step 3: Implement** the rules per Global Constraints.
- [ ] **Step 4: Run** the suite — all PASS.
- [ ] **Step 5: Commit** `feat(rules): servants manage only their family's orders`.

## Rollout
Order matters; servant users docs and existing order stamps must be canonical before the rules are deployed:
1. `node functions/backfill_family_stamps.js --users` must already have run (normalised servant/buyer users docs). The rules and the servant query both depend on it, and the order backfill reads the buyers' users docs.
2. `node functions/backfill_order_classes.js --dry-run`, review (restamped / cleaned / orphan / classless / no-usable-stamp counts), then run it for real. It is idempotent: orders follow the buyer's current canonical family and raw stamps (`'male'`, `'ذكر'`, untrimmed class) are rewritten.
3. Deploy `firestore:indexes`.
4. Release the app (cart now stamps `FamilyScope.fromUserData(...).stampFields`).
5. Re-run `node functions/backfill_order_classes.js` to catch orders written by old builds between steps 2 and 4.
6. Deploy rules.

Known/accepted: a refund of an order whose stamp no longer matches the buyer's current family (e.g. transferred by a non-store SS) can be denied for the old-family servant; PR/SS can still cancel, and re-running the backfill realigns it.
