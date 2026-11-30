import 'package:church/core/blocs/coupons/family_coupons_state.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/core/utils/family_query.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_bloc/flutter_bloc.dart';

export 'package:church/core/blocs/coupons/family_coupons_state.dart';

class FamilyCouponsCubit extends Cubit<FamilyCouponsState> {
  final UserModel viewer;
  final FirebaseFirestore _firestore;
  final UsersRepository _users;
  final CouponPointsService _points;
  final Future<bool> Function() _isOnline;
  final Map<String, String> _names = {};
  final Future<Map<String, int>> Function(FamilyScope)? _weeklyLoader;

  FamilyCouponsCubit({
    required this.viewer,
    FirebaseFirestore? firestore,
    UsersRepository? users,
    CouponPointsService? points,
    Future<bool> Function()? isOnline,
    @visibleForTesting
    Future<Map<String, int>> Function(FamilyScope)? weeklyTotalsLoader,
  }) : _weeklyLoader = weeklyTotalsLoader,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _users = users ?? UsersRepository(firestore: firestore),
       _points = points ?? CouponPointsService(firestore: firestore),
       _isOnline = isOnline ?? _defaultIsOnline,
       super(const FamilyCouponsState(loading: true));

  static Future<bool> _defaultIsOnline() async {
    final r = await Connectivity().checkConnectivity();
    return r.contains(ConnectivityResult.mobile) ||
        r.contains(ConnectivityResult.wifi) ||
        r.contains(ConnectivityResult.ethernet);
  }

  /// Loads the families the viewer may see and selects the first one.
  Future<void> load() async {
    emit(state.copyWith(loading: true, clearError: true));
    try {
      final List<FamilyOption> families;
      if (viewer.userType == UserType.servant && !viewer.isAdmin) {
        final scope = FamilyScope.ofUser(viewer);
        if (!scope.isComplete) {
          emit(
            FamilyCouponsState(
              error: 'تعذر تحديد أسرتك',
              offline: !await _isOnline(),
            ),
          );
          return;
        }
        families = familyOptionsFor(viewer, const []);
      } else {
        final List<UserModel> kids;
        if (viewer.userType == UserType.priest || viewer.isAdmin) {
          kids = await _users.getUsersByMultipleTypesForPriest(['CH']).first;
        } else {
          kids = await _users.getUsersByMultipleTypesAndGender([
            'CH',
          ], viewer.gender.code).first;
        }
        families = familyOptionsFor(viewer, kids);
      }
      emit(state.copyWith(families: families, loading: false));
      if (families.isEmpty) {
        emit(state.copyWith(children: const [], selected: null));
        return;
      }
      await selectFamily(families.first);
    } catch (e) {
      emit(state.copyWith(loading: false, error: 'تعذر تحميل البيانات'));
    }
  }

