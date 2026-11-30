# Absence Alerts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Weekly push to each family's servants listing children absent 2 / 3+ weeks, plus an in-app «الغايبين» screen.

**Architecture:** One pure absence rule implemented twice (TypeScript for the server, Dart for the app) with mirrored tests. A new Supabase Edge Function `absence-alerts`, run by Supabase Cron, reads Firestore over REST (copied `firebase_rest.ts`), groups by family and notifies via `createOnce` + FCM. The app screen reuses `FamilyScope` / `familyOptionsFor` and `AttendanceRepository.getFamilyAttendance`.

**Tech Stack:** Deno (Supabase Edge Functions), Firestore REST, FCM v1; Flutter/Dart, cloud_firestore, flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-29-absence-alerts-design.md`

## Global Constraints
- No Firebase Cloud Functions / Storage. Server logic = Supabase Edge Functions only.
- Attended = status `P` or `L`, any `attendanceType` except `visit`.
- Levels: ≥ 21 days → `three` («٣ أسابيع وأكتر»); ≥ 14 days → `two` («أسبوعين»). Below 14 → not listed.
- Lookback window: 35 days. Children: `userType == 'CH'`, `isActive != false`, `createdAt` older than 14 days (missing → treated as old).
- Skip a family with zero non-visit attendance records (any status) in the last 14 days.
- Family = (trimmed `userClass`, canonical gender `M`/`F`). Recipients = notify-event `family` audience rule (SV, not isAdmin, same gender, `userClass` or `servedClasses` contains class, `isActive != false`), and `notificationPrefs.absence != false`.
- Notification: title `متابعة الغياب – أسرة {class}`; body `من ٣ أسابيع+: a، b • من أسبوعين: c، d`; at most 8 names total, then `و{N} كمان`; type `absence_alert`; data `{type, userClass, userGender, week}`; inbox id `absence_{week}_{class}_{gender}_{uid}` (sanitised like notify-event).
- Schedule: Saturdays 19:00 UTC (21:00 Cairo). Auth: header `x-cron-secret` must equal env `ABSENCE_CRON_SECRET`, else 401.
- Never set secrets on Andrew's behalf — give him the commands.
- Day counts use calendar dates in Africa/Cairo; `attendance.date` is a local ISO string without zone → use its first 10 chars (`YYYY-MM-DD`).

## Review Focus
1. Attendance `date` strings without timezone, and records near midnight → day count must be by date part, not `new Date()` UTC parsing (test in Task 1 and Task 3).
2. A child with no attendance at all in 35 days → listed as `three` with `lastAttended: null` (test in Task 1/3).
3. A child whose only recent record is `visit` or status `A`/`E` → still absent (test in Task 1/3).
4. Legacy attendance docs without `userClass`/`userGender` → group by the child's own family from the users doc, joined on `userId`, never by the record's stamp (test in Task 1).
5. Gender stored as `ذكر`/`male`/`M` on users → canonicalised before grouping; children with unknown gender or empty class are ignored, not crashing (test in Task 1).

---

### Task 1: TypeScript absence rule

**Files:**
- Create: `supabase/functions/absence-alerts/absence.ts`
- Test: `supabase/functions/absence-alerts/absence_test.ts`

**Interfaces:**
- Produces:
  - `type Level = 'two' | 'three'`
  - `interface AbsentChild { id: string; name: string; level: Level; lastAttended: string | null /* YYYY-MM-DD */ }`
  - `interface FamilyAbsence { userClass: string; gender: string; absent: AbsentChild[] /* three first, then two; by name */ }`
  - `cairoDate(d: Date): string` → `YYYY-MM-DD` in Africa/Cairo (use `Intl.DateTimeFormat('en-CA', {timeZone:'Africa/Cairo'})`).
  - `computeAbsences(children: [string, Data][], attendance: Data[], today: string): FamilyAbsence[]` — only families that are not skipped and have ≥ 1 absent child.
  - `alertText(f: FamilyAbsence, cap = 8): { title: string; body: string }`
  - `canonGender`, `tokensOf` copied verbatim from `notify-event/policy.ts`; `isFamilyServant(u: Data, userClass: string, gender: string): boolean` = the `family` branch of notify-event `audienceFilter` + `isActive !== false`.

- [ ] **Step 1: Write failing tests** (`deno test`, `jsr:@std/assert@1`), today = `'2026-11-28'`, children in family X/M unless noted:
  - `kid absent 14 days is 'two'`: last P on `2026-11-14T10:00:00.000` → level `two`, lastAttended `2026-11-14`.
  - `kid absent 21 days is 'three'`: last L on `2026-11-07` → `three`.
  - `13 days is not listed`: last P `2026-11-15` → not in result.
  - `no records → three with null`: kid with none, family has another kid with P on `2026-11-27` → `{level:'three', lastAttended:null}`.
  - `visit and A/E do not count`: only `visit` P on `2026-11-27` and `sunday_school` A on `2026-11-26` → absent.
  - `family with no records in 14 days is skipped`: all records older than 14 days → `[]`.
  - `inactive and new kids ignored`: `isActive:false`; `createdAt` = `2026-11-20` → not listed.
  - `legacy record without stamp counts for the child's family` (joins on `userId`).
  - `gender 'ذكر' groups with 'M'; unknown gender/empty class ignored`.
  - `alertText caps at 8`: 3 three + 7 two → body `من ٣ أسابيع+: … • من أسبوعين: …` with 8 names then `و2 كمان`; title `متابعة الغياب – أسرة X`; a family with only `two` has no `من ٣ أسابيع+` part.
  - `isFamilyServant`: SV same gender with class in `servedClasses` → true; `isAdmin` / other gender / inactive → false.
