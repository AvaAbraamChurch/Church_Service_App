import 'package:cloud_firestore/cloud_firestore.dart';

import '../bible/bible_quiz_model.dart';
import 'nogm_award_math.dart';

export 'nogm_award_math.dart' show NogmAward;

DateTime? _ts(Object? v) => v is Timestamp ? v.toDate() : null;
int _int(Object? v, [int d = 0]) => (v as num?)?.toInt() ?? d;

/// Kinds of event that give a child stars/coupons. [key] is stored in ids.
enum NogmEventType {
  hymn('hymn'),
  night('night'),
  eid('eid'),
  quiz('quiz');

  final String key;
  const NogmEventType(this.key);
}

/// One «نجم الميلاد» season (`nogmSeasons/{seasonId}`, e.g. id `2026`).
class NogmSeason {
  final String id;
  final String title;
  final bool isActive;
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Stars a child needs to reach the star.
  final int starTarget;

  /// The admin switch that reveals Eid-liturgy attendance.
  final bool eidAttendanceEnabled;
  final bool couponsPaidOut;

  const NogmSeason({
    required this.id,
    required this.title,
    required this.isActive,
    this.startsAt,
    this.endsAt,
    required this.starTarget,
    this.eidAttendanceEnabled = false,
    this.couponsPaidOut = false,
  });

  /// Active and [now] is within the season window (open-ended on a missing side).
  bool isRunning(DateTime now) =>
      isActive &&
      (startsAt == null || !now.isBefore(startsAt!)) &&
      (endsAt == null || !now.isAfter(endsAt!));

  factory NogmSeason.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return NogmSeason(
      id: doc.id,
      title: (d['title'] ?? '').toString(),
      isActive: d['isActive'] == true,
      startsAt: _ts(d['startsAt']),
      endsAt: _ts(d['endsAt']),
      starTarget: _int(d['starTarget']),
      eidAttendanceEnabled: d['eidAttendanceEnabled'] == true,
      couponsPaidOut: d['couponsPaidOut'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'isActive': isActive,
        'startsAt': startsAt == null ? null : Timestamp.fromDate(startsAt!),
        'endsAt': endsAt == null ? null : Timestamp.fromDate(endsAt!),
        'starTarget': starTarget,
        'eidAttendanceEnabled': eidAttendanceEnabled,
        'couponsPaidOut': couponsPaidOut,
      };
}

/// A hymn, a Koiak night or the Eid liturgy of a season
/// (`nogmHymns/{id}` / `nogmNights/{id}`).
class NogmItem {
  static const hymn = 'hymn';
  static const night = 'night';
  static const eid = 'eid';

  final String id;
  final String seasonId;
  final String title;
  final int stars;
  final int coupons;
  final int order;

  /// `hymn`, `night` or `eid`.
  final String kind;
  final DateTime? date;

  /// Optional link to an existing `hymns/{id}` document.
  final String? hymnId;

  const NogmItem({
    required this.id,
    required this.seasonId,
    required this.title,
    required this.stars,
    required this.coupons,
    this.order = 0,
    required this.kind,
    this.date,
    this.hymnId,
  });

  NogmAward get award => NogmAward(stars, coupons);

  NogmEventType get eventType => switch (kind) {
        eid => NogmEventType.eid,
        night => NogmEventType.night,
        _ => NogmEventType.hymn,
      };

  factory NogmItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return NogmItem(
      id: doc.id,
      seasonId: (d['seasonId'] ?? '').toString(),
      title: (d['title'] ?? '').toString(),
      stars: _int(d['stars']),
      coupons: _int(d['coupons']),
      order: _int(d['order']),
      kind: (d['kind'] ?? hymn).toString(),
      date: _ts(d['date']),
      hymnId: d['hymnId']?.toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'seasonId': seasonId,
        'title': title,
        'stars': stars,
        'coupons': coupons,
        'order': order,
        'kind': kind,
        'date': date == null ? null : Timestamp.fromDate(date!),
        'hymnId': hymnId,
      };
}

/// A child's running totals for a season (`nogmProgress/{seasonId}_{uid}`).
class NogmProgress {
  final String id;
  final String seasonId;
  final String userId;
  final String userClass;
  final String userGender;
  final int starPoints;
  final int pendingCoupons;
  final bool starReached;
  final bool couponsPaid;

