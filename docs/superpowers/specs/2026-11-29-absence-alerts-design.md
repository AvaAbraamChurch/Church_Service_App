# Absence alerts for family servants — design (2026-11-29)

## Intent
Each family's servants (خدام الأسرة) learn every week which of their children
have stopped attending, so they can follow up (افتقاد) early. A screen lets
them check the same list any time.

## Goals / non-goals
- Goal: weekly push + inbox notification to family servants listing absent children, in two levels.
- Goal: «الغايبين» screen in the Attendance module.
- Non-goal: deep-link from the push into the screen (app-wide `onMessageOpenedApp` routing doesn't exist yet).
- Non-goal: notifying super-servants / priests.
- Anti-goal: alerting a family whose servants simply didn't record attendance (everyone would look absent).

## Approaches considered
- A) Weekly server push only (Supabase Edge Function + Supabase Cron).
- B) Client-only: compute when the servant opens the app — misses servants who don't open it.
- C) **Chosen by Andrew:** A + an in-app «الغايبين» screen.

## Absence rule (shared, pure function in TS and Dart)
- Child = `userType == 'CH'`, `isActive != false`, account `createdAt` older than 14 days (missing createdAt → treated as old).
- Attended = an `attendance` record with status `P` or `L`, any `attendanceType` **except `visit`** (a visit is the servant going to the child) — Claude's call.
- Days since last attendance (or since the window start if none in the 35-day lookback):
  - ≥ 21 days → level «٣ أسابيع وأكتر»
  - ≥ 14 days → level «أسبوعين»
- Family = (userClass, canonical gender). Skip a family with zero attendance records (any status, non-visit) in the last 14 days.

## Server: `supabase/functions/absence-alerts/`
- Triggered by Supabase Cron (pg_cron + pg_net), Saturdays 21:00 Cairo (19:00 UTC). Requires header `x-cron-secret == ABSENCE_CRON_SECRET`.
- Reads: users where userType == 'CH'; users where userType == 'SV'; attendance with `date >= now-35d` (ISO string range — no new index).
- Recipients per family: SV of same gender whose `userClass` or `servedClasses` contains the class (same as notify-event `family` audience), honouring `notificationPrefs.absence != false`.
- Notification: title «متابعة الغياب – أسرة {class}», body «من ٣ أسابيع+: … • من أسبوعين: …», names capped (≈8) with «و N كمان». type `absence_alert`, data `{type, userClass, userGender, week}`.
- Idempotent inbox id: `absence_{weekKey}_{class}_{gender}_{uid}` via `createOnce`; push only when newly created.
- Reuses `firebase_rest.ts` (copied, like the other functions) and the `canonGender` / `tokensOf` helpers.

## App
- `lib/core/attendance/absence_calculator.dart` — Dart port of the rule (pure, unit-tested).
- `NotificationPrefs` gains `absence` (default on) + a toggle where the other prefs are edited.
- «الغايبين» screen in Attendance: servant sees own family (`FamilyScope.restrictionFor`); SS/PR pick a family. Each row: name, last attended date, weeks absent, call button when a phone exists.

## Tests
- `deno test` for the TS rule/grouping/message text; `flutter test` for the Dart calculator.

## Andrew's manual steps
- `supabase secrets set ABSENCE_CRON_SECRET=<random>`; `supabase functions deploy absence-alerts --no-verify-jwt`; run the cron SQL once (provided in the function README).

## Left to the builder
- Exact screen entry point/placement within each role's attendance home view.
- Name cap number and Arabic wording polish.
