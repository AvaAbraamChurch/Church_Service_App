# notify-event

Sends the notification (inbox doc + push) for something a user just did:

| event | doc | who must call | who hears |
|---|---|---|---|
| `message.sent` | `messages/{id}` | the sender | the receiver |
| `groupMessage.sent` | `groupMessages/{id}` | the sender | other group members |
| `recitation.submitted` | `hymnRecitations/{id}` | the child | the family's servants |
| `recitation.reviewed` | `hymnRecitations/{id}` | the reviewer | the child |
| `attendanceRequest.created` | `attendance_requests/{id}` | the child | the family's servants |
| `attendanceRequest.reviewed` | `attendance_requests/{id}` | the reviewer | the child |
| `order.created` | `orders/{id}` | the child | store admins of the class (else family servants) |
| `order.status` | `orders/{id}` | staff / store admin | the child |
| `lesson.published` | `weeklyLessons/{id}` | a manager of the class | the class's children |
| `liturgy.created` | `liturgyNotes/{id}` | the author (staff) | all children |
| `coupon.adjusted` | `pointsTransactions/{id}` | the servant in `adjustedBy` | the child (if coupons prefs on) |

"Family's servants" = `SV` users of the same gender whose `userClass` **or**
`servedClasses` contains the class.

## Security
The app sends only `{ event, path }` and the caller's **Firebase ID token**.
The function reads the document itself, checks the caller really did the
action (policy.ts) and decides recipients and text. Notification ids are
`<key>_<recipient>` and created once, so retries never send twice.

## Deploy (Andrew)
```
supabase functions deploy notify-event --no-verify-jwt
```
Secrets: the same `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`,
`FIREBASE_PRIVATE_KEY`. The service account also needs the
**Firebase Cloud Messaging API Admin** role (the default
`firebase-adminsdk-…` account has it) and the *Firebase Cloud Messaging API
(V1)* must be enabled in Google Cloud.

## Tests
```
deno test supabase/functions/notify-event/policy_test.ts
firebase emulators:exec --only firestore --project demo-church \
  "deno run -A supabase/functions/notify-event/emulator_check.ts"
```
