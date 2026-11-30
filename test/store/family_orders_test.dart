import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/order_repository.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _user({
  UserType type = UserType.servant,
  String userClass = 'X',
  Gender gender = Gender.male,
  bool isAdmin = false,
}) {
  return UserModel(
    id: 'u1',
    shortId: 's1',
    fullName: 'Test User',
    username: 'test',
    email: 'test@example.com',
    userType: type,
    gender: gender,
    userClass: userClass,
    serviceType: ServiceType.values.first,
    isAdmin: isAdmin,
  );
}

Map<String, dynamic> _order(
  String id,
  DateTime at, {
  String? cls,
  String? gender,
}) {
  return {
    'userId': 'buyer-$id',
    'userName': 'Buyer $id',
    'items': <Map<String, dynamic>>[],
    'subtotal': 10,
    'total': 10,
    'status': 'pending',
    'createdAt': Timestamp.fromDate(at),
    if (cls != null) 'metadata': {'userClass': cls, 'userGender': gender},
  };
}

void main() {
  late FakeFirebaseFirestore fs;
  late OrderRepository repo;

  setUp(() async {
    fs = FakeFirebaseFirestore();
    repo = OrderRepository(firestore: fs);
    final orders = fs.collection('orders');
    await orders
        .doc('a')
        .set(_order('a', DateTime(2026, 1, 1), cls: 'X', gender: 'M'));
    await orders
        .doc('b')
        .set(_order('b', DateTime(2026, 1, 3), cls: 'X', gender: 'M'));
    await orders
        .doc('c')
        .set(_order('c', DateTime(2026, 1, 2), cls: 'X', gender: 'F'));
    await orders
        .doc('d')
        .set(_order('d', DateTime(2026, 1, 4), cls: 'Y', gender: 'M'));
    await orders.doc('e').set(_order('e', DateTime(2026, 1, 5)));
  });

  test('watchFamilyOrders returns only family orders, newest first', () async {
    final result = await repo
        .watchFamilyOrders(const FamilyScope(userClass: 'X', userGender: 'M'))
        .first;
    expect(result.map((o) => o.id).toList(), ['b', 'a']);
  });

  group('ordersStreamFor', () {
    test('incomplete servant scope shows no orders', () async {
      final result = await ordersStreamFor(_user(userClass: '  '), repo).first;
      expect(result, isEmpty);
    });

    test('complete servant scope sees only family orders', () async {
      final result = await ordersStreamFor(_user(), repo).first;
      expect(result.map((o) => o.id).toList(), ['b', 'a']);
    });

    test('elevated viewers see all orders', () async {
      final result = await ordersStreamFor(
        _user(type: UserType.priest),
        repo,
      ).first;
      expect(result, hasLength(5));
    });

    test('admin servant sees all orders', () async {
      final result = await ordersStreamFor(
        _user(isAdmin: true),
        repo,
      ).first;
      expect(result, hasLength(5));
    });
  });
}
