# Phase 5 — Family Statistics Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A redesigned statistics screen, reachable by servants for their own family (and by super servants / priests for any family they can see), showing one month at a time: KPI cards, a weekly stacked bar chart per attendance type, children needing a visit, top 5 coupon earners, and a colored detail table with PDF export.

**Architecture:** A pure `StatisticsCalculator` turns one family's children + one month's attendance/visits/coupon transactions into a view model (fully unit-tested). A `StatisticsCubit` loads that data with family-scoped queries (Phase 1 rules) and handles month/family navigation. The screen is a thin set of widgets; the old 50KB `lib/modules/Admin/statistics/statistics_screen.dart` is replaced.

**Tech Stack:** Flutter 3 / Dart ^3.8.1, flutter_bloc, cloud_firestore ^6.0.3, `fl_chart` (new dependency), existing `pdf` ^3.11.1 + `printing` ^5.13.4, `url_launcher` ^6.3.2, fake_cloud_firestore.

**Spec:** `docs/superpowers/specs/2026-11-11-family-scope-coupons-stats-design.md` §5 (+ user request: navigate to any past month).

## Global Constraints

- Attendance types (exact `attendanceType` values from `lib/core/constants/strings.dart`): `القداس` (holyMass), `مدارس الأحد` (sunday), `الحان` (hymns), `درس الكتاب` (bibleClass). Colors: `0xFF0D9488`, `0xFF0EA5E9`, `0xFF8B5CF6`, `0xFFF59E0B` respectively.
- Present = status `P` or `L` (`AttendanceStatus.present` / `late`). Absent records exist (status `A`) — they are not attendance.
- Family = (`userClass`, `gender`); children = `CH` users of the family. Family visibility: SV own only; SS own gender; PR/`isAdmin` all — reuse the family-options logic from Phase 3 (`FamilyCouponsCubit`); extract it into a shared function if it isn't already (`List<FamilyOption> familyOptionsFor(UserModel viewer, List<UserModel> children)`), don't duplicate it.
- Priest only: a user-type toggle `المخدومين` / `الخدام` (SV users of the family) — default `المخدومين`. Others always see children only.
- Month: `‹ نوفمبر 2026 ›` (Arabic month names), forward arrow disabled on the current month; tapping the label opens a picker listing months from the family's earliest attendance record to the current month.
- Every query carries the family filter (`.inFamily(scope)`); queries are bounded to the selected month (needs-visit may read up to 20 days before month start).
- Definitions (calculator):
  - service days of type t = distinct calendar days in the month with any family record of type t.
  - attendance rate = present records / (children × Σ service days over the 4 types); `—` when the denominator is 0. Shown as `NN%`.
  - most attended type = type with most present records (ties: order above). lowest child = fewest present records (ties: name ascending); hidden when no children.
  - weeks = day buckets 1–7, 8–14, 15–21, 22–28, 29–end (`أسبوع 1` … `أسبوع 5`); bar value = present records of each type in the bucket.
  - needs visit = children with 0 present records in the 21 days ending at min(today, month end), only if the family had ≥1 service day in that window.
  - top coupons = net `MANUAL_ADDITION` − `MANUAL_DEDUCTION` per child in the month, top 5 with net > 0, ties by name.
  - table row = per child: present count per type + visit count in the month.
- UI strings (exact): KPI labels `نسبة الحضور`, `عدد المخدومين`, `أكثر نوع حضور`, `أقل حضور`; section titles `الحضور الأسبوعي`, `محتاجين افتقاد`, `أعلى 5 في الكوبونات`, `التفاصيل`; buttons `اتصال`, `افتقاد`, `تصدير PDF`; empty states `لا توجد بيانات لهذا الشهر`, `لا يوجد أحد محتاج افتقاد 🎉`; card on attendance home `الإحصائيات` subtitle `حضور وكوبونات أسرتك شهرياً`.
- Preserve line endings; commits local; controller copies to device.

## Review Focus

