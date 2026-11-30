// Run: deno test --allow-read supabase/functions/nogm-quiz/award_test.ts
// Drives award.ts from the same cases the Dart tests use, so the two
// implementations cannot drift apart.
import { applyAward, quizAward } from './award.ts';

const cases = JSON.parse(
  Deno.readTextFileSync(new URL('../../../test/nogm_award_cases.json', import.meta.url)),
);

function eq(actual: unknown, expected: unknown, msg: string) {
  if (actual !== expected) throw new Error(`${msg}: expected ${expected}, got ${actual}`);
}

Deno.test('quizAward matches the shared cases', () => {
  for (const c of cases.quizAward) {
    const a = quizAward({
      baseStars: c.baseStars,
      baseCoupons: c.baseCoupons,
      correct: c.correct,
      total: c.total,
      isFirst: c.isFirst,
      firstBonusPercent: c.firstBonusPercent,
    });
    eq(a.stars, c.stars, `stars ${JSON.stringify(c)}`);
    eq(a.coupons, c.coupons, `coupons ${JSON.stringify(c)}`);
  }
});

Deno.test('applyAward matches the shared cases', () => {
  for (const c of cases.applyAward) {
    const r = applyAward({
      starPoints: c.starPoints,
      pendingCoupons: c.pendingCoupons,
      alreadyReached: c.alreadyReached,
      award: { stars: c.stars, coupons: c.coupons },
      starTarget: c.starTarget,
    });
    eq(r.starPoints, c.expect.starPoints, `starPoints ${JSON.stringify(c)}`);
    eq(r.pendingCoupons, c.expect.pendingCoupons, `pending ${JSON.stringify(c)}`);
    eq(r.reachedNow, c.expect.reachedNow, `reachedNow ${JSON.stringify(c)}`);
  }
});
