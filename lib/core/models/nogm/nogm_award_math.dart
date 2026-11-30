/// Pure award math for «نجم الميلاد». No Flutter/Firestore imports so it can
/// be unit-tested with plain Dart. The `nogm-quiz` Edge Function
/// (`supabase/functions/nogm-quiz/award.ts`) mirrors these functions; both are
/// checked against `test/nogm_award_cases.json`.
library;

/// Stars (progress) and coupons (paid out at season end) for one event.
class NogmAward {
  final int stars;
  final int coupons;
  const NogmAward(this.stars, this.coupons);

  @override
  bool operator ==(Object other) =>
      other is NogmAward && other.stars == stars && other.coupons == coupons;

  @override
  int get hashCode => Object.hash(stars, coupons);

  @override
  String toString() => 'NogmAward(stars: $stars, coupons: $coupons)';
}

/// New running totals after an award is applied or reversed.
class NogmApplyResult {
  final int starPoints;
  final int pendingCoupons;

  /// True only for the call that makes the child reach the star.
  final bool reachedNow;

  const NogmApplyResult({
    required this.starPoints,
    required this.pendingCoupons,
    required this.reachedNow,
  });
}

NogmApplyResult applyAward({
  required int starPoints,
  required int pendingCoupons,
  required bool alreadyReached,
  required NogmAward award,
  required int starTarget,
}) {
  final stars = starPoints + award.stars;
  return NogmApplyResult(
    starPoints: stars,
    pendingCoupons: pendingCoupons + award.coupons,
    reachedNow: !alreadyReached && starTarget > 0 && stars >= starTarget,
  );
}

/// Undoes [award]; totals never go below zero. The star/badge is sticky, so
/// [NogmApplyResult.reachedNow] is always false.
NogmApplyResult reverseAward({
  required int starPoints,
  required int pendingCoupons,
  required NogmAward award,
}) {
  int sub(int a, int b) => a - b < 0 ? 0 : a - b;
  return NogmApplyResult(
    starPoints: sub(starPoints, award.stars),
    pendingCoupons: sub(pendingCoupons, award.coupons),
    reachedNow: false,
  );
}

/// Star counts at which stations 1..4 are reached (25/50/75/100 %, rounded up).
List<int> milestones(int starTarget) => [
      for (final p in const [25, 50, 75, 100]) (starTarget * p + 99) ~/ 100,
    ];

/// How many of the four stations a child has reached (0..4).
int stationIndex(int starPoints, int starTarget) {
  if (starTarget <= 0) return 0;
  return milestones(starTarget).where((m) => starPoints >= m).length;
}

/// Award for a quiz attempt. Proportional to [correct] / [total]; integer math
/// (round half up) so the Dart and TypeScript versions agree exactly. The
/// first-solver bonus `floor(base * pct / 100)` is added only when [isFirst]
/// (the caller guarantees a perfect score).
NogmAward quizAward({
  required int baseStars,
  required int baseCoupons,
  required int correct,
  required int total,
  required bool isFirst,
  required int firstBonusPercent,
}) {
  if (total <= 0 || correct <= 0) return const NogmAward(0, 0);
  int part(int base) => (2 * base * correct + total) ~/ (2 * total);
  var stars = part(baseStars);
  var coupons = part(baseCoupons);
  if (isFirst) {
    stars += baseStars * firstBonusPercent ~/ 100;
    coupons += baseCoupons * firstBonusPercent ~/ 100;
  }
  return NogmAward(stars, coupons);
}