1. **Month with no records** — expected: KPIs show `—`, chart and lists show the empty state, no division by zero. Pinned by Task 1 test `empty month yields dashes`.
2. **Child who joined mid-month / left the family** — expected: counted only if currently in the family list (children list is today's family); records of other children in the family stamp are ignored. Pinned by Task 1 test `records of non-listed users are ignored`.
3. **Servant opens stats with incomplete profile** — expected: message, no query. Pinned by Task 2 test `incomplete scope shows message`.
4. **February / 31-day months** — expected: week buckets end at the real month end. Pinned by Task 1 test `week buckets for february`.
5. **Past month needs-visit** — expected: computed relative to that month's end, not today. Pinned by Task 1 test `needs visit for past month uses month end`.

---

### Task 1: `StatisticsCalculator` + family-scoped month queries

**Files:**
- Create: `lib/core/statistics/statistics_calculator.dart` (pure Dart, no Firebase imports except model types)
- Modify: `lib/core/repositories/attendance_repository.dart` (`Future<List<AttendanceModel>> getFamilyAttendance(FamilyScope scope, DateTime from, DateTime toExclusive)`, `Future<DateTime?> earliestFamilyAttendance(FamilyScope scope)`)
- Modify: `lib/core/repositories/visit_repository.dart` (`Future<List<VisitModel>> getFamilyVisits(FamilyScope scope, DateTime from, DateTime toExclusive)`)
- Modify: `firestore.indexes.json` (`attendance`: `userClass, userGender, date ASC`; `visits`: `userClass, userGender, date ASC` — skip any already present)
- Test: `test/statistics/statistics_calculator_test.dart`, `test/statistics/family_month_queries_test.dart`

**Interfaces — Produces:**
```dart
class MonthStats {
  final double? attendanceRate; final int childCount; final String? mostAttendedType;
  final UserModel? lowestChild; final List<WeekBar> weeks; final List<UserModel> needsVisit;
  final List<CouponLeader> topCoupons; final List<ChildRow> rows; bool get isEmpty;
}
class WeekBar { final String label; final Map<String, int> presentByType; }
class CouponLeader { final UserModel child; final int net; }
class ChildRow { final UserModel child; final Map<String, int> presentByType; final int visits; }
class StatisticsCalculator {
  static MonthStats compute({required int year, required int month, required DateTime today,
    required List<UserModel> children, required List<AttendanceModel> attendance, // month + up to 20 days before
    required List<VisitModel> visits, required List<Map<String, dynamic>> pointsTransactions});
}
```

- [ ] **Step 1: Write failing tests** — calculator: `rate counts P and L only`, `empty month yields dashes`, `most attended type tie order`, `lowest child tie by name`, `week buckets for february` (2026-02 → 4 buckets ending day 28; 2026-03 → 5 buckets, last 29–31), `needs visit window and service-day guard`, `needs visit for past month uses month end`, `top coupons net and top 5`, `records of non-listed users are ignored`, `rows include visits`; queries (FakeFirebaseFirestore): `getFamilyAttendance bounds and family filter`, `getFamilyVisits bounds and family filter`, `earliestFamilyAttendance`.
- [ ] **Step 2: Run** `flutter test test/statistics` — FAIL.
- [ ] **Step 3: Implement.** Note `attendance.date` is stored as an ISO string — range filters compare strings (same format the existing code writes).
- [ ] **Step 4: Run** `flutter test test/statistics` — PASS; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(stats): statistics calculator and family month queries`.

### Task 2: `StatisticsCubit`

**Files:**
- Create: `lib/core/blocs/statistics/statistics_cubit.dart`, `lib/core/blocs/statistics/statistics_state.dart`
- Modify (only if needed to share): Phase 3 family-options code → shared `familyOptionsFor`
- Test: `test/statistics/statistics_cubit_test.dart`

**Interfaces — Produces:** `StatisticsCubit({required UserModel viewer, FirebaseFirestore? firestore, DateTime Function()? now, ...repos})` with `load()`, `selectFamily(FamilyOption)`, `previousMonth()`, `nextMonth()`, `selectMonth(int year, int month)`, `setUserType(String 'CH'|'SV')` (priest only; ignored otherwise); state: `loading`, `families`, `selected`, `year`, `month`, `availableMonths` (List<(int,int)>, newest first), `stats` (`MonthStats?`), `error`, `canGoNext`.

- [ ] **Step 1: Write failing tests:** `servant loads own family current month`, `incomplete scope shows message` (no Firestore reads of attendance), `next disabled on current month`, `previous month reloads with that month's stats`, `available months from earliest record`, `non-priest setUserType ignored`, `priest user type SV lists servants of the family`.
- [ ] **Step 2: Run** `flutter test test/statistics/statistics_cubit_test.dart` — FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test test/statistics test/coupons` — PASS; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `feat(stats): statistics cubit with month and family navigation`.

### Task 3: Statistics screen, entry points, PDF

**Files:**
- Add dependency: `fl_chart` (latest version compatible with the project's Flutter/Dart; run `flutter pub get`)
- Create: `lib/modules/Statistics/statistics_screen.dart` and `lib/modules/Statistics/widgets/{month_bar.dart,kpi_cards.dart,weekly_chart.dart,needs_visit_list.dart,top_coupons.dart,detail_table.dart}`, `lib/modules/Statistics/statistics_pdf_exporter.dart` (move the PDF logic from the old screen; it now exports the selected family + month table and KPIs)
- Modify: the three attendance home views (card `الإحصائيات` in the `الكوبونات` section, next to `كوبونات المخدومين`); `lib/modules/Admin/main_dashboard.dart` opens the new screen with the current user
- Delete: `lib/modules/Admin/statistics/statistics_screen.dart` (after the new one is wired; no remaining imports)
- Test: `test/statistics/widgets_test.dart` (pure widgets only: `KpiCards` shows `—` for null rate and `NN%` otherwise; `NeedsVisitList` empty-state text; `DetailTable` renders one row per child; `MonthBar` disables next when `canGoNext` false and shows Arabic month name)

- [ ] **Step 1: Write failing widget tests.**
- [ ] **Step 2: Run** `flutter test test/statistics/widgets_test.dart` — FAIL.
- [ ] **Step 3: Implement** the widgets, the screen (RTL, `ThemedScaffold`, app colors), the call button via `url_launcher` `tel:` (hidden when no phone), the visit button (opens the existing visits screen for servants with the family's children; hidden for others if it needs data they don't have — say which in the report), entry points, and PDF export; remove the old screen.
- [ ] **Step 4: Run** `flutter test` (full) — only `test/bible_test.dart` may fail; `flutter analyze` — no new issues (and no errors from the deleted file).
- [ ] **Step 5: Commit** `feat(stats): new statistics screen for servants`.

## Rollout
Deploy `firestore:indexes` before releasing the app build.
