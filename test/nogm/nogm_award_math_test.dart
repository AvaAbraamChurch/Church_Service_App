import 'dart:convert';
import 'dart:io';

import 'package:church/core/models/nogm/nogm_award_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases =
      jsonDecode(File('test/nogm_award_cases.json').readAsStringSync())
          as Map<String, dynamic>;

  test('quizAward matches the shared cases', () {
    for (final c in cases['quizAward'] as List) {
      final a = quizAward(
        baseStars: c['baseStars'],
        baseCoupons: c['baseCoupons'],
        correct: c['correct'],
        total: c['total'],
        isFirst: c['isFirst'],
        firstBonusPercent: c['firstBonusPercent'],
      );
      expect(a.stars, c['stars'], reason: '$c');
      expect(a.coupons, c['coupons'], reason: '$c');
    }
  });

  test('applyAward matches the shared cases', () {
    for (final c in cases['applyAward'] as List) {
      final r = applyAward(
        starPoints: c['starPoints'],
        pendingCoupons: c['pendingCoupons'],
        alreadyReached: c['alreadyReached'],
        award: NogmAward(c['stars'], c['coupons']),
        starTarget: c['starTarget'],
      );
      final e = c['expect'] as Map<String, dynamic>;
      expect(r.starPoints, e['starPoints'], reason: '$c');
      expect(r.pendingCoupons, e['pendingCoupons'], reason: '$c');
      expect(r.reachedNow, e['reachedNow'], reason: '$c');
    }
  });

  test('milestones are 25/50/75/100 percent, rounded up', () {
    expect(milestones(100), [25, 50, 75, 100]);
    expect(milestones(10), [3, 5, 8, 10]);
  });

  test('stationIndex counts reached milestones', () {
    expect(stationIndex(0, 100), 0);
    expect(stationIndex(24, 100), 0);
    expect(stationIndex(25, 100), 1);
    expect(stationIndex(50, 100), 2);
    expect(stationIndex(100, 100), 4);
    expect(stationIndex(500, 100), 4);
    expect(stationIndex(10, 0), 0);
  });

  test('reachedNow fires once, not again after the star is reached', () {
    final first = applyAward(
      starPoints: 95,
      pendingCoupons: 0,
      alreadyReached: false,
      award: const NogmAward(10, 0),
      starTarget: 100,
    );
    expect(first.reachedNow, isTrue);
    final second = applyAward(
      starPoints: first.starPoints,
      pendingCoupons: first.pendingCoupons,
      alreadyReached: true,
      award: const NogmAward(10, 0),
      starTarget: 100,
    );
    expect(second.reachedNow, isFalse);
  });

  test('reverseAward subtracts, never below zero, never reachedNow', () {
    final r = reverseAward(
      starPoints: 5,
      pendingCoupons: 2,
      award: const NogmAward(10, 4),
    );
    expect(r.starPoints, 0);
    expect(r.pendingCoupons, 0);
    expect(r.reachedNow, isFalse);
    final r2 = reverseAward(
      starPoints: 50,
      pendingCoupons: 20,
      award: const NogmAward(10, 4),
    );
    expect(r2.starPoints, 40);
    expect(r2.pendingCoupons, 16);
  });
}
