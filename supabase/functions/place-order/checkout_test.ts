import { assertEquals, assertThrows } from 'jsr:@std/assert@1';
import { CheckoutError, cairoMonth, itemsThisMonth, priceOrder } from './checkout.ts';

const product = (over: Record<string, unknown> = {}) => ({
  title: 'كشكول', price: 100, stock: 5, isActive: true, discount: 0, classIds: [] as string[],
  imageUrls: ['https://x/a.jpg'], ...over,
});

Deno.test('prices from the product, never from the client', () => {
  const r = priceOrder([{ productId: 'p1', quantity: 2 }], { p1: product({ discount: 10 }) }, 'X', true);
  assertEquals(r.items[0], {
    productId: 'p1', productTitle: 'كشكول', productImageUrl: 'https://x/a.jpg',
    price: 100, discountedPrice: 90, quantity: 2, discount: 10,
  });
  assertEquals([r.subtotal, r.discount, r.total, r.pointsCost], [200, 20, 180, 180]);
  assertEquals(r.stock, { p1: 3 });
});

Deno.test('fractional totals round up to whole coupons', () => {
  const r = priceOrder([{ productId: 'p1', quantity: 1 }], { p1: product({ price: 15, discount: 33 }) }, 'X', true);
  assertEquals(r.pointsCost, 11); // 10.05 → 11
});

Deno.test('same product twice in the cart is merged', () => {
  const r = priceOrder([{ productId: 'p1', quantity: 1 }, { productId: 'p1', quantity: 1 }], { p1: product() }, 'X', true);
  assertEquals(r.items.length, 1);
  assertEquals(r.items[0].quantity, 2);
  assertEquals(r.stock, { p1: 3 });
});

Deno.test('refusals', () => {
  const code = (f: () => unknown) => {
    try { f(); } catch (e) { return (e as CheckoutError).code; }
    return 'none';
  };
  assertEquals(code(() => priceOrder([], {}, 'X', true)), 'empty_cart');
  assertEquals(code(() => priceOrder([{ productId: 'p1', quantity: 0 }], { p1: product() }, 'X', true)), 'bad_quantity');
  assertEquals(code(() => priceOrder([{ productId: 'p1', quantity: 1.5 }], { p1: product() }, 'X', true)), 'bad_quantity');
  assertEquals(code(() => priceOrder([{ productId: 'p9', quantity: 1 }], {}, 'X', true)), 'product_not_found');
  assertEquals(code(() => priceOrder([{ productId: 'p1', quantity: 1 }], { p1: product({ isActive: false }) }, 'X', true)), 'product_unavailable');
  assertEquals(code(() => priceOrder([{ productId: 'p1', quantity: 6 }], { p1: product() }, 'X', true)), 'out_of_stock');
  assertEquals(code(() => priceOrder([{ productId: 'p1', quantity: 1 }], { p1: product({ classIds: ['Y'] }) }, 'X', true)), 'product_unavailable');
});

Deno.test('staff may buy products limited to other classes', () => {
  const r = priceOrder([{ productId: 'p1', quantity: 1 }], { p1: product({ classIds: ['Y'] }) }, 'X', false);
  assertEquals(r.total, 100);
});

Deno.test('itemsThisMonth counts this Cairo month, skipping cancelled/refunded', () => {
  const month = cairoMonth(new Date('2026-12-15T10:00:00Z'));
  const orders = [
    { status: 'PENDING', createdAt: '2026-12-01T00:30:00Z', items: [{ quantity: 1 }] },
    { status: 'COMPLETED', createdAt: '2026-12-10T10:00:00Z', items: [{ quantity: 2 }] },
    { status: 'CANCELLED', createdAt: '2026-12-10T10:00:00Z', items: [{ quantity: 5 }] },
    { status: 'REFUNDED', createdAt: '2026-12-10T10:00:00Z', items: [{ quantity: 5 }] },
    { status: 'PENDING', createdAt: '2026-11-30T21:30:00Z', items: [{ quantity: 1 }] }, // 23:30 Cairo, Nov 30
  ];
  assertEquals(itemsThisMonth(orders, month), 3);
});

Deno.test('CheckoutError carries a code', () => {
  assertThrows(() => { throw new CheckoutError('x'); }, CheckoutError);
});
