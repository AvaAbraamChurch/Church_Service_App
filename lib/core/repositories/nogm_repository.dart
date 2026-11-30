import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/family_scope.dart';
import '../models/nogm/nogm_award_math.dart';
import '../models/nogm/nogm_models.dart';
import '../models/user/user_model.dart';
import '../utils/family_query.dart';
import '../utils/userType_enum.dart';

/// A business-rule failure of a «نجم الميلاد» write. [code] is one of
/// `family_incomplete`, `season_inactive`, `eid_disabled`, `not_child`.
class NogmException implements Exception {
  final String code;
  const NogmException(this.code);

  String get messageAr => switch (code) {
        'family_incomplete' => 'بيانات الأسرة ناقصة',
        'season_inactive' => 'الموسم غير مفعّل',
        'eid_disabled' => 'حضور قداس العيد لسه متفعلش',
        'not_child' => 'التسجيل للأطفال فقط',
        _ => 'حصل خطأ، حاول تاني',
      };

  @override
  String toString() => 'NogmException($code)';
}

/// Outcome of [NogmRepository.payoutSeasonCoupons].
class NogmPayoutResult {
  /// Children credited by this run.
  final int paid;

  /// Children with nothing to pay or already paid.
  final int skipped;

  /// Children whose payout failed; run it again to resume.
  final int failed;
  const NogmPayoutResult(
      {this.paid = 0, this.skipped = 0, this.failed = 0});
}

/// Season, items, progress and idempotent event recording for «نجم الميلاد».
///
/// Every per-child document (event, progress, badge) is stamped with the
/// child's family (`userClass`/`userGender`) so the Firestore rules can limit
/// a servant to their own family. A child with an incomplete family cannot be
/// recorded: the write would be rejected by the rules anyway.
class NogmRepository {
  final FirebaseFirestore _db;
  NogmRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  static const _timeout = Duration(seconds: 10);

  static String progressId(String seasonId, String uid) => '${seasonId}_$uid';
  static String eventId(
          String seasonId, NogmEventType t, String itemId, String uid) =>
      '${seasonId}_${t.key}_${itemId}_$uid';
  static String badgeId(String seasonId) => 'nogm_$seasonId';

  CollectionReference<Map<String, dynamic>> get _seasons =>
      _db.collection('nogmSeasons');
  CollectionReference<Map<String, dynamic>> get _events =>
      _db.collection('nogmEvents');
  CollectionReference<Map<String, dynamic>> get _progress =>
      _db.collection('nogmProgress');

  // ---------------------------------------------------------------- reads

  /// The first active season (by `startsAt`), or null.
  Stream<NogmSeason?> watchActiveSeason() =>
      _seasons.where('isActive', isEqualTo: true).snapshots().map((s) {
        if (s.docs.isEmpty) return null;
        final list = s.docs.map(NogmSeason.fromDoc).toList()
          ..sort((a, b) {
            final x = a.startsAt, y = b.startsAt;
            if (x == null && y == null) return 0;
            if (x == null) return 1;
            if (y == null) return -1;
            return x.compareTo(y);
          });
        return list.first;
      });

  Stream<NogmProgress?> watchProgress(String seasonId, String uid) => _progress
      .doc(progressId(seasonId, uid))
      .snapshots()
      .map((d) => d.exists ? NogmProgress.fromDoc(d) : null);

  /// Every child's progress this season, keyed by user id. A servant must
  /// pass their [scope] — the Firestore rules only allow a family-filtered
  /// query for them.
  Stream<Map<String, NogmProgress>> watchSeasonProgress(
    String seasonId, {
    FamilyScope? scope,
  }) {
    Query<Map<String, dynamic>> q =
        _progress.where('seasonId', isEqualTo: seasonId);
    if (scope != null) {
      q = q
          .where('userClass', isEqualTo: scope.userClass)
          .where('userGender', isEqualTo: scope.userGender);
    }
    return q.snapshots().map((s) => {
          for (final d in s.docs)
            d.data()['userId'].toString(): NogmProgress.fromDoc(d),
        });
  }

  /// Ids of the items (hymns, nights, quizzes) the child already has an event
  /// for this season.
  Stream<Set<String>> watchRecordedItemIds(String seasonId, String uid) =>
      _events
          .where('userId', isEqualTo: uid)
          .where('seasonId', isEqualTo: seasonId)
          .snapshots()
          .map((s) => {
                for (final d in s.docs)
                  if ((d.data()['itemId'] ?? '').toString().isNotEmpty)
                    d.data()['itemId'].toString(),
              });

