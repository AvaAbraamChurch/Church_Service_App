import 'package:church/core/services/event_notifier.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/family_scope.dart';
import '../models/user/user_model.dart';
import '../utils/family_query.dart';
import '../models/store/order_model.dart';

/// Repository for managing orders with Firestore integration.
class OrderRepository {
  final FirebaseFirestore _firestore;
  final String _collectionPath;

  OrderRepository({
    FirebaseFirestore? firestore,
    String collectionPath = 'orders',
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _collectionPath = collectionPath;

  CollectionReference get _ordersCollection =>
      _firestore.collection(_collectionPath);

  static const int childMonthlyPurchaseLimit = 2;

  // ==================== STREAM METHODS ====================

  /// Stream all orders in real-time
  Stream<List<OrderModel>> watchAllOrders() {
    return _ordersCollection
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => OrderModel.fromFirestore(
                  doc.data() as Map<String, dynamic>,
                  doc.id,
                ),
              )
              .toList(),
        );
  }

  /// Stream only the orders of one family (class + gender), newest first.
  /// Requires the composite index on
  /// `metadata.userClass, metadata.userGender, createdAt DESC`.
  Stream<List<OrderModel>> watchFamilyOrders(FamilyScope scope) {
    return _ordersCollection
        .inFamily(
          scope,
          classField: 'metadata.userClass',
          genderField: 'metadata.userGender',
        )
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => OrderModel.fromFirestore(
                  doc.data() as Map<String, dynamic>,
                  doc.id,
                ),
              )
              .toList(),
        );
  }

  /// Stream orders by status
  Stream<List<OrderModel>> watchOrdersByStatus(OrderStatus status) {
    return _ordersCollection
        .where('status', isEqualTo: status.code)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => OrderModel.fromFirestore(
                  doc.data() as Map<String, dynamic>,
                  doc.id,
                ),
              )
              .toList(),
        );
  }

  /// Stream orders by user
  Stream<List<OrderModel>> watchOrdersByUser(String userId) {
    return _ordersCollection
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => OrderModel.fromFirestore(
                  doc.data() as Map<String, dynamic>,
                  doc.id,
                ),
              )
              .toList(),
        );
  }

  /// Stream purchased item quantity for the current month (excludes cancelled/refunded).
  Stream<int> watchUserPurchasedItemCountForCurrentMonth(String userId) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final nextMonthStart = DateTime(now.year, now.month + 1, 1);

    return _ordersCollection
        .where('userId', isEqualTo: userId)
        .where(
          'createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart),
        )
        .where('createdAt', isLessThan: Timestamp.fromDate(nextMonthStart))
        .snapshots()
        .map((snapshot) => _sumPurchasedItems(snapshot.docs));
  }

  /// Stream pending orders
  Stream<List<OrderModel>> watchPendingOrders() {
    return watchOrdersByStatus(OrderStatus.pending);
  }

  /// Stream a single order
  Stream<OrderModel?> watchOrder(String orderId) {
    return _ordersCollection.doc(orderId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return OrderModel.fromFirestore(
        doc.data() as Map<String, dynamic>,
        doc.id,
      );
    });
  }

  // ==================== FUTURE METHODS ====================

  /// Get all orders
  Future<List<OrderModel>> getAllOrders() async {
    try {
      final snapshot = await _ordersCollection.get();

      return snapshot.docs
          .map(
            (doc) => OrderModel.fromFirestore(
              doc.data() as Map<String, dynamic>,
              doc.id,
            ),
          )
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch orders: $e');
    }
  }

  /// Get order by ID
  Future<OrderModel?> getOrderById(String orderId) async {
    try {
      final doc = await _ordersCollection.doc(orderId).get();
      if (!doc.exists) return null;

      return OrderModel.fromFirestore(
        doc.data() as Map<String, dynamic>,
        doc.id,
      );
    } catch (e) {
      throw Exception('Failed to fetch order: $e');
    }
  }

  /// Get orders by status
  Future<List<OrderModel>> getOrdersByStatus(OrderStatus status) async {
    try {
      final snapshot = await _ordersCollection
          .where('status', isEqualTo: status.code)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map(
            (doc) => OrderModel.fromFirestore(
              doc.data() as Map<String, dynamic>,
              doc.id,
            ),
          )
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch orders by status: $e');
    }
  }

  /// Get orders by user
  Future<List<OrderModel>> getOrdersByUser(String userId) async {
    try {
      final snapshot = await _ordersCollection
          .where('userId', isEqualTo: userId)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map(
            (doc) => OrderModel.fromFirestore(
              doc.data() as Map<String, dynamic>,
              doc.id,
            ),
          )
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch orders by user: $e');
    }
  }

  /// Get purchased item quantity for the current month (excludes cancelled/refunded).
  Future<int> getUserPurchasedItemCountForCurrentMonth(String userId) async {
    try {
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final nextMonthStart = DateTime(now.year, now.month + 1, 1);

      final snapshot = await _ordersCollection
          .where('userId', isEqualTo: userId)
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart),
          )
          .where('createdAt', isLessThan: Timestamp.fromDate(nextMonthStart))
          .get();

      return _sumPurchasedItems(snapshot.docs);
    } catch (e) {
      throw Exception('Failed to fetch monthly purchased item count: $e');
    }
  }

  int _sumPurchasedItems(List<QueryDocumentSnapshot> docs) {
    int totalPurchasedItems = 0;

    for (final doc in docs) {
      final order = OrderModel.fromFirestore(
        doc.data() as Map<String, dynamic>,
        doc.id,
      );

      if (order.status == OrderStatus.cancelled ||
          order.status == OrderStatus.refunded) {
        continue;
      }

      totalPurchasedItems += order.items.fold<int>(
        0,
        (sum, item) => sum + item.quantity,
      );
    }

    return totalPurchasedItems;
  }

  // ==================== CREATE / UPDATE / DELETE ====================

  /// Create a new order
  Future<String> createOrder(OrderModel order) async {
    try {
      final orderData = order.toFirestore(includeId: false);
      orderData['createdAt'] = FieldValue.serverTimestamp();
      orderData['updatedAt'] = FieldValue.serverTimestamp();

      final docRef = await _ordersCollection.add(orderData);
      EventNotifier.instance.fire(
        NotifyEvent.orderCreated,
        'orders/${docRef.id}',
      );
      return docRef.id;
    } catch (e) {
      throw Exception('Failed to create order: $e');
    }
  }

  /// Update order
  Future<void> updateOrder(OrderModel order) async {
    try {
      final orderData = order.toFirestore(includeId: false);
      orderData['updatedAt'] = FieldValue.serverTimestamp();

      await _ordersCollection.doc(order.id).update(orderData);
    } catch (e) {
      throw Exception('Failed to update order: $e');
    }
  }

  /// Edit an order's items (store admin action).
  ///
  /// Atomically: recomputes subtotal/discount/total from [newItems], adjusts
  /// the buyer's coupon points by the difference (refund when the order
  /// shrinks, charge when it grows), restores or consumes product stock, and
  /// logs a pointsTransactions record. Mirrors the cancel/refund flow so the
  /// coupon economy stays consistent.
  Future<void> updateOrderItems(
    OrderModel order,
    List<OrderItem> newItems,
  ) async {
    if (newItems.isEmpty) {
      throw Exception('لا يمكن ترك الطلب بدون أصناف. ألغِ الطلب بدلاً من ذلك.');
    }

    final newSubtotal = newItems.fold<double>(
      0,
      (s, i) => s + i.price * i.quantity,
    );
    final newTotal = newItems.fold<double>(0, (s, i) => s + i.totalPrice);
    final newDiscount = newSubtotal - newTotal;
    final newPointsCost = newTotal.round();

    final metadata = order.metadata ?? <String, dynamic>{};
    final paidWithPoints = metadata['paidWithPoints'] as bool? ?? false;
    final oldPointsDeducted =
        metadata['pointsDeducted'] as int? ?? order.total.round();
    final userId = order.userId;

    final oldQty = <String, int>{};
    for (final it in order.items) {
      oldQty[it.productId] = (oldQty[it.productId] ?? 0) + it.quantity;
    }
    final newQty = <String, int>{};
    for (final it in newItems) {
      newQty[it.productId] = (newQty[it.productId] ?? 0) + it.quantity;
    }
    final productIds = {...oldQty.keys, ...newQty.keys};

    await _firestore.runTransaction((tx) async {
      final orderRef = _ordersCollection.doc(order.id);
      final userRef = _firestore.collection('users').doc(userId);

      // ---- reads first (Firestore requires all reads before writes) ----
      final userDoc = paidWithPoints ? await tx.get(userRef) : null;
      final prodRefs = <String, DocumentReference>{};
      final prodDocs = <String, DocumentSnapshot>{};
      for (final pid in productIds) {
        final ref = _firestore.collection('products').doc(pid);
        prodRefs[pid] = ref;
        prodDocs[pid] = await tx.get(ref);
      }

      // ---- points adjustment ----
      final delta = oldPointsDeducted - newPointsCost; // >0 refund, <0 charge
      int? previousBalance;
      int? newBalance;
      if (paidWithPoints && userDoc != null && userDoc.exists && delta != 0) {
        final current =
            (userDoc.data() as Map<String, dynamic>)['couponPoints'] as int? ??
            0;
        previousBalance = current;
        var updated = current + delta;
        if (updated < 0) updated = 0;
        newBalance = updated;
        tx.update(userRef, {
          'couponPoints': updated,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      // ---- stock: restore removed qty, consume added qty ----
      for (final pid in productIds) {
        final d = (oldQty[pid] ?? 0) - (newQty[pid] ?? 0);
        if (d != 0 && (prodDocs[pid]?.exists ?? false)) {
          tx.update(prodRefs[pid]!, {
            'stock': FieldValue.increment(d),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      // ---- order update ----
      tx.update(orderRef, {
        'items': newItems.map((i) => i.toMap()).toList(),
        'subtotal': newSubtotal,
        'discount': newDiscount,
        'total': newTotal,
        'metadata': {
          ...metadata,
          if (paidWithPoints) 'pointsDeducted': newPointsCost,
          'lastEditedByAdminAt': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // ---- audit log ----
      if (paidWithPoints && previousBalance != null && delta != 0) {
        final trxRef = _firestore.collection('pointsTransactions').doc();
        tx.set(trxRef, {
          'userId': userId,
          ...FamilyScope.fromUserData(
            userDoc!.data() as Map<String, dynamic>,
          ).stampFields,
          'orderId': order.id,
          'points': delta.abs(),
          'type': delta > 0 ? 'REFUND' : 'CHARGE',
          'reason': 'Order edited by store admin',
          'previousBalance': previousBalance,
          'newBalance': newBalance,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  /// Update order status
  Future<void> updateOrderStatus(
    String orderId,
    OrderStatus status, {
    String? notes,
  }) async {
    try {
      // Get order data to check if points need to be returned
      final orderDoc = await _ordersCollection.doc(orderId).get();
      if (!orderDoc.exists) {
        throw Exception('Order not found');
      }

      final orderData = orderDoc.data() as Map<String, dynamic>;
      final metadata = orderData['metadata'] as Map<String, dynamic>?;
      final userId = orderData['userId'] as String?;
      final cancelling =
          status == OrderStatus.cancelled || status == OrderStatus.refunded;
      // Refund / restock only what really happened. Before place-order,
      // checkouts marked orders paidWithPoints even when the deduction and
      // stock writes were silently denied by the rules.
      final charged = cancelling && metadata?['paidWithPoints'] == true
          ? await _hasDeduction(orderId, metadata!)
          : false;
      final stockTaken = charged || metadata?['placedBy'] == 'place-order';
      final paidWithPoints = charged;
      final pointsDeducted = metadata?['pointsDeducted'] as int? ?? 0;

      final updateData = {
        'status': status.code,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (notes != null) {
        updateData['notes'] = notes;
      }

      if (status == OrderStatus.completed) {
        updateData['completedAt'] = FieldValue.serverTimestamp();
      }
      // If order is being cancelled or refunded, attempt to return points
      // and restore product stock, but only once per order (idempotent).
      final refundProcessed = metadata?['refundProcessed'] as bool? ?? false;

      if ((status == OrderStatus.cancelled || status == OrderStatus.refunded) &&
          !refundProcessed &&
          userId != null) {
        final userRef = _firestore.collection('users').doc(userId);

        // Collect items for stock restoration
        final items = (orderData['items'] as List<dynamic>?)
            ?.map((i) => i as Map<String, dynamic>)
            .toList();

        try {
          // Primary attempt: transaction for atomicity
          await _firestore.runTransaction((transaction) async {
            final orderRef = _ordersCollection.doc(orderId);

            // Update order status and mark refundProcessed in metadata
            final orderUpdate = Map<String, dynamic>.from(updateData);
            orderUpdate['metadata'] = {
              ...?metadata,
              'refundProcessed': true,
              'refundProcessedAt': FieldValue.serverTimestamp(),
            };
            transaction.update(orderRef, orderUpdate);

            // Refund points if applicable
            if (paidWithPoints && pointsDeducted > 0) {
              final userDoc = await transaction.get(userRef);
              if (userDoc.exists) {
                final currentPoints =
                    (userDoc.data() as Map<String, dynamic>)['couponPoints']
                        as int? ??
                    0;
                final newPoints = currentPoints + pointsDeducted;

                transaction.update(userRef, {
                  'couponPoints': newPoints,
                  'updatedAt': FieldValue.serverTimestamp(),
                });

                final transactionRef = _firestore
                    .collection('pointsTransactions')
                    .doc();
                transaction.set(transactionRef, {
                  'userId': userId,
                  ...FamilyScope.fromUserData(
                    userDoc.data() as Map<String, dynamic>,
                  ).stampFields,
                  'orderId': orderId,
                  'points': pointsDeducted,
                  'type': 'REFUND',
                  'reason':
                      'Order ${status == OrderStatus.cancelled ? "cancelled" : "refunded"}',
                  'previousBalance': currentPoints,
                  'newBalance': newPoints,
                  'createdAt': FieldValue.serverTimestamp(),
                });
              }
            }

            // Restore stock for order items
            if (stockTaken && items != null && items.isNotEmpty) {
              for (final item in items) {
                final productId = item['productId'] as String?;
                final qty = (item['quantity'] as num?)?.toInt() ?? 0;
                if (productId != null && qty > 0) {
                  final prodRef = _firestore
                      .collection('products')
                      .doc(productId);
                  final prodDoc = await transaction.get(prodRef);
                  if (prodDoc.exists) {
                    transaction.update(prodRef, {
                      'stock': FieldValue.increment(qty),
                      'updatedAt': FieldValue.serverTimestamp(),
                    });
                  }
                }
              }
            }
          });
        } catch (txErr) {
          // Transaction failed — fall back to batch updates
          try {
            final batch = _firestore.batch();
            final orderRef = _ordersCollection.doc(orderId);

            final orderUpdate = Map<String, dynamic>.from(updateData);
            orderUpdate['metadata'] = {
              ...?metadata,
              'refundProcessed': true,
              'refundProcessedAt': FieldValue.serverTimestamp(),
            };
            batch.update(orderRef, orderUpdate);

            if (paidWithPoints && pointsDeducted > 0) {
              final userDoc = await userRef.get();
              if (userDoc.exists) {
                final currentPoints =
                    (userDoc.data() as Map<String, dynamic>)['couponPoints']
                        as int? ??
                    0;
                final newPoints = currentPoints + pointsDeducted;

                batch.update(userRef, {
                  'couponPoints': newPoints,
                  'updatedAt': FieldValue.serverTimestamp(),
                });

                final transactionRef = _firestore
                    .collection('pointsTransactions')
                    .doc();
                batch.set(transactionRef, {
                  'userId': userId,
                  ...FamilyScope.fromUserData(
                    userDoc.data() as Map<String, dynamic>,
                  ).stampFields,
                  'orderId': orderId,
                  'points': pointsDeducted,
                  'type': 'REFUND',
                  'reason':
                      'Order ${status == OrderStatus.cancelled ? "cancelled" : "refunded"}',
                  'previousBalance': currentPoints,
                  'newBalance': newPoints,
                  'createdAt': FieldValue.serverTimestamp(),
                });
              }
            }

            if (stockTaken && items != null && items.isNotEmpty) {
              for (final item in items) {
                final productId = item['productId'] as String?;
                final qty = (item['quantity'] as num?)?.toInt() ?? 0;
                if (productId != null && qty > 0) {
                  final prodRef = _firestore
                      .collection('products')
                      .doc(productId);
                  batch.update(prodRef, {
                    'stock': FieldValue.increment(qty),
                    'updatedAt': FieldValue.serverTimestamp(),
                  });
                }
              }
            }

            await batch.commit();
          } catch (fallbackErr) {
            throw Exception(
              'Transaction failed: $txErr; Fallback failed: $fallbackErr',
            );
          }
        }
      } else {
        // No refund/restore needed (either not a cancel/refund or already processed)
        await _ordersCollection.doc(orderId).update(updateData);
      }
      EventNotifier.instance.fire(NotifyEvent.orderStatus, 'orders/$orderId');
    } catch (e) {
      throw Exception('Failed to update order status: $e');
    }
  }

  /// Whether coupons were really taken for [orderId] (a DEDUCTION record
  /// exists). The family stamp filters let a family servant's query pass
  /// the pointsTransactions rules.
  Future<bool> _hasDeduction(
    String orderId,
    Map<String, dynamic> metadata,
  ) async {
    try {
      Query q = _firestore
          .collection('pointsTransactions')
          .where('orderId', isEqualTo: orderId)
          .where('type', isEqualTo: 'DEDUCTION');
      final cls = metadata['userClass'];
      final gender = metadata['userGender'];
      if (cls is String && cls.isNotEmpty)
        q = q.where('userClass', isEqualTo: cls);
      if (gender is String && gender.isNotEmpty) {
        q = q.where('userGender', isEqualTo: gender);
      }
      return (await q.limit(1).get()).docs.isNotEmpty;
    } catch (e) {
      // Can't tell: trust only orders the server placed (always charged).
      return metadata['placedBy'] == 'place-order';
    }
  }

  /// Delete order
  Future<void> deleteOrder(String orderId) async {
    try {
      await _ordersCollection.doc(orderId).delete();
    } catch (e) {
      throw Exception('Failed to delete order: $e');
    }
  }

  // ==================== STATISTICS ====================

  /// Get total order count
  Future<int> getTotalOrderCount() async {
    try {
      final snapshot = await _ordersCollection.get();
      return snapshot.size;
    } catch (e) {
      throw Exception('Failed to get order count: $e');
    }
  }

  /// Get order count by status
  Future<int> getOrderCountByStatus(OrderStatus status) async {
    try {
      final snapshot = await _ordersCollection
          .where('status', isEqualTo: status.code)
          .get();
      return snapshot.size;
    } catch (e) {
      throw Exception('Failed to get order count by status: $e');
    }
  }

  /// Get total revenue
  Future<double> getTotalRevenue() async {
    try {
      final snapshot = await _ordersCollection
          .where('status', isEqualTo: OrderStatus.completed.code)
          .get();

      double total = 0;
      for (var doc in snapshot.docs) {
        final data = doc.data() as Map<String, dynamic>;
        total += (data['total'] as num).toDouble();
      }
      return total;
    } catch (e) {
      throw Exception('Failed to get total revenue: $e');
    }
  }

  /// Get orders within date range
  Future<List<OrderModel>> getOrdersByDateRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final snapshot = await _ordersCollection
          .where(
            'createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate),
          )
          .where('createdAt', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map(
            (doc) => OrderModel.fromFirestore(
              doc.data() as Map<String, dynamic>,
              doc.id,
            ),
          )
          .toList();
    } catch (e) {
      throw Exception('Failed to fetch orders by date range: $e');
    }
  }

  /// Get revenue for date range
  Future<double> getRevenueByDateRange(
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final orders = await getOrdersByDateRange(startDate, endDate);
      return orders
          .where((order) => order.status == OrderStatus.completed)
          .fold<double>(0.0, (sum, order) => sum + order.total);
    } catch (e) {
      throw Exception('Failed to get revenue by date range: $e');
    }
  }
}

/// Picks the orders stream a store-admin [viewer] is allowed to see:
/// servants only see their own family's orders (an incomplete family yields
/// an empty stream), everyone else sees all orders.
Stream<List<OrderModel>> ordersStreamFor(
  UserModel viewer,
  OrderRepository repo,
) {
  final scope = FamilyScope.restrictionFor(viewer);
  if (scope == null) return repo.watchAllOrders();
  if (!scope.isComplete) return Stream.value(const <OrderModel>[]);
  return repo.watchFamilyOrders(scope);
}
