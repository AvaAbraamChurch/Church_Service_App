# place-order — store checkout (المعرض)

The whole purchase in one Firestore transaction, on the server:

- prices are read from the `products` documents (the app only sends product ids + quantities),
- stock is checked and lowered,
- children (`CH`): the monthly limit (2 items, Cairo calendar month, cancelled/refunded orders don't count) and their coupon balance are checked; coupons are deducted and a `DEDUCTION` row is written to `pointsTransactions`,
- the order is created (`PENDING`, family-stamped `metadata`, `placedBy: 'place-order'`).

Either everything is written or nothing is.

**Why a server function:** the Firestore rules (rightly) don't let a buyer change their own `couponPoints`, write `pointsTransactions` or change a product's `stock`. The old client-side checkout tried anyway, was denied, and the error was swallowed — so orders were created without charging coupons or lowering stock.

## API
`POST { items: [{ productId, quantity }], notes? }` with `Authorization: Bearer <Firebase ID token>`

- `200 { success: true, orderId, total, pointsCost, newBalance? }`
- `{ success: false, error }`: `unauthorized` 401 · `empty_cart` / `bad_quantity` 400 · `product_not_found` 404 · `product_unavailable` / `out_of_stock {available}` / `monthly_limit {remaining}` / `insufficient_points {needed, available}` 409 · `busy_try_again` 503

## Deploy
Uses the same secrets as `nogm-quiz` (`FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`), so nothing new to set:

```
supabase functions deploy place-order --no-verify-jwt
```

## Tests
```
deno test supabase/functions/place-order/checkout_test.ts
firebase emulators:exec --only firestore --project demo-church "deno run -A supabase/functions/place-order/emulator_check.ts"
```

## Cancelling old test orders
`OrderRepository.updateOrderStatus` now refunds coupons only when a real `DEDUCTION` exists for the order, and restores stock only for orders placed by this function (or that really were charged). Orders created by the broken checkout can be cancelled safely: nothing is refunded or restocked, because nothing was taken.
