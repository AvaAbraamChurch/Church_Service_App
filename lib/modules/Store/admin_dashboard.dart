import 'dart:async';
import 'package:church/core/styles/button_themes.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:church/core/constants/strings.dart';
import 'package:church/core/models/store/order_model.dart';
import 'package:church/core/models/store/product_model.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/order_repository.dart';
import 'package:church/core/repositories/store_repository.dart';
import 'package:church/core/services/cloudinary_upload_service.dart';
import 'package:church/core/services/store_access_service.dart';
import 'package:church/core/services/user_classes_service.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/shared/store_update_required_screen.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';

import '../../core/styles/colors.dart';

class AdminDashboard extends StatefulWidget {
  final UserModel currentUser;

  const AdminDashboard({super.key, required this.currentUser});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final StoreRepository _storeRepo = StoreRepository();
  final OrderRepository _orderRepo = OrderRepository();
  bool _isCheckingAccess = true;
  bool _accessAllowed = true;

  /// Every class in the system. Store management is no longer scoped per
  /// admin: anyone who can open the store admin sees, and can assign products
  /// to, all classes. Loaded once from the users collection.
  List<String> _allClasses = <String>[];
  bool _classesLoaded = false;
  StreamSubscription<List<String>>? _classesSub;

  List<String> get _allowedClasses => _allClasses;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _checkStoreAccess();
    _classesSub =
        UserClassesService.getAvailableUserClasses().listen((classes) {
      if (!mounted) return;
      setState(() {
        _allClasses = classes;
        _classesLoaded = true;
      });
    });
  }

  Future<void> _checkStoreAccess() async {
    final allowed = await StoreAccessService.isStoreAccessAllowed();
    if (!mounted) return;
    setState(() {
      _accessAllowed = allowed;
      _isCheckingAccess = false;
    });
  }

  @override
  void dispose() {
    _classesSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingAccess) {
      return StitchScaffold(
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    if (!_accessAllowed) {
      return const StoreUpdateRequiredScreen();
    }
    return StitchScaffold(
      appBar: StitchPageHeader(
        title: 'لوحة تحكم المعرض',
        subtitle: 'المنتجات والطلبات',
        icon: Icons.storefront_rounded,
        actions: [
          StreamBuilder<bool>(
            stream: _storeRepo.watchStoreAvailability(),
            initialData: true,
            builder: (context, snapshot) {
              final isStoreOpen = snapshot.data ?? true;
              return IconButton(
                tooltip: isStoreOpen ? 'إغلاق المعرض' : 'فتح المعرض',
                icon: Icon(
                  isStoreOpen
                      ? Icons.store
                      : Icons.store_mall_directory_outlined,
                  color: isStoreOpen ? Colors.greenAccent : red300,
                ),
                onPressed: () async {
                  try {
                    await _storeRepo.setStoreAvailability(!isStoreOpen);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          !isStoreOpen
                              ? 'تم فتح المعرض للشراء'
                              : 'تم إغلاق المعرض مؤقتاً',
                        ),
                        backgroundColor: !isStoreOpen ? Colors.green : red500,
                      ),
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('فشل في تحديث حالة المعرض: $e'),
                        backgroundColor: red500,
                      ),
                    );
                  }
                },
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Admin Info Card
          Container(
            margin: EdgeInsets.all(16),
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Stitch.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Stitch.gold.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Stitch.gold.withValues(alpha: 0.2),
                  child: Icon(
                    Icons.admin_panel_settings,
                    size: 35,
                    color: Stitch.gold,
                  ),
                ),
                SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.currentUser.fullName,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        widget.currentUser.userType.label,
                        style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Tab Bar
          Container(
            margin: EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Stitch.card,
              borderRadius: BorderRadius.circular(25),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: Stitch.gold,
                borderRadius: BorderRadius.circular(25),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: Stitch.ground,
              unselectedLabelColor: Stitch.inkMuted,
              labelStyle: const TextStyle(
                fontFamily: 'Alexandria',
                fontWeight: FontWeight.bold,
              ),
              tabs: [
                Tab(text: 'نظرة عامة'),
                Tab(text: 'المنتجات'),
                Tab(text: 'الطلبات'),
              ],
            ),
          ),

          // Tab Views
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildOverviewTab(),
                _buildProductsTab(),
                _buildOrdersTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== OVERVIEW TAB ====================
  Widget _buildOverviewTab() {
    return StreamBuilder<List<OrderModel>>(
      stream: ordersStreamFor(widget.currentUser, _orderRepo),
      builder: (context, ordersSnapshot) {
        return StreamBuilder<List<ProductModel>>(
          stream: _storeRepo.watchProductsForClasses(_allowedClasses),
          builder: (context, productsSnapshot) {
            final orders = ordersSnapshot.data ?? [];
            final products = productsSnapshot.data ?? [];

            final pendingOrders = orders
                .where((o) => o.status == OrderStatus.pending)
                .length;
            final completedOrders = orders
                .where((o) => o.status == OrderStatus.completed)
                .length;
            final totalRevenue = orders
                .where((o) => o.status == OrderStatus.completed)
                .fold(0.0, (sum, order) => sum + order.total);
            final activeProducts = products.where((p) => p.isActive).length;
            final lowStockProducts = products
                .where((p) => p.stock < 10 && p.stock > 0)
                .length;
            final outOfStockProducts = products
                .where((p) => p.stock == 0)
                .length;

            return SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Statistics Grid
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.3,
                    children: [
                      _buildStatCard(
                        'إجمالي الطلبات',
                        orders.length.toString(),
                        Icons.shopping_bag_outlined,
                        teal500,
                      ),
                      _buildStatCard(
                        'قيد الانتظار',
                        pendingOrders.toString(),
                        Icons.hourglass_empty,
                        brown500,
                      ),
                      _buildStatCard(
                        'مكتملة',
                        completedOrders.toString(),
                        Icons.check_circle_outline,
                        Colors.green,
                      ),
                      _buildStatCard(
                        'الإيرادات',
                        '\$${totalRevenue.toStringAsFixed(2)}',
                        Icons.attach_money,
                        brown500,
                      ),
                      _buildStatCard(
                        'منتجات نشطة',
                        activeProducts.toString(),
                        Icons.inventory_2_outlined,
                        teal500,
                      ),
                      _buildStatCard(
                        'مخزون منخفض',
                        lowStockProducts.toString(),
                        Icons.warning_amber_outlined,
                        Colors.orange,
                      ),
                    ],
                  ),

                  SizedBox(height: 24),

                  // Out of Stock Alert
                  if (outOfStockProducts > 0)
                    Container(
                      padding: EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: red500.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: red500.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline, color: red500, size: 30),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'تنبيه مخزون',
                                  style: TextStyle(
                                    color: red300,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '$outOfStockProducts منتج نفذ من المخزون',
                                  style: TextStyle(color: red300, fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                  SizedBox(height: 24),

                  // Recent Orders
                  Text(
                    'أحدث الطلبات',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 12),
                  if (orders.isEmpty)
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'لا توجد طلبات',
                          style: TextStyle(color: Stitch.inkMuted, fontSize: 16),
                        ),
                      ),
                    )
                  else
                    ...orders.take(5).map((order) => _buildOrderCard(order)),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: 32),
          SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 4),
          Text(
            title,
            style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // ==================== PRODUCTS TAB ====================
  Widget _buildProductsTab() {
    return _AdminProductsTab(
      storeRepo: _storeRepo,
      allowedClasses: _allowedClasses,
      classesLoading: !_classesLoaded,
    );
  }

  // ==================== ORDERS TAB ====================
  Widget _buildOrdersTab() {
    return _AdminOrdersTab(
      orderRepo: _orderRepo,
      viewer: widget.currentUser,
      buildOrderCard: _buildOrderCard,
      allowedClasses: _allowedClasses,
    );
  }

  Widget _buildOrderCard(OrderModel order) {
    Color statusColor = switch (order.status) {
      OrderStatus.pending => brown500,
      OrderStatus.processing => Colors.blue,
      OrderStatus.completed => Colors.green,
      OrderStatus.cancelled => red500,
      OrderStatus.refunded => Colors.orange,
    };

    return Container(
      margin: EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: ExpansionTile(
        tilePadding: EdgeInsets.all(16),
        childrenPadding: EdgeInsets.all(16),
        leading: Container(
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.shopping_bag, color: statusColor, size: 24),
        ),
        title: Text(
          order.userName,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(height: 4),
            Text(
              'المبلغ: \$${order.total.toStringAsFixed(2)}',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
            ),
            SizedBox(height: 2),
            Row(
              children: [
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    order.status.label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                SizedBox(width: 8),
                _buildGenderBadge(order.metadata?['userGender'] as String?),
                SizedBox(width: 8),
                Text(
                  _formatDate(order.createdAt),
                  style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
        trailing: Icon(Icons.expand_more, color: Colors.white),
        children: [
          Divider(color: Colors.white.withValues(alpha: 0.12)),
          SizedBox(height: 8),

          // Order Details
          _buildOrderDetailRow('ال$child:', order.userName),
          if (order.userPhone != null)
            _buildOrderDetailRow('الهاتف:', order.userPhone!),

          // Admin Notes
          if (order.notes != null && order.notes!.isNotEmpty)
            Container(
              margin: EdgeInsets.only(top: 12, bottom: 12),
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: brown500.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: brown300.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.note_alt, color: brown300, size: 16),
                      SizedBox(width: 4),
                      Text(
                        'ملاحظات ال$servant:',
                        style: TextStyle(
                          color: brown300,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text(
                    order.notes!,
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ],
              ),
            ),

          SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              'المنتجات:',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          SizedBox(height: 8),

          // Order Items
          ...order.items.map(
            (item) => Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${item.productTitle} x${item.quantity}',
                      style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
                    ),
                  ),
                  Text(
                    '${item.totalPrice.toStringAsFixed(0)} كوبون',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),

          Divider(color: Colors.white.withValues(alpha: 0.12)),

          // Order Summary
          _buildOrderDetailRow(
            'المجموع الفرعي:',
            '${order.subtotal.toStringAsFixed(0)} كوبون',
          ),
          if (order.discount > 0)
            _buildOrderDetailRow(
              'الخصم:',
              '- ${order.discount.toStringAsFixed(0)} كوبون',
              valueColor: red300,
            ),
          _buildOrderDetailRow(
            'الإجمالي:',
            '${order.total.toStringAsFixed(0)} كوبون',
            valueColor: brown300,
            isBold: true,
          ),

          SizedBox(height: 16),

          // Action Buttons
          if (order.status == OrderStatus.pending ||
              order.status == OrderStatus.processing)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (order.status == OrderStatus.pending)
                  ElevatedButton.icon(
                    onPressed: () => _showUpdateOrderStatusDialog(
                      order,
                      OrderStatus.processing,
                    ),
                    icon: Icon(Icons.hourglass_empty, size: 18),
                    label: Text('معالجة'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: readableFilled(Colors.blue),
                      foregroundColor: onColorFor(readableFilled(Colors.blue)),
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                  ),
                if (order.status == OrderStatus.processing)
                  ElevatedButton.icon(
                    onPressed: () => _showUpdateOrderStatusDialog(
                      order,
                      OrderStatus.completed,
                    ),
                    icon: Icon(Icons.check_circle, size: 18),
                    label: Text('إكمال'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: readableFilled(Colors.green),
                      foregroundColor: onColorFor(readableFilled(Colors.green)),
                      padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: () => _showEditOrderSheet(order),
                  icon: Icon(Icons.edit, size: 18),
                  label: Text('تعديل'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: readableFilled(teal600),
                    foregroundColor: onColorFor(readableFilled(teal600)),
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _showCancelOrderDialog(order),
                  icon: Icon(Icons.cancel, size: 18),
                  label: Text('إلغاء'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: readableFilled(red500),
                    foregroundColor: onColorFor(readableFilled(red500)),
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildOrderDetailRow(
    String label,
    String value, {
    Color? valueColor,
    bool isBold = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: Stitch.inkMuted, fontSize: 13)),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? teal100,
              fontSize: 13,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // ==================== ORDER OPERATIONS ====================

  void _showUpdateOrderStatusDialog(OrderModel order, OrderStatus newStatus) {
    final notesController = TextEditingController(text: order.notes ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Stitch.ground,
        title: Text(
          newStatus == OrderStatus.processing ? 'معالجة الطلب' : 'إكمال الطلب',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'يمكنك إضافة ملاحظات للعميل (اختياري):',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
            ),
            SizedBox(height: 12),
            TextField(
              controller: notesController,
              style: TextStyle(color: Colors.white),
              maxLines: 4,
              decoration: InputDecoration(
                hintText:
                    'مثال: تم التجهيز وجاهز للاستلام من الكنيسة يوم الأحد',
                hintStyle: TextStyle(
                  color: Stitch.inkMuted.withValues(alpha: 0.5),
                  fontSize: 12,
                ),
                labelText: 'الملاحظات',
                labelStyle: TextStyle(color: Stitch.inkMuted),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: Stitch.inkMuted),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء', style: TextStyle(color: Stitch.inkMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _updateOrderStatus(
                order.id,
                newStatus,
                notes: notesController.text.trim().isEmpty
                    ? null
                    : notesController.text.trim(),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled((newStatus == OrderStatus.processing ? Colors.blue : Colors.green)),
              foregroundColor: onColorFor(readableFilled((newStatus == OrderStatus.processing ? Colors.blue : Colors.green))),
            ),
            child: Text('تأكيد'),
          ),
        ],
      ),
    );
  }

  void _showCancelOrderDialog(OrderModel order) {
    final notesController = TextEditingController(text: order.notes ?? '');

    // Check if order was paid with points
    final paidWithPoints = order.metadata?['paidWithPoints'] as bool? ?? false;
    final pointsDeducted = order.metadata?['pointsDeducted'] as int? ?? 0;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Stitch.ground,
        title: Text(
          'إلغاء الطلب',
          style: TextStyle(color: red300, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'هل أنت متأكد من إلغاء هذا الطلب؟',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 16),
            ),
            SizedBox(height: 16),

            // Show points refund notice if applicable
            if (paidWithPoints && pointsDeducted > 0) ...[
              Container(
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: brown500.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: brown300.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: brown300, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'سيتم إرجاع $pointsDeducted نقطة إلى حساب ال$child',
                        style: TextStyle(
                          color: brown300,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 16),
            ],

            Text(
              'يمكنك إضافة ملاحظات للعميل (اختياري):',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
            ),
            SizedBox(height: 12),
            TextField(
              controller: notesController,
              style: TextStyle(color: Colors.white),
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'مثال: تم إلغاء الطلب بسبب نفاد المخزون',
                hintStyle: TextStyle(
                  color: Stitch.inkMuted.withValues(alpha: 0.5),
                  fontSize: 12,
                ),
                labelText: 'سبب الإلغاء',
                labelStyle: TextStyle(color: Stitch.inkMuted),
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: Stitch.inkMuted),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('رجوع', style: TextStyle(color: Stitch.inkMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _updateOrderStatus(
                order.id,
                OrderStatus.cancelled,
                notes: notesController.text.trim().isEmpty
                    ? null
                    : notesController.text.trim(),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled(red500),
              foregroundColor: onColorFor(readableFilled(red500)),
            ),
            child: Text('تأكيد الإلغاء'),
          ),
        ],
      ),
    );
  }

  void _showEditOrderSheet(OrderModel order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditOrderSheet(
        order: order,
        orderRepo: _orderRepo,
        onSaved: () {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تعديل الطلب وتسوية النقاط والمخزون'),
              backgroundColor: Colors.green,
            ),
          );
        },
      ),
    );
  }

  Future<void> _updateOrderStatus(
    String orderId,
    OrderStatus status, {
    String? notes,
  }) async {
    try {
      await _orderRepo.updateOrderStatus(orderId, status, notes: notes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تحديث حالة الطلب'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل في تحديث حالة الطلب'),
          backgroundColor: red500,
        ),
      );
    }
  }

  // ==================== UTILITIES ====================

  String _formatDate(DateTime? date) {
    if (date == null) return 'غير محدد';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Widget _buildGenderBadge(String? genderCode) {
    if (genderCode == null || genderCode == 'ALL' || genderCode.isEmpty) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: teal500.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: teal500.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_alt_outlined, size: 11, color: Stitch.inkMuted),
            SizedBox(width: 3),
            Text('الكل', style: TextStyle(color: Stitch.inkMuted, fontSize: 10)),
          ],
        ),
      );
    }
    final isMale = genderCode == 'M';
    final color = isMale ? Colors.blue : Colors.pink;
    final icon = isMale ? Icons.male : Icons.female;
    final label = isMale ? 'ذكر' : 'أنثى';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================================
// Isolated Products Tab — has its own setState so typing in the search
// bar never triggers a rebuild of the parent AdminDashboard.
// =====================================================================
class _AdminProductsTab extends StatefulWidget {
  final StoreRepository storeRepo;
  final List<String> allowedClasses;
  final bool classesLoading;

  const _AdminProductsTab({
    required this.storeRepo,
    required this.allowedClasses,
    this.classesLoading = false,
  });

  @override
  State<_AdminProductsTab> createState() => _AdminProductsTabState();
}

class _AdminProductsTabState extends State<_AdminProductsTab> {
  final TextEditingController _searchController = TextEditingController();
  final CloudinaryUploadService _cloudinaryUploadService =
      CloudinaryUploadService();
  String _searchQuery = '';
  String? _selectedCategory;
  // null = all classes, otherwise a class name from widget.allowedClasses
  String? _selectedClassFilter;

  // Cached full list so filtering never triggers a new Firestore read.
  List<ProductModel> _allProducts = [];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ProductModel> get _filtered => _allProducts.where((p) {
    final q = _searchQuery.toLowerCase();
    final matchesSearch =
        q.isEmpty ||
        p.title.toLowerCase().contains(q) ||
        (p.description?.toLowerCase().contains(q) ?? false) ||
        (p.category?.toLowerCase().contains(q) ?? false);
    final matchesCategory =
        _selectedCategory == null || p.category == _selectedCategory;
    final matchesClass =
        _selectedClassFilter == null ||
        p.classIds.contains(_selectedClassFilter);
    return matchesSearch && matchesCategory && matchesClass;
  }).toList();

  List<String> get _categories =>
      _allProducts
          .map((p) => p.category)
          .where((c) => c != null && c.isNotEmpty)
          .cast<String>()
          .toSet()
          .toList()
        ..sort();

  @override
  Widget build(BuildContext context) {
    if (widget.allowedClasses.isEmpty) {
      if (widget.classesLoading) {
        return Center(child: CircularProgressIndicator(color: Stitch.inkMuted));
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.class_outlined, size: 64, color: Stitch.inkMuted),
              const SizedBox(height: 16),
              Text(
                'لا توجد فصول متاحة بعد',
                style: TextStyle(color: Colors.white, fontSize: 16),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'أضف مستخدمين لديهم فصول لتظهر هنا.',
                style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return StreamBuilder<List<ProductModel>>(
      stream: widget.storeRepo.watchProductsForClasses(widget.allowedClasses),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            _allProducts.isEmpty) {
          return Center(child: CircularProgressIndicator(color: Colors.white));
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'حدث خطأ: ${snapshot.error}',
              style: TextStyle(color: red500),
            ),
          );
        }

        // Update cached list without calling setState — the StreamBuilder
        // already schedules a rebuild when new data arrives.
        if (snapshot.hasData) {
          _allProducts = snapshot.data!;
        }

        final filtered = _filtered;
        final categories = _categories;

        return Column(
          children: [
            // ── Add Product Button ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: ElevatedButton.icon(
                onPressed: _showAddProductDialog,
                icon: const Icon(Icons.add),
                label: const Text('إضافة منتج جديد'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: readableFilled(teal500),
                  foregroundColor: onColorFor(readableFilled(teal500)),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            // ── Search bar ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: TextField(
                controller: _searchController,
                style: TextStyle(color: Colors.white),
                // Only setState here — rebuilds THIS widget only, not the page
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                decoration: InputDecoration(
                  hintText: 'ابحث عن منتج...',
                  hintStyle: TextStyle(color: Stitch.inkMuted.withValues(alpha: 0.7)),
                  prefixIcon: Icon(Icons.search, color: Stitch.inkMuted),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.clear, color: Stitch.inkMuted),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Stitch.card,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Stitch.inkMuted.withValues(alpha: 0.4),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Stitch.inkMuted),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),

            // ── Category filter chips ──
            if (categories.isNotEmpty)
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilterChip(
                        label: const Text('الكل'),
                        selected: _selectedCategory == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                        backgroundColor: Stitch.card,
                        selectedColor: teal500,
                        labelStyle: TextStyle(
                          color: _selectedCategory == null
                              ? Colors.white
                              : teal100,
                          fontWeight: _selectedCategory == null
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                        side: BorderSide(
                          color: _selectedCategory == null
                              ? teal500
                              : teal300.withValues(alpha: 0.4),
                        ),
                        showCheckmark: false,
                      ),
                    ),
                    ...categories.map((cat) {
                      final isSelected = _selectedCategory == cat;
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: FilterChip(
                          label: Text(cat),
                          selected: isSelected,
                          onSelected: (_) => setState(
                            () => _selectedCategory = isSelected ? null : cat,
                          ),
                          backgroundColor: Stitch.card,
                          selectedColor: teal500,
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : teal100,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                          side: BorderSide(
                            color: isSelected
                                ? teal500
                                : teal300.withValues(alpha: 0.4),
                          ),
                          showCheckmark: false,
                        ),
                      );
                    }),
                  ],
                ),
              ),

            // ── Results count ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  // Class filter chips (scoped to this admin's assigned classes)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _classChip(null, 'الكل'),
                          for (final className in widget.allowedClasses) ...[
                            const SizedBox(width: 8),
                            _classChip(className, className),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${filtered.length} منتج',
                    style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
                  ),
                ],
              ),
            ),

            // ── Products list ──
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off, size: 64, color: Stitch.inkMuted),
                          const SizedBox(height: 12),
                          Text(
                            'لا توجد منتجات مطابقة',
                            style: TextStyle(color: Stitch.inkMuted, fontSize: 16),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) =>
                          _buildProductCard(filtered[index]),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _classChip(String? className, String label) {
    final isSelected = _selectedClassFilter == className;
    return GestureDetector(
      onTap: () => setState(() => _selectedClassFilter = className),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? teal500.withValues(alpha: 0.25)
              : Stitch.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? teal500 : Colors.white.withValues(alpha: 0.12),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.class_outlined,
              size: 13,
              color: isSelected ? teal500 : teal300,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? teal500 : teal300,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _productClassesBadge(List<String> classIds) {
    if (classIds.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: red500.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: red500.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.warning_amber_rounded, size: 11, color: red300),
            const SizedBox(width: 3),
            Text('بدون فصل', style: TextStyle(color: red300, fontSize: 10)),
          ],
        ),
      );
    }
    const maxShown = 3;
    final shown = classIds.take(maxShown).toList();
    final remaining = classIds.length - shown.length;
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        ...shown.map(
          (className) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: teal500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: teal500.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.class_outlined, size: 11, color: Stitch.inkMuted),
                const SizedBox(width: 3),
                Text(
                  className,
                  style: TextStyle(
                    color: Stitch.inkMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (remaining > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: teal500.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: teal500.withValues(alpha: 0.4)),
            ),
            child: Text(
              '+$remaining',
              style: TextStyle(
                color: Stitch.inkMuted,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
      ],
    );
  }

  // ── Product card ──
  Widget _buildProductCard(ProductModel product) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: product.isActive
              ? Colors.white.withValues(alpha: 0.12)
              : red300.withValues(alpha: 0.3),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: product.imageUrls.isNotEmpty
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedNetworkImage(
                  imageUrl: product.imageUrls.first,
                  width: 60,
                  height: 60,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => SizedBox(
                    width: 60,
                    height: 60,
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  errorWidget: (_, __, ___) => Container(
                    width: 60,
                    height: 60,
                    color: teal500.withValues(alpha: 0.2),
                    child: Icon(Icons.broken_image, color: Stitch.inkMuted),
                  ),
                ),
              )
            : Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: teal500.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.image, color: Stitch.inkMuted),
              ),
        title: Text(
          product.title,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: _productClassesBadge(product.classIds)),
                if (product.category != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Stitch.card,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    child: Text(
                      product.category!,
                      style: TextStyle(color: Stitch.inkMuted, fontSize: 10),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'السعر: \$${product.price.toStringAsFixed(2)}',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
            ),
            Text(
              'المخزون: ${product.stock}',
              style: TextStyle(
                color: product.stock == 0
                    ? red300
                    : product.stock < 10
                    ? Colors.orange
                    : teal300,
                fontSize: 14,
              ),
            ),
            if (product.discount != null && product.discount! > 0)
              Text(
                'خصم: ${product.discount}%',
                style: TextStyle(color: red300, fontSize: 14),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!product.isActive)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: red500,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'غير نشط',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: Colors.white),
              color: teal700,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      Text('تعديل', style: TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'toggle',
                  child: Row(
                    children: [
                      Icon(
                        product.isActive
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        product.isActive ? 'إخفاء' : 'إظهار',
                        style: TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete, color: red500, size: 20),
                      const SizedBox(width: 8),
                      Text('حذف', style: TextStyle(color: red500)),
                    ],
                  ),
                ),
              ],
              onSelected: (value) {
                if (value == 'edit') {
                  _showEditProductDialog(product);
                } else if (value == 'toggle') {
                  _toggleStatus(product);
                } else if (value == 'delete') {
                  _deleteProduct(product);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── CRUD helpers ──

  /// Checkbox list letting the admin pick which of their assigned classes a
  /// product should be visible to. A store admin can only ever choose from
  /// `widget.allowedClasses` — every class in the system (store management
  /// is not scoped per admin).
  Widget _classSelector({
    required Set<String> selectedClasses,
    required void Function(Set<String> updated) onChanged,
  }) {
    return Align(
      alignment: Alignment.centerRight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الفصول التي يظهر بها المنتج',
            style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          ...widget.allowedClasses.map((className) {
            final isSelected = selectedClasses.contains(className);
            return CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: teal500,
              checkColor: Colors.white,
              value: isSelected,
              title: Text(className, style: TextStyle(color: Colors.white)),
              onChanged: (checked) {
                final updated = Set<String>.from(selectedClasses);
                if (checked == true) {
                  updated.add(className);
                } else {
                  updated.remove(className);
                }
                onChanged(updated);
              },
            );
          }),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: Stitch.inkMuted),
    enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Stitch.inkMuted)),
    focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white)),
  );

  Future<String?> _pickAndUploadProductImage() async {
    final selectedImage = await _cloudinaryUploadService.pickImageFromGallery();
    if (selectedImage == null) {
      return null;
    }

    return _cloudinaryUploadService.uploadProductImage(selectedImage);
  }

  void _showAddProductDialog() {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final stockCtrl = TextEditingController();
    final discountCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
    // A store admin can only assign products to classes they're scoped to.
    final Set<String> selectedClasses = {};

    showDialog(
      context: context,
      builder: (ctx) {
        bool isUploadingImage = false;
        String? imageUploadError;

        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: Stitch.ground,
            title: Text('إضافة منتج جديد', style: TextStyle(color: Colors.white)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    style: TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('اسم المنتج'),
                  ),
                  const SizedBox(height: 12),
                  _classSelector(
                    selectedClasses: selectedClasses,
                    onChanged: (updated) => setDialogState(() {
                      selectedClasses
                        ..clear()
                        ..addAll(updated);
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    style: TextStyle(color: Colors.white),
                    maxLines: 3,
                    decoration: _fieldDecoration('الوصف'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: priceCtrl,
                    style: TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: _fieldDecoration('السعر'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: stockCtrl,
                    style: TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: _fieldDecoration('الكمية المتوفرة'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: discountCtrl,
                    style: TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: _fieldDecoration('نسبة الخصم (اختياري)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: categoryCtrl,
                    style: TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('الفئة'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: imageCtrl,
                    style: TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('رابط الصورة'),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: isUploadingImage
                          ? null
                          : () async {
                              setDialogState(() {
                                isUploadingImage = true;
                                imageUploadError = null;
                              });
                              try {
                                final uploadedUrl =
                                    await _pickAndUploadProductImage();
                                if (uploadedUrl != null) {
                                  imageCtrl.text = uploadedUrl;
                                }
                              } catch (e) {
                                imageUploadError = 'فشل رفع الصورة: $e';
                              } finally {
                                setDialogState(() {
                                  isUploadingImage = false;
                                });
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: readableFilled(teal500),
                        foregroundColor: onColorFor(readableFilled(teal500)),
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        isUploadingImage
                            ? 'جارٍ الرفع...'
                            : 'رفع الصورة إلى Cloudinary',
                      ),
                    ),
                  ),
                  if (isUploadingImage)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(),
                    ),
                  if (!_cloudinaryUploadService.isConfigured)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Cloudinary غير مهيأ. أضف CLOUDINARY_CLOUD_NAME و CLOUDINARY_UPLOAD_PRESET عبر --dart-define.',
                        style: TextStyle(color: brown300, fontSize: 12),
                      ),
                    ),
                  if (imageUploadError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        imageUploadError!,
                        style: TextStyle(color: red300, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('إلغاء', style: TextStyle(color: Stitch.inkMuted)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: readableFilled(teal500),
                  foregroundColor: onColorFor(readableFilled(teal500)),
                ),
                onPressed: isUploadingImage
                    ? null
                    : () async {
                        if (titleCtrl.text.isEmpty ||
                            priceCtrl.text.isEmpty ||
                            stockCtrl.text.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('يرجى ملء الحقول المطلوبة'),
                              backgroundColor: red500,
                            ),
                          );
                          return;
                        }
                        if (selectedClasses.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text(
                                'يرجى اختيار فصل واحد على الأقل',
                              ),
                              backgroundColor: red500,
                            ),
                          );
                          return;
                        }
                        try {
                          final product = ProductModel(
                            id: '',
                            title: titleCtrl.text,
                            description: descCtrl.text.isEmpty
                                ? null
                                : descCtrl.text,
                            price: double.parse(priceCtrl.text),
                            stock: int.parse(stockCtrl.text),
                            discount: discountCtrl.text.isEmpty
                                ? null
                                : int.parse(discountCtrl.text),
                            category: categoryCtrl.text.isEmpty
                                ? null
                                : categoryCtrl.text,
                            imageUrls: imageCtrl.text.isEmpty
                                ? []
                                : [imageCtrl.text],
                            classIds: selectedClasses.toList(),
                            isActive: true,
                            // Sentinel that is NOT null / 'ALL' / 'M' / 'F', so the
                            // old gender-based store (builds from before class
                            // gating) filters this product OUT and shows an empty
                            // store. New builds ignore userGender and filter by
                            // classIds, so they are unaffected. Keep this value in
                            // sync with functions/block_old_store_versions.js.
                            userGender: 'CLASS_ONLY',
                            createdAt: DateTime.now(),
                          );
                          await widget.storeRepo.createProduct(product);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم إضافة المنتج بنجاح'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('فشل في إضافة المنتج: $e'),
                              backgroundColor: red500,
                            ),
                          );
                        }
                      },
                child: const Text('إضافة'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEditProductDialog(ProductModel product) {
    final titleCtrl = TextEditingController(text: product.title);
    final descCtrl = TextEditingController(text: product.description ?? '');
    final priceCtrl = TextEditingController(text: product.price.toString());
    final stockCtrl = TextEditingController(text: product.stock.toString());
    final discountCtrl = TextEditingController(
      text: product.discount?.toString() ?? '',
    );
    final categoryCtrl = TextEditingController(text: product.category ?? '');
    final imageCtrl = TextEditingController(
      text: product.imageUrls.isNotEmpty ? product.imageUrls.first : '',
    );
    // Only classes this admin is scoped to are editable; any classes the
    // product already had outside that scope are preserved untouched.
    final Set<String> selectedClasses = product.classIds
        .where((c) => widget.allowedClasses.contains(c))
        .toSet();
    final List<String> otherClasses = product.classIds
        .where((c) => !widget.allowedClasses.contains(c))
        .toList();

    showDialog(
      context: context,
      builder: (ctx) {
        bool isUploadingImage = false;
        String? imageUploadError;

        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            backgroundColor: Stitch.ground,
            title: Text('تعديل المنتج', style: TextStyle(color: Colors.white)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    style: TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('اسم المنتج'),
                  ),
                  const SizedBox(height: 12),
                  _classSelector(
                    selectedClasses: selectedClasses,
                    onChanged: (updated) => setDialogState(() {
                      selectedClasses
                        ..clear()
                        ..addAll(updated);
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    style: TextStyle(color: Colors.white),
                    maxLines: 3,
                    decoration: _fieldDecoration('الوصف'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: priceCtrl,
                    style: TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: _fieldDecoration('السعر'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: stockCtrl,
                    style: TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: _fieldDecoration('الكمية المتوفرة'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: discountCtrl,
                    style: TextStyle(color: Colors.white),
                    keyboardType: TextInputType.number,
                    decoration: _fieldDecoration('نسبة الخصم (اختياري)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: categoryCtrl,
                    style: TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('الفئة'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: imageCtrl,
                    style: TextStyle(color: Colors.white),
                    decoration: _fieldDecoration('رابط الصورة'),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: isUploadingImage
                          ? null
                          : () async {
                              setDialogState(() {
                                isUploadingImage = true;
                                imageUploadError = null;
                              });
                              try {
                                final uploadedUrl =
                                    await _pickAndUploadProductImage();
                                if (uploadedUrl != null) {
                                  imageCtrl.text = uploadedUrl;
                                }
                              } catch (e) {
                                imageUploadError = 'فشل رفع الصورة: $e';
                              } finally {
                                setDialogState(() {
                                  isUploadingImage = false;
                                });
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: readableFilled(teal500),
                        foregroundColor: onColorFor(readableFilled(teal500)),
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(
                        isUploadingImage
                            ? 'جارٍ الرفع...'
                            : 'رفع الصورة إلى Cloudinary',
                      ),
                    ),
                  ),
                  if (isUploadingImage)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(),
                    ),
                  if (!_cloudinaryUploadService.isConfigured)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Cloudinary غير مهيأ. أضف CLOUDINARY_CLOUD_NAME و CLOUDINARY_UPLOAD_PRESET عبر --dart-define.',
                        style: TextStyle(color: brown300, fontSize: 12),
                      ),
                    ),
                  if (imageUploadError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        imageUploadError!,
                        style: TextStyle(color: red300, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('إلغاء', style: TextStyle(color: Stitch.inkMuted)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: readableFilled(teal500),
                  foregroundColor: onColorFor(readableFilled(teal500)),
                ),
                onPressed: isUploadingImage
                    ? null
                    : () async {
                        if (selectedClasses.isEmpty && otherClasses.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text(
                                'يرجى اختيار فصل واحد على الأقل',
                              ),
                              backgroundColor: red500,
                            ),
                          );
                          return;
                        }
                        try {
                          final updated = product.copyWith(
                            title: titleCtrl.text,
                            description: descCtrl.text.isEmpty
                                ? null
                                : descCtrl.text,
                            price: double.parse(priceCtrl.text),
                            stock: int.parse(stockCtrl.text),
                            discount: discountCtrl.text.isEmpty
                                ? null
                                : int.parse(discountCtrl.text),
                            category: categoryCtrl.text.isEmpty
                                ? null
                                : categoryCtrl.text,
                            imageUrls: imageCtrl.text.isEmpty
                                ? []
                                : [imageCtrl.text],
                            classIds: [...selectedClasses, ...otherClasses],
                            updatedAt: DateTime.now(),
                          );
                          await widget.storeRepo.updateProduct(updated);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم تحديث المنتج بنجاح'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('فشل في تحديث المنتج: $e'),
                              backgroundColor: red500,
                            ),
                          );
                        }
                      },
                child: const Text('حفظ'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _toggleStatus(ProductModel product) async {
    try {
      await widget.storeRepo.toggleActiveStatus(product.id, !product.isActive);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            product.isActive ? 'تم إخفاء المنتج' : 'تم إظهار المنتج',
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('فشل في تحديث حالة المنتج'),
          backgroundColor: red500,
        ),
      );
    }
  }

  Future<void> _deleteProduct(ProductModel product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Stitch.ground,
        title: Text('تأكيد الحذف', style: TextStyle(color: Colors.white)),
        content: Text(
          'هل أنت متأكد من حذف "${product.title}"؟',
          style: TextStyle(color: Stitch.inkMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('إلغاء', style: TextStyle(color: Stitch.inkMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled(red500),
              foregroundColor: onColorFor(readableFilled(red500)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.storeRepo.deleteProduct(product.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم حذف المنتج بنجاح'),
            backgroundColor: Colors.green,
          ),
        );
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('فشل في حذف المنتج'),
            backgroundColor: red500,
          ),
        );
      }
    }
  }
}

// =====================================================================
// Isolated Orders Tab — has its own setState for gender filter so it
// never triggers a rebuild of the parent AdminDashboard.
// =====================================================================
class _AdminOrdersTab extends StatefulWidget {
  final OrderRepository orderRepo;
  final UserModel viewer;
  final Widget Function(OrderModel order) buildOrderCard;

  /// Every class in the system (store management is not scoped per admin).
  /// Only orders whose buyer's class is in this list are shown.
  final List<String> allowedClasses;

  const _AdminOrdersTab({
    required this.orderRepo,
    required this.viewer,
    required this.buildOrderCard,
    required this.allowedClasses,
  });

  @override
  State<_AdminOrdersTab> createState() => _AdminOrdersTabState();
}

class _AdminOrdersTabState extends State<_AdminOrdersTab> {
  // null = all, 'M' = male, 'F' = female
  String? _selectedGender;
  List<OrderModel> _allOrders = [];

  /// Servants only see their own family, so the gender filter is hidden.
  late final FamilyScope? _scope = FamilyScope.restrictionFor(widget.viewer);
  bool get _isServantView => _scope != null;

  List<OrderModel> get _filtered => _allOrders.where((o) {
    // Class scope: only orders whose buyer's class is one this admin manages.
    // Orders created before class stamping have no `userClass` and are hidden
    // until backfilled (see functions/backfill_order_classes.js).
    final orderClass = (o.metadata?['userClass'] as String?)?.trim();
    if (orderClass == null ||
        orderClass.isEmpty ||
        !widget.allowedClasses.contains(orderClass)) {
      return false;
    }
    if (_isServantView || _selectedGender == null) return true;
    final g = o.metadata?['userGender'] as String?;
    return g == _selectedGender;
  }).toList();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<OrderModel>>(
      stream: ordersStreamFor(widget.viewer, widget.orderRepo),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            _allOrders.isEmpty) {
          return Center(child: CircularProgressIndicator(color: Colors.white));
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              'حدث خطأ: ${snapshot.error}',
              style: TextStyle(color: red500),
            ),
          );
        }
        if (snapshot.hasData) _allOrders = snapshot.data!;

        final filtered = _filtered;

        final scope = _scope;
        if (scope != null && !scope.isComplete) {
          return Center(
            child: Text(
              'بيانات أسرتك غير مكتملة',
              style: TextStyle(color: Stitch.inkMuted, fontSize: 18),
            ),
          );
        }

        return Column(
          children: [
            // ── Gender filter bar ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  if (!_isServantView) ...[
                    Text(
                      'فلترة:',
                      style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
                    ),
                    const SizedBox(width: 10),
                    _genderChip(
                      null,
                      'الكل',
                      Icons.people_alt_outlined,
                      teal500,
                    ),
                    const SizedBox(width: 8),
                    _genderChip('M', 'ذكر', Icons.male, Colors.blue),
                    const SizedBox(width: 8),
                    _genderChip('F', 'أنثى', Icons.female, Colors.pink),
                  ],
                  const Spacer(),
                  Text(
                    '${filtered.length} طلب',
                    style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
                  ),
                ],
              ),
            ),

            // ── Bulk cancel ──
            Builder(
              builder: (context) {
                final cancellable = filtered
                    .where(
                      (o) =>
                          o.status == OrderStatus.pending ||
                          o.status == OrderStatus.processing,
                    )
                    .toList();
                if (cancellable.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmCancelAll(cancellable),
                      icon: const Icon(Icons.cancel_schedule_send, size: 18),
                      label: Text('إلغاء كل الطلبات (${cancellable.length})'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: red300,
                        side: BorderSide(color: red500.withValues(alpha: 0.6)),
                      ),
                    ),
                  ),
                );
              },
            ),

            // ── Orders list ──
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.shopping_cart_outlined,
                            size: 80,
                            color: Stitch.inkMuted,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'لا توجد طلبات',
                            style: TextStyle(color: Stitch.inkMuted, fontSize: 18),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) =>
                          widget.buildOrderCard(filtered[index]),
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmCancelAll(List<OrderModel> orders) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'إلغاء كل الطلبات؟',
          style: TextStyle(fontFamily: 'Alexandria'),
        ),
        content: Text(
          'سيتم إلغاء ${orders.length} طلب وإرجاع النقاط لأصحابها. '
          'لا يمكن التراجع عن هذا الإجراء.',
          style: const TextStyle(fontFamily: 'Alexandria'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(
              'تراجع',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled(red500),
              foregroundColor: onColorFor(readableFilled(red500)),
            ),
            child: const Text(
              'إلغاء الكل',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _cancelAll(orders);
    }
  }

  Future<void> _cancelAll(List<OrderModel> orders) async {
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    var success = 0;
    var failed = 0;
    for (final order in orders) {
      try {
        await widget.orderRepo.updateOrderStatus(
          order.id,
          OrderStatus.cancelled,
        );
        success++;
      } catch (_) {
        failed++;
      }
    }
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // close loader
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? 'تم إلغاء $success طلب'
              : 'تم إلغاء $success طلب، وفشل $failed',
          style: const TextStyle(fontFamily: 'Alexandria'),
        ),
      ),
    );
  }

  Widget _genderChip(String? code, String label, IconData icon, Color color) {
    final isSelected = _selectedGender == code;
    return GestureDetector(
      onTap: () => setState(() => _selectedGender = code),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.25)
              : Stitch.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : Colors.white.withValues(alpha: 0.12),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: isSelected ? color : teal300),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? color : teal300,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Bottom sheet for a store admin to edit an order's items — change quantity