  /// Events recorded per type (hymn, night, eid, quiz).
  final Map<String, int> counters;

  const NogmProgress({
    required this.id,
    required this.seasonId,
    required this.userId,
    this.userClass = '',
    this.userGender = '',
    this.starPoints = 0,
    this.pendingCoupons = 0,
    this.starReached = false,
    this.couponsPaid = false,
    this.counters = const {},
  });

  factory NogmProgress.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final c = d['counters'];
    return NogmProgress(
      id: doc.id,
      seasonId: (d['seasonId'] ?? '').toString(),
      userId: (d['userId'] ?? '').toString(),
      userClass: (d['userClass'] ?? '').toString(),
      userGender: (d['userGender'] ?? '').toString(),
      starPoints: _int(d['starPoints']),
      pendingCoupons: _int(d['pendingCoupons']),
      starReached: d['starReached'] == true,
      couponsPaid: d['couponsPaid'] == true,
      counters: c is Map
          ? {for (final e in c.entries) e.key.toString(): _int(e.value)}
          : const {},
    );
  }
}

/// A weekly timed competition (`nogmQuizzes/{id}`). The answer key lives in
/// `private/key` and is never read by children.
class NogmQuizModel {
  final String id;
  final String seasonId;
  final int week;
  final String title;
  final List<String> targetClasses;
  final List<BibleQuizQuestion> questions;
  final DateTime? opensAt;
  final DateTime? closesAt;
  final int durationSec;
  final int baseStars;
  final int baseCoupons;
  final int firstBonusPercent;
  final String firstSolverUid;
  final String firstSolverName;

  const NogmQuizModel({
    required this.id,
    required this.seasonId,
    this.week = 0,
    required this.title,
    this.targetClasses = const [],
    this.questions = const [],
    this.opensAt,
    this.closesAt,
    this.durationSec = 60,
    this.baseStars = 0,
    this.baseCoupons = 0,
    this.firstBonusPercent = 0,
    this.firstSolverUid = '',
    this.firstSolverName = '',
  });

  /// Most stars one attempt can give (perfect score and first solver).
  int get maxStars => baseStars + baseStars * firstBonusPercent ~/ 100;

  bool isOpen(DateTime now) =>
      (opensAt == null || !now.isBefore(opensAt!)) &&
      (closesAt == null || !now.isAfter(closesAt!));

  factory NogmQuizModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return NogmQuizModel(
      id: doc.id,
      seasonId: (d['seasonId'] ?? '').toString(),
      week: _int(d['week']),
      title: (d['title'] ?? '').toString(),
      targetClasses: [
        for (final c in (d['targetClasses'] as List?) ?? const []) c.toString(),
      ],
      questions: [
        for (final q in (d['questions'] as List?) ?? const [])
          if (q is Map) BibleQuizQuestion.fromMap(Map<String, dynamic>.from(q)),
      ],
      opensAt: _ts(d['opensAt']),
      closesAt: _ts(d['closesAt']),
      durationSec: _int(d['durationSec'], 60),
      baseStars: _int(d['baseStars']),
      baseCoupons: _int(d['baseCoupons']),
      firstBonusPercent: _int(d['firstBonusPercent']),
      firstSolverUid: (d['firstSolverUid'] ?? '').toString(),
      firstSolverName: (d['firstSolverName'] ?? '').toString(),
    );
  }
}

/// A child's single attempt (`nogmQuizzes/{id}/attempts/{uid}`), written by
/// the `nogm-quiz` Edge Function.
class NogmQuizAttempt {
  final int startedAtMs;
  final bool submitted;
  final int correctCount;
  final int total;
  final int starsAwarded;
  final int couponsAwarded;
  final bool firstSolver;

  const NogmQuizAttempt({
    required this.startedAtMs,
    required this.submitted,
    this.correctCount = 0,
    this.total = 0,
    this.starsAwarded = 0,
    this.couponsAwarded = 0,
    this.firstSolver = false,
  });

  factory NogmQuizAttempt.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return NogmQuizAttempt(
      startedAtMs: _int(d['startedAtMs']),
      submitted: d['submitted'] == true,
      correctCount: _int(d['correctCount']),
      total: _int(d['totalQuestions']),
      starsAwarded: _int(d['starsAwarded']),
      couponsAwarded: _int(d['couponsAwarded']),
      firstSolver: d['firstSolver'] == true,
    );
  }
}
