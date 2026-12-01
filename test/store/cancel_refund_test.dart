import 'package:church/core/models/store/order_model.dart';
import 'package:church/core/repositories/order_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeFirebaseFirestore fs;
  late OrderRepository repo;

  Future<void> seed({required bool charged, String? placedBy}) async {
    await fs.collection('users').doc('kid').set({
      'userType': 'CH', 'userClass': 'X', 'gender': 'M', 'couponPoints': 110,
    });
    await fs.collection('products').doc('pen').set({'title': 'قلم', 'stock': 3});
    await fs.collection('orders').doc('o1').set({
      'userId': 'kid',
      'items': [
        {'productId': 'pen', 'productTitle': 'قلم', 'price': 50, 'discountedPrice': 45, 'quantity': 2},
      ],
      'subtotal': 100, 'discount': 10, 'total': 90, 'status': 'PENDING',
      'metadata': {
        'userClass': 'X', 'userGender': 'M', 'paidWithPoints': true, 'pointsDeducted': 90,
        'placedBy': ?placedBy,
      },
    });
    if (charged) {
      await fs.collection('pointsTransactions').add({
        'userId': 'kid', 'userClass': 'X', 'userGender': 'M', 'orderId': 'o1',
        'points': -90, 'type': 'DEDUCTION',
      });
    }
  }

  setUp(() {
    fs = FakeFirebaseFirestore();
    repo = OrderRepository(firestore: fs);
  });

  test('cancelling a really-charged order refunds and restocks', () async {
    await seed(charged: true, placedBy: 'place-order');
    await repo.updateOrderStatus('o1', OrderStatus.cancelled);
    expect((await fs.doc('users/kid').get())['couponPoints'], 200);
    expect((await fs.doc('products/pen').get())['stock'], 5);
  });

  test('a test order that was never charged gets no refund and no restock',
      () async {
    await seed(charged: false);
    await repo.updateOrderStatus('o1', OrderStatus.cancelled);
    expect((await fs.doc('users/kid').get())['couponPoints'], 110);
    expect((await fs.doc('products/pen').get())['stock'], 3);
    expect((await fs.doc('orders/o1').get())['status'], 'CANCELLED');
  });

  test('an old order that was charged (no placedBy) still refunds', () async {
    await seed(charged: true);
    await repo.updateOrderStatus('o1', OrderStatus.cancelled);
    expect((await fs.doc('users/kid').get())['couponPoints'], 200);
    expect((await fs.doc('products/pen').get())['stock'], 5);
  });
}
