# absence-alerts

Weekly «متابعة الغياب» for each family's servants. Every Saturday evening it
lists the children of each family (class + gender) who haven't attended for
2 weeks or for 3+ weeks, and sends the family's servants one notification
(inbox + push):

> **متابعة الغياب – أسرة …**
> من ٣ أسابيع+: مارك • من أسبوعين: مينا، كيرلس

Rule (`absence.ts`, mirrored in `lib/core/statistics/absence_calculator.dart`):
- attended = a record with status `P` or `L` in any service **except `visit`**;
- 14+ days since last attendance → «أسبوعين», 21+ → «٣ أسابيع وأكتر» (lookback 35 days);
- only active children whose account is older than 14 days;
- a family with no attendance recorded in the last 14 days is skipped (servants
  probably didn't record, not everyone absent);
- recipients: `SV` (active, admins included) of the same gender whose `userClass` or
  `servedClasses` contains the class, unless `notificationPrefs.absence == false`;
- max 8 names, then «و N كمان».

Inbox ids are `absence_<date>_<class>_<gender>_<uid>`, created once, so
re-running on the same day never notifies twice.

## Monthly «المواظبين» report
On the 1st of each month the same function, called with the body
`{"report": "monthly"}`, sends each family's servants the children who were
regular last month in each service:

> **⭐ مواظبين شهر نوفمبر – أسرة …**
> القداس: مينا، مارك
> مدارس الأحد: —
> الألحان: بيشوي
> درس الكتاب: —

Rule (`regulars.ts`): «مواظب» in a service = status `P` or `L` on **4 or more
different days** of the previous calendar month, for `القداس`, `مدارس الأحد`,
`الحان`/`ألحان` and `درس الكتاب`. Families with no attendance at all that month
are skipped. Same recipients as the weekly alerts (admins included), unless the
servant turned off `notificationPrefs.regulars` («تقرير المواظبة الشهري» in
Settings). Inbox ids `regulars_<YYYY-MM>_<class>_<gender>_<uid>`, created once.

## Deploy (Andrew)
```
supabase secrets set ABSENCE_CRON_SECRET=<a long random string>
supabase functions deploy absence-alerts --no-verify-jwt
```
It also uses the same `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`,
`FIREBASE_PRIVATE_KEY` secrets as `notify-event`.

## Schedule (once, in the Supabase SQL editor)
Enable the `pg_cron` and `pg_net` extensions (Dashboard → Database →
Extensions), then run — `0 19 * * 6` = Saturday 19:00 UTC = 21:00 Cairo:
```sql
select cron.schedule('absence-alerts-weekly', '0 19 * * 6', $$
  select net.http_post(
    url := 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/absence-alerts',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', '<the same ABSENCE_CRON_SECRET>'),
    body := '{}'::jsonb);
$$);
```
To try it right away, run only the `select net.http_post(...)` part.

Monthly report — `0 7 1 * *` = the 1st at 07:00 UTC = 09:00 Cairo:
```sql
select cron.schedule('regulars-monthly', '0 7 1 * *', $$
  select net.http_post(
    url := 'https://pfytemzrsgcptoxqywjs.supabase.co/functions/v1/absence-alerts',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', '<the same ABSENCE_CRON_SECRET>'),
    body := '{"report":"monthly"}'::jsonb);
$$);
```
To stop it: `select cron.unschedule('absence-alerts-weekly');`

## Tests
```
deno test supabase/functions/absence-alerts/absence_test.ts supabase/functions/absence-alerts/regulars_test.ts
firebase emulators:exec --only firestore --project demo-church \
  "deno run -A supabase/functions/absence-alerts/emulator_check.ts"
```
