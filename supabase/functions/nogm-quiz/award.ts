// Award math for «نجم الميلاد». Mirrors lib/core/models/nogm/nogm_award_math.dart
// exactly (integer round-half-up). Both are tested against
// test/nogm_award_cases.json — change them together.

export interface NogmAward {
  stars: number;
  coupons: number;
}

export interface NogmApplyResult {
  starPoints: number;
  pendingCoupons: number;
  /** True only for the call that makes the child reach the star. */
  reachedNow: boolean;
}

export function applyAward(p: {
  starPoints: number;
  pendingCoupons: number;
  alreadyReached: boolean;
  award: NogmAward;
  starTarget: number;
}): NogmApplyResult {
  const stars = p.starPoints + p.award.stars;
  return {
    starPoints: stars,
    pendingCoupons: p.pendingCoupons + p.award.coupons,
    reachedNow: !p.alreadyReached && p.starTarget > 0 && stars >= p.starTarget,
  };
}

/**
 * Award for a quiz attempt, proportional to correct/total. The first-solver
 * bonus floor(base * pct / 100) is added only when `isFirst` (the caller
 * guarantees a perfect score).
 */
export function quizAward(p: {
  baseStars: number;
  baseCoupons: number;
  correct: number;
  total: number;
  isFirst: boolean;
  firstBonusPercent: number;
}): NogmAward {
  if (p.total <= 0 || p.correct <= 0) return { stars: 0, coupons: 0 };
  const part = (base: number) => Math.floor((2 * base * p.correct + p.total) / (2 * p.total));
  let stars = part(p.baseStars);
  let coupons = part(p.baseCoupons);
  if (p.isFirst) {
    stars += Math.floor((p.baseStars * p.firstBonusPercent) / 100);
    coupons += Math.floor((p.baseCoupons * p.firstBonusPercent) / 100);
  }
  return { stars, coupons };
}