  /// Loads the family's children and this week's manual coupons.
  Future<void> selectFamily(FamilyOption f) async {
    if (isClosed) return;
    emit(
      state.copyWith(
        loading: true,
        selected: f,
        selectedIds: const {},
        selecting: false,
        clearError: true,
      ),
    );
    try {
      // One-shot server read so balances are never stale; fall back to the
      // default (cache-capable) source when the server is unreachable.
      List<UserModel> kids;
      var fellBack = false;
      try {
        kids = await _users.fetchUsersByMultipleTypes(f.scope.userClass, [
          'CH',
        ], f.scope.userGender);
      } catch (_) {
        fellBack = true;
        kids = await _users.fetchUsersByMultipleTypes(
          f.scope.userClass,
          ['CH'],
          f.scope.userGender,
          source: Source.serverAndCache,
        );
      }
      var weekly = <String, int>{};
      var weeklyUnavailable = false;
      try {
        weekly = await (_weeklyLoader ?? _weeklyTotals)(f.scope);
      } catch (_) {
        weeklyUnavailable = true;
      }
      if (isClosed) return;
      final children = kids
          .map(
            (k) => ChildCoupons(
              child: k,
              balance: k.couponPoints,
              weeklyGiven: weekly[k.id] ?? 0,
            ),
          )
          .toList();
      final offline = fellBack || !await _isOnline();
      if (isClosed) return;
      emit(
        state.copyWith(
          loading: false,
          selected: f,
          children: children,
          offline: offline,
          weeklyUnavailable: weeklyUnavailable,
        ),
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, error: 'تعذر تحميل البيانات'));
    }
  }

  Future<Map<String, int>> _weeklyTotals(FamilyScope scope) async {
    final snap = await _firestore
        .collection('pointsTransactions')
        .inFamily(scope)
        .where(
          'createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(
            CouponPointsService.weekStartFriday(),
          ),
        )
        .get();
    final totals = <String, int>{};
    for (final doc in snap.docs) {
      final d = doc.data();
      final type = d['type'];
      if (type != 'MANUAL_ADDITION' && type != 'MANUAL_DEDUCTION') continue;
      final id = d['userId']?.toString();
      if (id == null) continue;
      final pts = d['points'];
      totals[id] = (totals[id] ?? 0) + (pts is num ? pts.toInt() : 0);
    }
    return totals;
  }

  void search(String q) => emit(state.copyWith(query: q));

  void toggleSelecting() => emit(
    state.copyWith(selecting: !state.selecting, selectedIds: const <String>{}),
  );

  void toggleChild(String id) {
    final ids = {...state.selectedIds};
    if (!ids.remove(id)) ids.add(id);
    emit(state.copyWith(selectedIds: ids));
  }

  void selectAll() => emit(
    state.copyWith(selectedIds: state.visible.map((c) => c.child.id).toSet()),
  );

  /// Adds ([delta] > 0) or deducts ([delta] < 0) coupons for [childIds].
  Future<AdjustResult> adjust({
    required List<String> childIds,
    required int delta,
    required String reason,
    bool correction = false,
  }) async {
    if (state.adjusting) return const AdjustResult(busy: true);
    emit(state.copyWith(adjusting: true));
    try {
      return await _adjust(childIds, delta, reason, correction);
    } finally {
      if (!isClosed) emit(state.copyWith(adjusting: false));
    }
  }

  Future<AdjustResult> _adjust(
    List<String> childIds,
    int delta,
    String reason,
    bool correction,
  ) async {
    final online = await _isOnline();
    // Normal adjustments keep the original call shape; only corrections pass
    // the extra flag.
    final r = correction
        ? await _points.bulkSetPoints(
            childIds,
            delta,
            reason,
            viewer.id,
            correction: true,
          )
        : await _points.bulkSetPoints(childIds, delta, reason, viewer.id);
    final reasons = Map<String, String>.from(
      (r['failureReasons'] as Map?) ?? const {},
    );
    int count(bool Function(String) t) => reasons.values.where(t).length;
    final result = AdjustResult(
      ok: r['successCount'] as int,
      capped: count((v) => v == 'weekly_limit'),
      insufficient: count((v) => v == 'insufficient_balance'),
      failed: count((v) => v != 'weekly_limit' && v != 'insufficient_balance'),
      notFound: count((v) => v == 'not_found'),
      queuedOffline: !online,
    );
    if (isClosed) return result;
    final f = state.selected;
    if (f != null) {
      await selectFamily(f);
    }
    if (isClosed) return result;
    emit(state.copyWith(offline: state.offline || !online));
    return result;
  }

  Future<List<CouponHistoryEntry>> history(
    String childId, {
    int limit = 20,
  }) async {
    FamilyScope? scope;
    for (final c in state.children) {
      if (c.child.id == childId) scope = FamilyScope.ofUser(c.child);
    }
    scope ??= state.selected?.scope;
    if (scope == null) return const [];
    final rows = await _points.getUserTransactionHistory(
      childId,
      scope: scope,
      limit: limit,
    );
    final out = <CouponHistoryEntry>[];
    for (final row in rows.take(limit)) {
      final ts = row['createdAt'];
      final by = row['adjustedBy']?.toString();
      out.add(
        CouponHistoryEntry(
          createdAt: ts is Timestamp ? ts.toDate() : DateTime.now(),
          points: (row['points'] as num?)?.toInt() ?? 0,
          reason: (row['reason'] ?? '').toString(),
          adjustedByName: by == null || by.isEmpty ? '—' : await _nameOf(by),
        ),
      );
    }
    return out;
  }

  Future<String> _nameOf(String id) async {
    final cached = _names[id];
    if (cached != null) return cached;
    String name = '—';
    try {
      final doc = await _firestore.collection('users').doc(id).get();
      final n = doc.data()?['fullName']?.toString();
      if (doc.exists && n != null && n.isNotEmpty) name = n;
    } catch (_) {}
    _names[id] = name;
    return name;
  }
}
