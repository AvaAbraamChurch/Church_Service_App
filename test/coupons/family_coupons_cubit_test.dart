// ignore_for_file: subtype_of_sealed_class
import 'package:church/core/blocs/coupons/family_coupons_cubit.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/repositories/local_points_repository.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'dart:async';
import 'package:church/core/services/coupon_notifier.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

class _Net implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      [ConnectivityResult.wifi];
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeLocal implements LocalPointsRepository {
  final List<Map<String, dynamic>> saved = [];
  @override
  Future<String> savePendingTransaction({
    required String userId,
    required int points,
    required String type,
    required String reason,
    String? orderId,
    String? adjustedBy,
  }) async {
    saved.add({'userId': userId, 'points': points});
    return 'k${saved.length}';
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _UsersSpy extends UsersRepository {
  final List<Source> sources = [];
  bool failServer = false;
  _UsersSpy(FirebaseFirestore f) : super(firestore: f);
  @override
  Future<List<UserModel>> fetchUsersByMultipleTypes(
    String userClass,
    List<String> userTypes,
    String gender, {
    Source source = Source.server,
  }) {
    sources.add(source);
    if (failServer && source == Source.server) {
      throw FirebaseException(plugin: 'firestore', code: 'unavailable');
    }
    return super.fetchUsersByMultipleTypes(userClass, userTypes, gender,
        source: source);
  }
}

class _GatedService extends CouponPointsService {
  final Completer<void> gate = Completer<void>();
  int calls = 0;
  _GatedService(FirebaseFirestore f)
      : super(
            firestore: f,
            localRepo: _FakeLocal(),
            connectivity: _Net(),
            notifier: _NoopNotifier());
  @override
  Future<Map<String, dynamic>> bulkSetPoints(List<String> userIds, int delta,
      String reason, String adjustedBy) async {
    calls++;
    await gate.future;
    return {'successCount': userIds.length, 'failureReasons': {}};
  }
}

class _NoopNotifier extends CouponNotifier {
  @override
  Future<void> notify({
    required String userId,
    required int delta,
    required String reason,
    required int newBalance,
  }) async {}
}

void main() {
  late FakeFirebaseFirestore fs;
  late _FakeLocal local;

  Future<void> child(String id, String name, String cls, String g,
      {int pts = 0}) async {
    await fs.collection('users').doc(id).set({
      'fullName': name,
      'userType': 'CH',
      'userClass': cls,
      'gender': g,
      'couponPoints': pts,
    });
  }

  UserModel viewer(String type, String cls, String g, {bool admin = false}) =>
      UserModel.fromMap({
        'fullName': 'V',
        'userType': type,
        'userClass': cls,
        'gender': g,
        'isAdmin': admin,
      }, id: 'viewer');

  FamilyCouponsCubit cubit(UserModel v, {bool online = true}) =>
      FamilyCouponsCubit(
        viewer: v,
        firestore: fs,
        isOnline: () async => online,
        points: CouponPointsService(
            firestore: fs,
            localRepo: local,
            connectivity: _Net(),
            notifier: _NoopNotifier()),
      );

  Future<void> tx(String uid, int pts, DateTime at,
      {String cls = 'X', String g = 'M', String? by, String type = ''}) async {
    await fs.collection('pointsTransactions').add({
      'userId': uid,
      'userClass': cls,
      'userGender': g,
      'type': type.isEmpty
          ? (pts >= 0 ? 'MANUAL_ADDITION' : 'MANUAL_DEDUCTION')
          : type,
      'points': pts,
      'reason': 'r',
      if (by != null) 'adjustedBy': by,
      'createdAt': Timestamp.fromDate(at),
    });
  }

  setUp(() async {
    fs = FakeFirebaseFirestore();
    local = _FakeLocal();
    await child('a1', 'مارك', 'X', 'M', pts: 10);
    await child('a2', 'مينا', 'X', 'F');
    await child('a3', 'بيشوي', 'Y', 'M');
  });

  test('servant sees only his family', () async {
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    expect(c.state.families.length, 1);
    expect(c.state.children.map((e) => e.child.id), ['a1']);
  });

  test('super servant sees families of his gender', () async {
    final c = cubit(viewer('SS', '', 'M'));
    await c.load();
    expect(c.state.families.map((f) => f.scope.userClass), ['X', 'Y']);
    expect(c.state.families.every((f) => f.scope.userGender == 'M'), isTrue);
  });

  test('priest sees all families', () async {
    final c = cubit(viewer('PR', '', 'M'));
    await c.load();
    expect(c.state.families.length, 3);
    expect(c.state.families.first.label, 'X — بنين');
  });

  test('isAdmin servant sees all families like a priest', () async {
    final c = cubit(viewer('SV', 'X', 'M', admin: true));
    await c.load();
    expect(c.state.families.length, 3);
    expect(c.state.error, isNull);
  });

  test('incomplete servant scope yields empty state', () async {
    final c = cubit(viewer('SV', '', 'M'));
    await c.load();
    expect(c.state.families, isEmpty);
    expect(c.state.children, isEmpty);
    expect(c.state.error, isNotNull);
    expect(c.state.loading, isFalse);
  });

  test('weekly totals per child', () async {
    await child('c1', 'كيرلس', 'X', 'M', pts: 60);
    final now = DateTime.now();
    final lastWeek = CouponPointsService.weekStartFriday()
        .subtract(const Duration(days: 3));
    await tx('c1', 10, now);
    await tx('c1', -3, now);
    await tx('c1', 50, lastWeek);
    await tx('a1', 5, now);
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    final c1 = c.state.children.firstWhere((e) => e.child.id == 'c1');
    expect(c1.weeklyGiven, 7);
    expect(c1.weeklyRemaining, 93);
    expect(c.state.weeklyDistributed, 12);
    expect(c.state.totalCoupons, 70);
    expect(c.state.childCount, 2);
  });

  test('search filters by name', () async {
    await child('c1', 'مَارِينا', 'X', 'M');
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    c.search('مار');
    expect(c.state.visible.map((e) => e.child.id).toSet(), {'a1', 'c1'});
    c.search('مارك');
    expect(c.state.visible.map((e) => e.child.id), ['a1']);
  });

  test('bulk summary counts', () async {
    await child('c1', 'ج', 'X', 'M');
    await child('c2', 'د', 'X', 'M');
    await tx('c2', 98, DateTime.now());
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    final r = await c.adjust(childIds: ['a1', 'c1', 'c2'], delta: 5, reason: 'x');
    expect(r.ok, 2);
    expect(r.capped, 1);
    expect(r.message, 'تم لـ 2، و1 وصلوا للحد الأسبوعي');
    expect(r.queuedOffline, isFalse);
  });

  test('unknown child counts as notFound and failed', () async {
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    final r = await c.adjust(childIds: ['ghost'], delta: 5, reason: 'x');
    expect(r.ok, 0);
    expect(r.notFound, 1);
    expect(r.failed, 1);
    expect(r.message, 'تم لـ 0، و1 فشلوا');
  });

  test('balances reload after adjust', () async {
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    await fs.collection('users').doc('a1').update({'couponPoints': 500});
    await c.adjust(childIds: ['a1'], delta: 5, reason: 'x');
    expect(c.state.children.single.balance, 505);
  });

  test('history resolves servant names', () async {
    await fs.collection('users').doc('sv9').set({'fullName': 'الخادم'});
    final base = DateTime.now().subtract(const Duration(days: 1));
    for (var i = 0; i < 25; i++) {
      await tx('a1', 1, base.add(Duration(minutes: i)), by: 'sv9');
    }
    await tx('a1', 2, base.add(const Duration(hours: 5)), by: 'ghost');
    final c = cubit(viewer('SV', 'X', 'M'));
    await c.load();
    final h = await c.history('a1');
    expect(h.length, 20);
    expect(h.first.points, 2);
    expect(h.first.adjustedByName, '—');
    expect(h[1].adjustedByName, 'الخادم');
    expect(h.first.createdAt.isAfter(h[1].createdAt), isTrue);
  });

  test('offline adjust reports queued', () async {
    final c = cubit(viewer('SV', 'X', 'M'), online: false);
    await c.load();
    final r = await c.adjust(childIds: ['a1'], delta: 5, reason: 'x');
    expect(r.queuedOffline, isTrue);
    expect(c.state.offline, isTrue);
  });

  test('children are read from the server source', () async {
    final spy = _UsersSpy(fs);
    final c = FamilyCouponsCubit(
      viewer: viewer('SV', 'X', 'M'),
      firestore: fs,
      users: spy,
      isOnline: () async => true,
    );
    await c.load();
    expect(spy.sources, [Source.server]);
    expect(c.state.offline, isFalse);
  });

  test('falls back to default source and marks offline', () async {
    final spy = _UsersSpy(fs)..failServer = true;
    final c = FamilyCouponsCubit(
      viewer: viewer('SV', 'X', 'M'),
      firestore: fs,
      users: spy,
      isOnline: () async => true,
    );
    await c.load();
    expect(spy.sources, [Source.server, Source.serverAndCache]);
    expect(c.state.offline, isTrue);
    expect(c.state.error, isNull);
    expect(c.state.children.single.child.id, 'a1');
  });

  test('second adjust while one is pending is ignored', () async {
    final svc = _GatedService(fs);
    final c = FamilyCouponsCubit(
      viewer: viewer('SV', 'X', 'M'),
      firestore: fs,
      points: svc,
      isOnline: () async => true,
    );
    await c.load();
    final first = c.adjust(childIds: ['a1'], delta: 5, reason: 'x');
    await Future<void>.delayed(Duration.zero);
    expect(c.state.adjusting, isTrue);
    final second = await c.adjust(childIds: ['a1'], delta: 5, reason: 'x');
    expect(second.busy, isTrue);
    expect(svc.calls, 1);
    svc.gate.complete();
    final r = await first;
    expect(r.ok, 1);
    expect(c.state.adjusting, isFalse);
  });

  test('weekly totals failure is non-fatal', () async {
    final c = FamilyCouponsCubit(
      viewer: viewer('SV', 'X', 'M'),
      firestore: fs,
      isOnline: () async => true,
      weeklyTotalsLoader: (FamilyScope _) async =>
          throw FirebaseException(plugin: 'firestore', code: 'failed-precondition'),
    );
    await c.load();
    expect(c.state.error, isNull);
    expect(c.state.weeklyUnavailable, isTrue);
    expect(c.state.children.single.balance, 10);
    expect(c.state.children.single.weeklyGiven, 0);
    expect(c.state.weeklyDistributed, 0);
  });
}