/// or remove items. Shows the new total and the coupon adjustment, then saves
/// atomically via OrderRepository.updateOrderItems.
class _EditOrderSheet extends StatefulWidget {
  final OrderModel order;
  final OrderRepository orderRepo;
  final VoidCallback onSaved;
  const _EditOrderSheet({
    required this.order,
    required this.orderRepo,
    required this.onSaved,
  });

  @override
  State<_EditOrderSheet> createState() => _EditOrderSheetState();
}

class _EditOrderSheetState extends State<_EditOrderSheet> {
  late List<OrderItem> _items;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _items = List<OrderItem>.from(widget.order.items);
  }

  double get _newTotal => _items.fold<double>(0, (s, i) => s + i.totalPrice);
  int get _newPoints => _newTotal.round();
  int get _oldPoints =>
      (widget.order.metadata?['pointsDeducted'] as int?) ??
      widget.order.total.round();
  int get _delta => _oldPoints - _newPoints; // >0 refund to child

  bool get _changed =>
      _items.length != widget.order.items.length ||
      _newPoints != _oldPoints ||
      !_sameQuantities();

  bool _sameQuantities() {
    if (_items.length != widget.order.items.length) return false;
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].productId != widget.order.items[i].productId ||
          _items[i].quantity != widget.order.items[i].quantity) {
        return false;
      }
    }
    return true;
  }

  void _setQty(int index, int qty) {
    if (qty < 1) return;
    setState(() => _items[index] = _items[index].copyWith(quantity: qty));
  }

  void _remove(int index) => setState(() => _items.removeAt(index));

  Future<void> _save() async {
    if (_items.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await widget.orderRepo.updateOrderItems(widget.order, _items);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذّر حفظ التعديل: $e'),
          backgroundColor: red500,
        ),
      );
    }
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: teal700,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: brown300.withValues(alpha: 0.3)),
        ),
        child: Icon(icon, color: Colors.white, size: 16),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        builder: (context, scroll) {
          return Container(
            decoration: const BoxDecoration(
              color: teal900,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Stitch.inkMuted.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(18, 14, 18, 4),
                  child: Row(
                    children: [
                      Icon(Icons.edit, color: brown300, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'تعديل الطلب',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: _items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(28),
                          child: Text(
                            'لا توجد أصناف. ألغِ الطلب بدلاً من تركه فارغاً.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Stitch.inkMuted),
                          ),
                        )
                      : ListView.separated(
                          controller: scroll,
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          itemCount: _items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            final it = _items[i];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: teal800.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: brown300.withValues(alpha: 0.18),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          it.productTitle,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${it.discountedPrice.toStringAsFixed(0)} كوبون / قطعة',
                                          style: TextStyle(
                                            color: Stitch.inkMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  _stepBtn(Icons.remove,
                                      () => _setQty(i, it.quantity - 1)),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    child: Text(
                                      '${it.quantity}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  _stepBtn(Icons.add,
                                      () => _setQty(i, it.quantity + 1)),
                                  IconButton(
                                    onPressed: () => _remove(i),
                                    icon: Icon(Icons.delete_outline,
                                        color: red300),
                                    tooltip: 'حذف',
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    18,
                    14,
                    18,
                    20 + MediaQuery.of(context).viewInsets.bottom,
                  ),
                  decoration: BoxDecoration(
                    color: teal800.withValues(alpha: 0.5),
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(18)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('الإجمالي الجديد',
                              style: TextStyle(color: Stitch.inkMuted, fontSize: 13)),
                          Text(
                            '$_newPoints كوبون',
                            style: const TextStyle(
                              color: brown300,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                      if (_delta != 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _delta > 0
                                    ? 'يُرد للمخدوم'
                                    : 'يُخصم من المخدوم',
                                style:
                                    TextStyle(color: Stitch.inkMuted, fontSize: 13),
                              ),
                              Text(
                                '${_delta.abs()} كوبون',
                                style: TextStyle(
                                  color: _delta > 0
                                      ? Colors.greenAccent
                                      : red300,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: (_items.isEmpty || !_changed || _saving)
                              ? null
                              : _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brown300,
                            foregroundColor: teal900,
                            disabledBackgroundColor:
                                teal700.withValues(alpha: 0.5),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text(
                                  'حفظ التعديل',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
