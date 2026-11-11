import 'dart:io';

import 'package:church/core/blocs/attendance/attendance_cubit.dart';
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/attendance/attendance_request_model.dart';
import 'package:church/core/models/attendance/visit_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/attendance_defaults_repository.dart';
import 'package:church/core/repositories/attendance_repository.dart';
import 'package:church/core/repositories/attendance_requests_repository.dart';
import 'package:church/core/repositories/local_attendance_repository.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/repositories/visit_repository.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/core/utils/visit_enum.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _FakeDefaults implements AttendanceDefaultsRepository {
  @override
  Future<Map<String, int>> getDefaults() async => {};
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeCoupons implements CouponPointsService {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

UserModel _servant() => UserModel(
      id: 'sv',
      shortId: 'sv',
      fullName: 'Servant',
      username: 'sv',
      email: 'sv@x.com',
      userType: UserType.servant,
      gender: Gender.male,
      userClass: 'Other',
      serviceType: ServiceType.values.first,
    );

AttendanceModel _legacy() => AttendanceModel(
      id: '',
      userId: 'c1',
      userName: 'Kid',
      userType: UserType.child,
      date: DateTime(2026, 1, 2),
      status: AttendanceStatus.present,
      createdAt: DateTime(2026, 1, 2),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFirebaseFirestore fs;
  late AttendanceCubit cubit;
  late Directory tmp;

  setUpAll(() async {
    // Pretend we are online.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => ['wifi'],
    );
    tmp = await Directory.systemTemp.createTemp('hive_stamp_test');
    Hive.init(tmp.path);
    await Hive.openBox('pending_attendance');
  });

  tearDownAll(() async {
    await Hive.close();
    await tmp.delete(recursive: true);
  });

  setUp(() async {
    await Hive.box('pending_attendance').clear();
    fs = FakeFirebaseFirestore();
    await fs.collection('users').doc('c1').set({
      'userClass': 'Lions',
      'gender': 'M',
    });
    cubit = AttendanceCubit(
      usersRepository: UsersRepository(firestore: fs),
      attendanceRepository: AttendanceRepository(firestore: fs),
      visitRepository: VisitRepository(firestore: fs),
      attendanceRequestsRepository: AttendanceRequestsRepository(firestore: fs),
      attendanceDefaultsRepository: _FakeDefaults(),
      couponPointsService: _FakeCoupons(),
    );
  });

  tearDown(() async => cubit.close());

  Future<Map<String, dynamic>> onlyDoc(String col) async {
    final snap = await fs.collection(col).get();
    expect(snap.docs.length, 1);
    return snap.docs.single.data();
  }

  test('syncPendingAttendances stamps legacy queued attendance', () async {
    await LocalAttendanceRepository().savePendingAttendance(_legacy());
    final res = await cubit.syncPendingAttendances();
    expect(res.syncedCount, 1);
    final doc = await onlyDoc('attendance');
    expect(doc['userClass'], 'Lions');
    expect(doc['userGender'], 'M');
  });

  test('takeAttendanceOfflineAware stamps legacy attendance', () async {
    await cubit.takeAttendanceOfflineAware(_legacy());
    final doc = await onlyDoc('attendance');
    expect(doc['userClass'], 'Lions');
    expect(doc['userGender'], 'M');
  });

  test('batchTakeAttendance stamps legacy attendance', () async {
    final r = await cubit.batchTakeAttendance([_legacy()]);
    expect(r.isOffline, isFalse);
    final doc = await onlyDoc('attendance');
    expect(doc['userClass'], 'Lions');
    expect(doc['userGender'], 'M');
  });

  test('batchTakeAttendance prefers cached users over a lookup', () async {
    cubit.users = [
      UserModel(
        id: 'c1',
        shortId: 'c1',
        fullName: 'Kid',
        username: 'c1',
        email: 'c1@x.com',
        userType: UserType.child,
        gender: Gender.female,
        userClass: 'Cached',
        serviceType: ServiceType.values.first,
      ),
    ];
    await cubit.batchTakeAttendance([_legacy()]);
    final doc = await onlyDoc('attendance');
    expect(doc['userClass'], 'Cached');
    expect(doc['userGender'], 'F');
  });

  test('acceptAttendanceRequest stamps from the child user doc', () async {
    cubit.currentUser = _servant();
    final reqRef = await fs.collection('attendance_requests').add({
      'childId': 'c1',
      'status': 'pending',
    });
    await cubit.acceptAttendanceRequest(
      AttendanceRequestModel(
        id: reqRef.id,
        childId: 'c1',
        childName: 'Kid',
        childClass: 'Lions',
        childGender: 'M',
        attendanceKey: 'mass',
        requestedDate: DateTime(2026, 1, 2),
        status: 'pending',
        createdAt: DateTime(2026, 1, 2),
      ),
    );
    final doc = await onlyDoc('attendance');
    expect(doc['userClass'], 'Lions');
    expect(doc['userGender'], 'M');
  });

  test('createOrMergeVisit stamps legacy visit', () async {
    await cubit.createOrMergeVisit(VisitModel(
      id: '',
      childId: 'c1',
      servantsId: const ['sv'],
      childName: 'Kid',
      servantsNames: const ['Servant'],
      userType: UserType.child,
      date: DateTime(2026, 1, 2, 10),
      visitType: VisitType.values.first,
    ));
    final doc = await onlyDoc('visits');
    expect(doc['userClass'], 'Lions');
    expect(doc['userGender'], 'M');
  });
}