- [ ] **Step 2:** `deno test supabase/functions/absence-alerts/absence_test.ts` → FAIL (module not found).
- [ ] **Step 3:** Implement `absence.ts`. `createdAt` may be a string or decoded timestamp — compare its `cairoDate`.
- [ ] **Step 4:** Same command → all PASS.
- [ ] **Step 5:** Commit `feat(absence-alerts): absence rule`.

### Task 2: Edge Function handler + cron

**Files:**
- Create: `supabase/functions/absence-alerts/firebase_rest.ts` (copy of `notify-event/firebase_rest.ts` + one method)
- Create: `supabase/functions/absence-alerts/index.ts`
- Create: `supabase/functions/absence-alerts/README.md`
- Test: `supabase/functions/absence-alerts/emulator_check.ts`

**Interfaces:**
- Consumes: Task 1 exports.
- Produces: `Reader.whereGte(collection: string, field: string, value: string): Promise<[string, Data][]>` (runQuery `GREATER_THAN_OR_EQUAL`); HTTP `POST` → `200 {success, families, notified, pushed}`; `401` on bad secret.

- [ ] **Step 1: Write `emulator_check.ts`** (pattern of `notify-event/emulator_check.ts`): seed 1 SV + 3 CH (one absent 15 d, one 22 d, one present) + attendance; call handler twice; assert first run `notified == 1`, exactly one `notifications/absence_…` doc with the expected title/body, second run `notified == 0`; call without secret → 401.
- [ ] **Step 2:** `firebase emulators:exec --only firestore --project demo-church "deno run -A supabase/functions/absence-alerts/emulator_check.ts"` → FAIL.
- [ ] **Step 3:** Implement `index.ts`: check secret; `today = cairoDate(now)`; `week = today`; read `users` where `userType=='CH'`, `users` where `userType=='SV'`, `attendance` `whereGte('date', cairoDate(now − 35 d))`; `computeAbsences`; for each family pick servants with `isFamilyServant` and `notificationPrefs.absence !== false`; `createOnce` (same field shape as notify-event: title, body, data, userId, type, isRead:false, sourcePath:'absence-alerts', server `timestamp`) and push only when created; reuse notify-event's `pool(…, 12)`. Export the handler function separately from `Deno.serve` so the emulator check can call it.
- [ ] **Step 4:** Emulator command → PASS; `deno test` for Task 1 still PASS.
- [ ] **Step 5:** Write README: purpose, deploy `supabase functions deploy absence-alerts --no-verify-jwt`, `supabase secrets set ABSENCE_CRON_SECRET=<random>`, same Firebase secrets as notify-event, and the cron SQL:
  ```sql
  select cron.schedule('absence-alerts-weekly', '0 19 * * 6', $$
    select net.http_post(
      url := 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/absence-alerts',
      headers := jsonb_build_object('Content-Type','application/json','x-cron-secret','<same secret>'),
      body := '{}'::jsonb);
  $$);
  ```
  (requires `pg_cron` and `pg_net` extensions enabled in the dashboard).
- [ ] **Step 6:** Commit `feat(absence-alerts): weekly edge function`.

### Task 3: Dart absence calculator

**Files:**
- Create: `lib/core/statistics/absence_calculator.dart`
- Test: `test/absence_calculator_test.dart`

