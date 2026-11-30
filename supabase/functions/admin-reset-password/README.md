# admin-reset-password

Resets a user's Firebase Auth password for the admin screens
(`SupabasePasswordResetService`). Replaces the old `reset-password` function
that trusted a shared `ADMIN_API_KEY` built into the app.

## Who may call it
The app sends the signed-in admin's **Firebase ID token**. The function
verifies it and reads `users/{uid}`: only `userType == 'PR'` or
`isAdmin == true` pass. Everyone else gets 403.

## Deploy (Andrew)
```
supabase functions deploy admin-reset-password --no-verify-jwt
```
Secrets: the same `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`,
`FIREBASE_PRIVATE_KEY` as the other functions. The service account needs the
**Firebase Authentication Admin** role (it usually has it as
`firebase-adminsdk-…`).

After the new app is out: delete the old `reset-password` function and
rotate/remove `ADMIN_API_KEY` in Supabase — the old value was shipped inside
the app and must be treated as public.

## API
`POST { uid? , email?, autoGenerate = true, newPassword? }` →
`{ success: true, newPassword }`. Errors: 401 unauthenticated · 403 forbidden ·
400 bad_request / uid_or_email_required / password_too_short ·
404 user_not_found.

## Tests
```
deno test supabase/functions/admin-reset-password/policy_test.ts
```
