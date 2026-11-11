import 'package:church/core/models/family_scope.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// Re-stamps a child's history (attendance, points transactions, visits,
/// orders) with his current [FamilyScope] after a class/gender change, so the
/// new servant can see it.
///
/// Callers must run as elevated staff (unscoped queries by user id).
class FamilyRestampService {
  final FirebaseFirestore _firestore;
  final Future<QuerySnapshot<Map<String, dynamic>>> Function(String userId)?
  _ordersQueryOverride;

  /// [ordersQuery] replaces the orders lookup (tests use it to simulate a
  /// `permission-denied`, which fake_cloud_firestore cannot enforce).
  FamilyRestampService({
    FirebaseFirestore? firestore,
    Future<QuerySnapshot<Map<String, dynamic>>> Function(String userId)?
        ordersQuery,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _ordersQueryOverride = ordersQuery;

  static const int _batchLimit = 400;

  /// Restamps each user's history using the canonical scope of his current
  /// `users` doc. Missing users are skipped. Returns docs updated (orders denied for the
  /// caller are skipped, not an error; see [restampUser]).
  Future<int> restampUsers(Iterable<String> userIds) async {
    var total = 0;
    for (final id in userIds) {
      final data = (await _firestore.collection('users').doc(id).get()).data();
      if (data == null) continue;
      total += (await restampUser(id, FamilyScope.fromUserData(data))).total;
    }
    return total;
  }

  /// Moves every user whose class is [fromClass] to [toClass] (batches
  /// <= 400), then restamps each moved user's history. Returns users moved.
  Future<int> renameClass(String fromClass, String toClass) async {
    final snap = await _firestore
        .collection('users')
        .where('userClass', isEqualTo: fromClass)
        .get();
    final docs = snap.docs;
    for (var i = 0; i < docs.length; i += _batchLimit) {
      final batch = _firestore.batch();
      for (final d in docs.skip(i).take(_batchLimit)) {
        batch.update(d.reference, {
          'userClass': toClass,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
    await restampUsers(docs.map((d) => d.id));
    return docs.length;
  }

  /// Rewrites the stamp on all of [userId]'s attendance (userId),
  /// pointsTransactions (userId) and visits (childId), then, separately, on
  /// orders (userId -> metadata.userClass/metadata.userGender).
  ///
  /// The three family collections are committed on their own, so a denied
  /// orders read/update (a super servant who is not a store admin) cannot
  /// block them. A `permission-denied` on the orders part is reported as
  /// [RestampResult.ordersSkipped] and is not an error: orders are re-stamped
  /// by `functions/backfill_order_classes.js` (orders are scoped in a later
  /// phase). Orders are still restamped when allowed (priest/admin/store
  /// admin). Any other error is rethrown.
  /// Skips docs already matching [scope].
  Future<RestampResult> restampUser(String userId, FamilyScope scope) async {
    final family = await _collect(
      scope,
      userId,
      const [('attendance', 'userId'), ('pointsTransactions', 'userId'),
          ('visits', 'childId')],
    );
    await _commit(family.updates);

    var ordersUpdated = 0;
    var ordersSkipped = false;
    try {
      final snap = await _ordersQuery(userId);
      final orders = _stale(snap, scope, nested: true);
      await _commit(orders);
      ordersUpdated = orders.length;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      ordersSkipped = true;
    }

    final result = RestampResult(
      attendance: family.counts['attendance'] ?? 0,
      pointsTransactions: family.counts['pointsTransactions'] ?? 0,
      visits: family.counts['visits'] ?? 0,
      orders: ordersUpdated,
      ordersSkipped: ordersSkipped,
    );
    debugPrint('FamilyRestamp $userId: $result');
    return result;
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _ordersQuery(String userId) =>
      (_ordersQueryOverride ??
          (id) => _firestore
              .collection('orders')
              .where('userId', isEqualTo: id)
              .get())(userId);

  Future<({Map<DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>
      updates, Map<String, int> counts})> _collect(
    FamilyScope scope,
    String userId,
    List<(String, String)> sources,
  ) async {
    final updates =
        <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
    final counts = <String, int>{};
    for (final (collection, field) in sources) {
      final snap = await _firestore
          .collection(collection)
          .where(field, isEqualTo: userId)
          .get();
      final stale = _stale(snap, scope);
      counts[collection] = stale.length;
      updates.addAll(stale);
    }
    return (updates: updates, counts: counts);
  }

  Map<DocumentReference<Map<String, dynamic>>, Map<String, dynamic>> _stale(
    QuerySnapshot<Map<String, dynamic>> snap,
    FamilyScope scope, {
    bool nested = false,
  }) {
    final out =
        <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
    for (final doc in snap.docs) {
      final data = doc.data();
      final Map<String, dynamic> current = nested
          ? (data['metadata'] is Map
                ? Map<String, dynamic>.from(data['metadata'] as Map)
                : const <String, dynamic>{})
          : data;
      if (current['userClass'] == scope.userClass &&
          current['userGender'] == scope.userGender) {
        continue;
      }
      out[doc.reference] = nested
          ? {
              'metadata.userClass': scope.userClass,
              'metadata.userGender': scope.userGender,
            }
          : scope.stampFields;
    }
    return out;
  }

  Future<void> _commit(
    Map<DocumentReference<Map<String, dynamic>>, Map<String, dynamic>> updates,
  ) async {
    final entries = updates.entries.toList();
    for (var i = 0; i < entries.length; i += _batchLimit) {
      final batch = _firestore.batch();
      for (final e in entries.skip(i).take(_batchLimit)) {
        batch.update(e.key, e.value);
      }
      await batch.commit();
    }
  }
}

/// Docs updated per collection by [FamilyRestampService.restampUser].
class RestampResult {
  final int attendance;
  final int pointsTransactions;
  final int visits;
  final int orders;

  /// True when the orders part was denied (`permission-denied`) and skipped.
  final bool ordersSkipped;

  const RestampResult({
    this.attendance = 0,
    this.pointsTransactions = 0,
    this.visits = 0,
    this.orders = 0,
    this.ordersSkipped = false,
  });

  int get total => attendance + pointsTransactions + visits + orders;

  @override
  String toString() =>
      'attendance=$attendance pointsTransactions=$pointsTransactions '
      'visits=$visits orders=${ordersSkipped ? 'skipped' : orders}';
}