**Interfaces:**
- Consumes: `AttendanceModel`, `AttendanceStatus`, `UserModel`, `FamilyScope`.
- Produces:
  - `enum AbsenceLevel { two, three }`
  - `class ChildAbsence { final UserModel child; final AbsenceLevel level; final DateTime? lastAttended; int get weeks; }` (`weeks` = days ~/ 7)
  - `List<ChildAbsence> absencesFor(List<UserModel> children, List<AttendanceModel> attendance, DateTime today)` — `children` already the family; returns `[]` when the family has no non-visit record in the last 14 days; sorted three first, then by name.

- [ ] **Step 1: Write failing tests** — the same cases as Task 1 except grouping/alertText (14 → two, 21 → three, 13 not listed, none → three/null, visit & A/E ignored, skipped family, inactive/new ignored). Compare calendar dates (`DateUtils.dateOnly` style), not durations.
- [ ] **Step 2:** `flutter test test/absence_calculator_test.dart` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(attendance): absence calculator`.

### Task 4: `absence` notification preference

**Files:**
- Modify: `lib/core/models/notification_prefs.dart`
- Modify: the screen that calls `NotificationPrefs.save` (find with `grep -rn "NotificationPrefs" lib`) — add a switch «تنبيهات الغياب», shown to SV only.
- Test: `test/notification_prefs_test.dart`

**Interfaces:**
- Produces: `NotificationPrefs.absence` (bool, default `true`), in `fromUserData` (`p['absence'] != false`), `copyWith`, `toMap`.

- [ ] **Step 1:** Tests: missing map → `absence == true`; `{'absence': false}` → false; `toMap()` contains `'absence'`.
- [ ] **Step 2:** `flutter test test/notification_prefs_test.dart` → FAIL.
- [ ] **Step 3:** Implement + toggle.
- [ ] **Step 4:** → PASS.
- [ ] **Step 5:** Commit `feat(prefs): absence alerts toggle`.

### Task 5: «الغايبين» screen

**Files:**
- Create: `lib/modules/Attendance/absent_children_screen.dart`
- Modify: `lib/modules/Attendance/servant_home_view.dart`, `super_servant_home_View.dart`, `priest_home_view.dart` — add an `_AttendanceCard` (key `absent_children`, label `الغايبين`, subtitle `مين بقاله أسبوعين أو أكتر مش بيحضر`, icon `Icons.person_off_rounded`, gradient `[Color(0xFFEF4444), Color(0xFFDC2626)]`) next to «الإحصائيات», same null-user guard.
- Test: `test/absent_children_screen_test.dart`

**Interfaces:**
- Consumes: `absencesFor` (Task 3); `familyOptionsFor(viewer, children)`; `AttendanceRepository().getFamilyAttendance(scope, today − 35 d, today + 1 d)`; the children list obtained exactly as `StatisticsScreen` obtains it (read `statistics_screen.dart` first and reuse that source, filtered to the selected family with `FamilyScope.ofUser`).
- Produces: `AbsentChildrenScreen({required UserModel viewer, required AttendanceCubit attendanceCubit})`.

- [ ] **Step 1:** Widget test with injected data (constructor takes optional `Future<List<AttendanceModel>> Function(FamilyScope)? loadAttendance` for tests): two absent kids render name, «آخر حضور: …» or «مفيش حضور مسجّل», and «من N أسابيع»; empty result shows «مفيش غياب طويل في الأسرة دي 🎉»; servant with one family sees no family picker.
- [ ] **Step 2:** `flutter test test/absent_children_screen_test.dart` → FAIL.
- [ ] **Step 3:** Implement: family dropdown when `familyOptionsFor` > 1; RTL list grouped «٣ أسابيع وأكتر» / «أسبوعين»; call `IconButton` using `url_launcher` `tel:` when `phoneNumber` non-empty (check pubspec for url_launcher / existing `link_utils.dart` helper first); pull-to-refresh; error state with retry (block-body setState — see app-overview gotcha).
- [ ] **Step 4:** → PASS; `flutter analyze` shows no new issues in touched files.
- [ ] **Step 5:** Commit `feat(attendance): absent children screen`.

### Task 6: Docs + hand-off

- [ ] Update project doc `claude/app-overview.md` (Modules → Attendance) with the screen, the function, and the deploy steps.
- [ ] Give Andrew: `supabase secrets set ABSENCE_CRON_SECRET=…`, deploy command, cron SQL, `flutter pub get && flutter analyze`.
