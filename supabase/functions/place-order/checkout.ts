// Pricing and stock rules for place-order: pure, no I/O (checkout_test.ts).
//
// Mirrors the app's cart math (lib/core/providers/cart_provider.dart):
// discountedPrice = price × (1 − discount%), subtotal = Σ price × qty,
// total = Σ discountedPrice × qty, coupons charged = ceil(total).
// Everything is read from the product documents — the client only says
// which products and how many.

// deno-lint-ignore no-explicit-any
type Data = Record<string, any>;

export class CheckoutError extends Error {
  constructor(public code: string, public extra: Record<string, unknown> = {}) {
    super(code);
  }
}

export interface CartLine {
  productId: string;
  quantity: number;
}

export interface PricedItem {
  productId: string;
  productTitle: string;
  productImageUrl: string | null;
  price: number;
  discountedPrice: number;
  quantity: number;
  discount: number | null;
}

export interface Priced {
  items: PricedItem[];
  subtotal: number;
  discount: number;
  total: number;
  pointsCost: number;
  /** productId → stock after this order. */
  stock: Record<string, number>;
}

const num = (v: unknown, d = 0) => (typeof v === 'number' && Number.isFinite(v) ? v : d);
const round2 = (n: number) => Math.round(n * 100) / 100;

/**
 * Prices [lines] against [products] (productId → document). [isChild] buyers
 * may only buy products open to their [buyerClass].
 */
export function priceOrder(
  lines: CartLine[],
  products: Record<string, Data | null | undefined>,
  buyerClass: string,
  isChild: boolean,
): Priced {
  if (!Array.isArray(lines) || lines.length === 0) throw new CheckoutError('empty_cart');

  const qty = new Map<string, number>();
  for (const l of lines) {
    const q = l?.quantity;
    if (typeof l?.productId !== 'string' || !l.productId || !Number.isInteger(q) || q < 1 || q > 50) {
      throw new CheckoutError('bad_quantity');
    }
    qty.set(l.productId, (qty.get(l.productId) ?? 0) + q);
  }

  const items: PricedItem[] = [];
  const stock: Record<string, number> = {};
  let subtotal = 0;
  let total = 0;
  for (const [id, q] of qty) {
    const p = products[id];
    if (!p) throw new CheckoutError('product_not_found', { productId: id });
    const classIds: string[] = Array.isArray(p.classIds) ? p.classIds : [];
    if (p.isActive === false || (isChild && classIds.length > 0 && !classIds.includes(buyerClass))) {
      throw new CheckoutError('product_unavailable', { productId: id, title: p.title });
    }
    const have = Math.trunc(num(p.stock));
    if (have < q) throw new CheckoutError('out_of_stock', { productId: id, title: p.title, available: have });

    const price = num(p.price);
    const discount = num(p.discount) > 0 ? Math.round(num(p.discount)) : null;
    const discountedPrice = discount ? price * (1 - discount / 100) : price;
    items.push({
      productId: id,
      productTitle: String(p.title ?? ''),
      productImageUrl: Array.isArray(p.imageUrls) && p.imageUrls.length ? String(p.imageUrls[0]) : null,
      price,
      discountedPrice: round2(discountedPrice),
      quantity: q,
      discount,
    });
    subtotal += price * q;
    total += discountedPrice * q;
    stock[id] = have - q;
  }
  subtotal = round2(subtotal);
  total = round2(total);
  return {
    items,
    subtotal,
    discount: round2(subtotal - total),
    total,
    pointsCost: Math.ceil(total - 1e-9),
    stock,
  };
}

/** [start, end) of the Cairo calendar month containing [now], as ms. */
export function cairoMonth(now: Date): { start: number; end: number } {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
  }).formatToParts(now);
  const y = Number(parts.find((p) => p.type === 'year')!.value);
  const m = Number(parts.find((p) => p.type === 'month')!.value);
  return { start: cairoMidnight(y, m), end: cairoMidnight(m === 12 ? y + 1 : y, m === 12 ? 1 : m + 1) };
}

/** ms of 00:00 Cairo time on the 1st of month [m] of [y]. */
function cairoMidnight(y: number, m: number): number {
  const utc = Date.UTC(y, m - 1, 1);
  // Cairo is UTC+2 or +3 (DST); find the offset in effect at that moment.
  const asCairo = new Date(new Date(utc).toLocaleString('en-US', { timeZone: 'Africa/Cairo' }));
  const asUtc = new Date(new Date(utc).toLocaleString('en-US', { timeZone: 'UTC' }));
  return utc - (asCairo.getTime() - asUtc.getTime());
}

const toMs = (v: unknown): number | null => {
  if (typeof v === 'string') {
    const t = Date.parse(v);
    return Number.isNaN(t) ? null : t;
  }
  if (v instanceof Date) return v.getTime();
  return typeof v === 'number' ? v : null;
};

/** Items bought in [month] (cancelled / refunded orders don't count). */
export function itemsThisMonth(orders: Data[], month: { start: number; end: number }): number {
  let n = 0;
  for (const o of orders) {
    const s = String(o.status ?? '').toUpperCase();
    if (s === 'CANCELLED' || s === 'REFUNDED') continue;
    const t = toMs(o.createdAt);
    if (t == null || t < month.start || t >= month.end) continue;
    for (const it of Array.isArray(o.items) ? o.items : []) n += Math.trunc(num(it?.quantity));
  }
  return n;
}