  List<NogmItem> _sorted(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map(NogmItem.fromDoc).toList()
        ..sort((a, b) => a.order != b.order
            ? a.order.compareTo(b.order)
            : a.title.compareTo(b.title));

  Stream<List<NogmItem>> watchHymns(String seasonId) => _db
      .collection('nogmHymns')
      .where('seasonId', isEqualTo: seasonId)
      .snapshots()
      .map(_sorted);

  /// Koiak nights, plus the Eid liturgy when [includeEid]. With
  /// `includeEid: false` the query pins `kind == 'night'` — the Firestore
  /// rules only allow non-admins to list nights that provably aren't Eid.
  Stream<List<NogmItem>> watchNights(String seasonId,
      {required bool includeEid}) {
    Query<Map<String, dynamic>> q =
        _db.collection('nogmNights').where('seasonId', isEqualTo: seasonId);
    if (!includeEid) q = q.where('kind', isEqualTo: NogmItem.night);
    return q.snapshots().map(_sorted);
  }

  // --------------------------------------------------------------- writes

  void _validate(NogmSeason season, NogmEventType type, UserModel child) {
    if (!season.isActive) throw const NogmException('season_inactive');
    if (type == NogmEventType.eid && !season.eidAttendanceEnabled) {
      throw const NogmException('eid_disabled');
    }
    if (child.userType != UserType.child) throw const NogmException('not_child');
    if (!FamilyScope.ofUser(child).isComplete) {
      throw const NogmException('family_incomplete');
    }
  }

  /// Records that [child] did [item] (hymn memorised, night/Eid attended) and
  /// gives its stars/coupons. Idempotent: the event id is deterministic, so a
  /// second call (or a concurrent one) changes nothing and returns false.
  /// Writes the badge when this event makes the child reach the star.
  Future<bool> recordEvent({
    required NogmSeason season,
    required NogmEventType type,
    required NogmItem item,
    required UserModel child,
    required String recordedBy,
  }) async {
    _validate(season, type, child);
    final scope = FamilyScope.ofUser(child);
    final stamp = {'userId': child.id, ...scope.stampFields};
    final evRef = _events.doc(eventId(season.id, type, item.id, child.id));
    final pRef = _progress.doc(progressId(season.id, child.id));
    final bRef = _db
        .collection('users')
        .doc(child.id)
        .collection('badges')
        .doc(badgeId(season.id));
    final award = item.award;

    return _db.runTransaction<bool>((tx) async {
      final ev = await tx.get(evRef);
      if (ev.exists) return false;
      final p = await tx.get(pRef);
      final pd = p.data() ?? const <String, dynamic>{};
      final counters = <String, int>{
        for (final e in ((pd['counters'] as Map?) ?? const {}).entries)
          e.key.toString(): (e.value as num?)?.toInt() ?? 0,
      };
      final r = applyAward(
        starPoints: (pd['starPoints'] as num?)?.toInt() ?? 0,
        pendingCoupons: (pd['pendingCoupons'] as num?)?.toInt() ?? 0,
        alreadyReached: pd['starReached'] == true,
        award: award,
        starTarget: season.starTarget,
      );
      counters[type.key] = (counters[type.key] ?? 0) + 1;

      tx.set(evRef, {
        'seasonId': season.id,
        'type': type.key,
        'itemId': item.id,
        'itemTitle': item.title,
        ...stamp,
        'stars': award.stars,
        'coupons': award.coupons,
        'recordedBy': recordedBy,
        'createdAt': FieldValue.serverTimestamp(),
      });
      final progressData = {
        'seasonId': season.id,
        ...stamp,
        'starPoints': r.starPoints,
        'pendingCoupons': r.pendingCoupons,
        'starReached': (pd['starReached'] == true) || r.reachedNow,
        'couponsPaid': pd['couponsPaid'] == true,
        'counters': counters,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      // set() for a brand-new doc, update() otherwise (same result as a
      // merge, without relying on merge support inside transactions).
      if (p.exists) {
        tx.update(pRef, progressData);
      } else {
        tx.set(pRef, progressData);
      }
      if (r.reachedNow) {
        tx.set(bRef, {
          'seasonId': season.id,
          'title': 'نجم الميلاد',
          'kind': 'nogm',
          ...stamp,
          'awardedAt': FieldValue.serverTimestamp(),
        });
      }
      return true;
    }).timeout(_timeout);
  }

  /// Takes back a recorded event (a servant tapped the wrong child): deletes
  /// the event and subtracts the stars/coupons it gave (never below zero).
  /// The badge is **kept** once earned. Returns false if there was nothing
  /// to undo.
  Future<bool> undoEvent({
    required NogmSeason season,
    required NogmEventType type,
    required NogmItem item,
    required UserModel child,
    required String recordedBy,
  }) async {
    final evRef = _events.doc(eventId(season.id, type, item.id, child.id));
    final pRef = _progress.doc(progressId(season.id, child.id));
    final stamp = {
      'userId': child.id,
      ...FamilyScope.ofUser(child).stampFields,
    };

    return _db.runTransaction<bool>((tx) async {
      final ev = await tx.get(evRef);
      if (!ev.exists) return false;
      final p = await tx.get(pRef);
      final pd = p.data() ?? const <String, dynamic>{};
      final ed = ev.data()!;
      // Reverse what the event actually gave, not the item's current values.
      final r = reverseAward(
        starPoints: (pd['starPoints'] as num?)?.toInt() ?? 0,
        pendingCoupons: (pd['pendingCoupons'] as num?)?.toInt() ?? 0,
        award: NogmAward((ed['stars'] as num?)?.toInt() ?? 0,
            (ed['coupons'] as num?)?.toInt() ?? 0),
      );
      final counters = <String, int>{
        for (final e in ((pd['counters'] as Map?) ?? const {}).entries)
          e.key.toString(): (e.value as num?)?.toInt() ?? 0,
      };
      final n = (counters[type.key] ?? 0) - 1;
      counters[type.key] = n < 0 ? 0 : n;

      tx.delete(evRef);
      final progressData = {
        'seasonId': season.id,
        ...stamp,
        'starPoints': r.starPoints,
        'pendingCoupons': r.pendingCoupons,
        'counters': counters,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (p.exists) {
        tx.update(pRef, progressData);
      } else {
        // The progress doc went missing; keep the books consistent.
        tx.set(pRef, {
          ...progressData,
          'starReached': false,
          'couponsPaid': false,
        });
      }
      return true;
    }).timeout(_timeout);
  }

  // --------------------------------------------------------------- servant

  /// The children [viewer] may mark: a servant gets their own family only
  /// (same restriction as the attendance screens); a priest, super servant or
  /// admin gets everyone. Sorted by name.
  Stream<List<UserModel>> watchChildren(UserModel viewer) {
    final scope = FamilyScope.restrictionFor(viewer);
    Query<Map<String, dynamic>> q = _db
        .collection('users')
        .where('userType', isEqualTo: UserType.child.code);
    if (scope != null) q = q.where('userClass', isEqualTo: scope.userClass);
    return q.snapshots().map((s) {
      final list = [
        for (final d in s.docs) UserModel.fromMap(d.data(), id: d.id),
      ].where((u) => scope == null || FamilyScope.ofUser(u) == scope).toList()
        ..sort((a, b) => a.fullName.compareTo(b.fullName));
      return list;
    });
  }

  /// Ids of the children already recorded for [itemId] this season. A
  /// servant must pass their [scope] — the Firestore rules only allow a
  /// family-filtered query for them.
  Stream<Set<String>> watchRecordedChildIds(String seasonId, String itemId,
          {FamilyScope? scope}) =>
      _events
          .where('seasonId', isEqualTo: seasonId)
          .where('itemId', isEqualTo: itemId)
          .inFamily(scope)
          .snapshots()
          .map((s) => {for (final d in s.docs) (d.data()['userId'] ?? '').toString()});

  // ---------------------------------------------------------------- admin

  /// Every season, newest first (admin screen).
  Stream<List<NogmSeason>> watchSeasons() => _seasons.snapshots().map((s) {
        final list = s.docs.map(NogmSeason.fromDoc).toList()
          ..sort((a, b) => (b.startsAt ?? DateTime(1970))
              .compareTo(a.startsAt ?? DateTime(1970)));
        return list;
      });

  Future<void> saveSeason(NogmSeason season) =>
      _seasons.doc(season.id).set(season.toMap(), SetOptions(merge: true));

  /// The admin's switch that reveals Eid-liturgy attendance to servants and
  /// children.
  Future<void> setEidAttendance(String seasonId, bool enabled) =>
      _seasons.doc(seasonId).update({'eidAttendanceEnabled': enabled});

  CollectionReference<Map<String, dynamic>> _itemCollection(String kind) =>
      _db.collection(kind == NogmItem.hymn ? 'nogmHymns' : 'nogmNights');

  /// Creates (empty [NogmItem.id]) or updates a hymn / night / Eid item and
  /// returns its id.
  Future<String> saveItem(NogmItem item) async {
    final col = _itemCollection(item.kind);
    final ref = item.id.isEmpty ? col.doc() : col.doc(item.id);
    await ref.set(item.toMap(), SetOptions(merge: true));
    return ref.id;
  }

  /// Deletes an item. Events already recorded for it keep their stars.
  Future<void> deleteItem(NogmItem item) =>
      _itemCollection(item.kind).doc(item.id).delete();

  // --------------------------------------------------------------- payout

  /// Pays every child the coupons they collected this season (whether or not
  /// they reached the star), one transaction per child. Safe to run again:
  /// the transaction id `nogm_{seasonId}_{uid}` is deterministic and a paid
  /// child carries `couponsPaid: true`, so nobody is credited twice. Runs on
  /// an admin/priest device (the rules allow staff to credit coupons).
  Future<NogmPayoutResult> payoutSeasonCoupons({
    required String seasonId,
    required String paidBy,
    void Function(int done, int total)? onProgress,
  }) async {
    final snap = await _progress
        .where('seasonId', isEqualTo: seasonId)
        .get()
        .timeout(const Duration(seconds: 30));
    final docs = snap.docs;
    var paid = 0, skipped = 0, failed = 0, done = 0;
    for (final d in docs) {
      final data = d.data();
      final pending = (data['pendingCoupons'] as num?)?.toInt() ?? 0;
      if (pending <= 0 || data['couponsPaid'] == true) {
        skipped++;
      } else {
        try {
          final credited = await _payoutOne(
              seasonId: seasonId, progressRef: d.reference, paidBy: paidBy);
          credited ? paid++ : skipped++;
        } catch (_) {
          failed++;
        }
      }
      onProgress?.call(++done, docs.length);
    }
    return NogmPayoutResult(paid: paid, skipped: skipped, failed: failed);
  }

  Future<bool> _payoutOne({
    required String seasonId,
    required DocumentReference<Map<String, dynamic>> progressRef,
    required String paidBy,
  }) {
    return _db.runTransaction<bool>((tx) async {
      final p = await tx.get(progressRef);
      final pd = p.data();
      if (pd == null) return false;
      final uid = (pd['userId'] ?? '').toString();
      final pending = (pd['pendingCoupons'] as num?)?.toInt() ?? 0;
      if (uid.isEmpty || pending <= 0 || pd['couponsPaid'] == true) {
        return false;
      }
      final txRef =
          _db.collection('pointsTransactions').doc('nogm_${seasonId}_$uid');
      final userRef = _db.collection('users').doc(uid);
      final existing = await tx.get(txRef);
      final user = await tx.get(userRef);

      if (existing.exists) {
        // Credited by an earlier run that died before the flag was set.
        tx.update(progressRef, {'couponsPaid': true});
        return false;
      }
      if (!user.exists) throw StateError('user $uid not found');

      var scope = FamilyScope.fromUserData(user.data() ?? const {});
      if (!scope.isComplete) {
        scope = FamilyScope.fromUserData({
          'userClass': pd['userClass'],
          'gender': pd['userGender'],
        });
      }
      final current = (user.data()?['couponPoints'] as num?)?.toInt() ?? 0;
      final next = current + pending;
      tx.update(userRef, {
        'couponPoints': next,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(txRef, {
        'userId': uid,
        ...scope.stampFields,
        'points': pending,
        'type': 'ADDITION',
        'reason': 'مكافآت نجم الميلاد',
        'seasonId': seasonId,
        'adjustedBy': paidBy,
        'previousBalance': current,
        'newBalance': next,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(progressRef, {
        'couponsPaid': true,
        'paidCoupons': pending,
        'paidAt': FieldValue.serverTimestamp(),
        'paidBy': paidBy,
      });
      return true;
    }).timeout(_timeout);
  }

  /// Marks the whole season as paid out. Call only when
  /// [payoutSeasonCoupons] reported `failed == 0`.
  Future<void> markSeasonPaidOut(String seasonId, String paidBy) =>
      _seasons.doc(seasonId).update({
        'couponsPaidOut': true,
        'paidOutAt': FieldValue.serverTimestamp(),
        'paidOutBy': paidBy,
      });
}
