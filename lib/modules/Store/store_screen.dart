import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:church/modules/Store/cart_screen.dart';
import 'package:church/modules/Store/order_tracking_screen.dart';
import 'package:church/shared/widgets.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/store/product_model.dart';
import '../../core/models/user/user_model.dart';
import '../../core/providers/cart_provider.dart';
import '../../core/repositories/order_repository.dart';
import '../../core/repositories/store_repository.dart';
import '../../core/services/store_access_service.dart';
import '../../core/styles/colors.dart';
import '../../core/utils/userType_enum.dart';
import '../../shared/store_update_required_screen.dart';
import '../../core/models/family_scope.dart';
import '../Home/stitch_widgets.dart';
import 'points_history_screen.dart';

class StoreScreen extends StatefulWidget {
  const StoreScreen({super.key});

  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  static const int _childMonthlyPurchaseLimit = 2;
  final StoreRepository _storeRepo = StoreRepository();
  final OrderRepository _orderRepo = OrderRepository();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  static const int _pageSize = 10;
  final List<ProductModel> _products = <ProductModel>[];
  DocumentSnapshot? _lastDoc;
  bool _hasMore = true;
  bool _isLoadingPage = false;
  bool _initialProductsLoad = true;
  Object? _productsError;
  String _selectedCategory = 'الكل';
  List<String> _categories = ['الكل'];
  String? _userClass; // The current user's class (matches UserModel.userClass)
  String? _currentUserId;
  bool _isChildUser = false;
  int _monthlyPurchasedItems = 0;
  StreamSubscription<int>? _monthlyPurchasesSub;
  bool _isLoadingUser = true;
  bool _isCheckingAccess = true;
  bool _accessAllowed = true;
  UserModel? _me;
  Stream<int>? _balance;

  @override
  void initState() {
    super.initState();
    _checkStoreAccess();
    _loadCurrentUser();
    _loadCategories();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 300) {
      _loadNextPage();
    }
  }

  /// Normalizes Arabic text for forgiving search: strips diacritics/tatweel and
  /// unifies common letter variants (أإآ→ا, ى→ي, ة→ه) so "احمد" matches "أحمد".
  String _normalizeArabic(String input) {
    var out = input.toLowerCase().trim();
    out = out.replaceAll(RegExp('[\u064B-\u0652]'), '');
    out = out.replaceAll('\u0640', '');
    out = out.replaceAll(RegExp('[\u0623\u0625\u0622\u0621]'), '\u0627');
    out = out.replaceAll('\u0649', '\u064A');
    out = out.replaceAll('\u0629', '\u0647');
    return out;
  }

  Future<void> _loadFirstPage() async {
    setState(() {
      _products.clear();
      _lastDoc = null;
      _hasMore = true;
      _productsError = null;
      _initialProductsLoad = true;
    });
    await _loadNextPage();
  }

  Future<void> _loadNextPage() async {
    if (_isLoadingPage || !_hasMore) return;
    if (_userClass == null || _userClass!.isEmpty) return;
    setState(() => _isLoadingPage = true);
    try {
      final page = await _storeRepo.fetchProductsPage(
        className: _userClass!,
        category: _selectedCategory,
        startAfter: _lastDoc,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _products.addAll(page.products);
        _lastDoc = page.lastDoc ?? _lastDoc;
        _hasMore = page.hasMore;
        _productsError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _productsError = e);
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingPage = false;
          _initialProductsLoad = false;
        });
      }
    }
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
    _monthlyPurchasesSub?.cancel();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUser() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;
      if (userId != null) {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .get();

        if (userDoc.exists) {
          final userData = UserModel.fromMap(userDoc.data(), id: userId);
          setState(() {
            _me = userData;
            _balance = FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .snapshots()
                .map((d) => (d.data()?['couponPoints'] as num?)?.toInt() ?? 0);
            _currentUserId = userId;
            _userClass = userData.userClass;
            _isChildUser = userData.userType == UserType.child;
            _isLoadingUser = false;
          });
          _loadFirstPage();

          _startMonthlyPurchaseTracking();
        } else {
          setState(() => _isLoadingUser = false);
        }
      } else {
        setState(() => _isLoadingUser = false);
      }
    } catch (e) {
      debugPrint('Error loading user: $e');
      setState(() => _isLoadingUser = false);
    }
  }

  void _startMonthlyPurchaseTracking() {
    _monthlyPurchasesSub?.cancel();
    if (!_isChildUser || _currentUserId == null) {
      setState(() => _monthlyPurchasedItems = 0);
      return;
    }

    _monthlyPurchasesSub = _orderRepo
        .watchUserPurchasedItemCountForCurrentMonth(_currentUserId!)
        .listen((count) {
          if (!mounted) return;
          setState(() {
            _monthlyPurchasedItems = count;
          });
        });
  }

  bool _canChildAddToCart(CartProvider cart) {
    if (!_isChildUser) return true;
    return _monthlyPurchasedItems + cart.totalQuantity <
        _childMonthlyPurchaseLimit;
  }

  void _showChildLimitSnackBar() {
    final remaining = (_childMonthlyPurchaseLimit - _monthlyPurchasedItems)
        .clamp(0, _childMonthlyPurchaseLimit);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          remaining == 0
              ? 'لقد وصلت للحد الشهري (قطعتان).'
              : 'يمكنك شراء $remaining قطعة فقط هذا الشهر.',
        ),
        backgroundColor: red500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _storeRepo.getCategories();
      setState(() {
        _categories = [
          'الكل',
          ...categories.where((c) => c != null && c.isNotEmpty).cast<String>(),
        ];
      });
    } catch (e) {
      debugPrint('Error loading categories: $e');
    }
  }

  // Helper method to calculate discounted price
  double _getDiscountedPrice(ProductModel product) {
    if (product.discount == null || product.discount! <= 0) {
      return product.price;
    }
    return product.price * (1 - product.discount! / 100);
  }

  // Helper method to check if product has discount
  bool _hasDiscount(ProductModel product) {
    return product.discount != null && product.discount! > 0;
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
    return StreamBuilder<bool>(
      stream: _storeRepo.watchStoreAvailability(),
      initialData: true,
      builder: (context, availabilitySnapshot) {
        final isStoreOpen = availabilitySnapshot.data ?? true;

        return StitchScaffold(
          appBar: StitchPageHeader(
            title: 'متجر الهدايا',
            subtitle: 'استبدل كوبوناتك بهدايا',
            icon: Icons.card_giftcard_rounded,
            actions: [
              IconButton(
                icon: const Icon(Icons.receipt_long, color: Colors.white),
                onPressed: () {
                  navigateTo(context, OrderTrackingScreen());
                },
                tooltip: 'تتبع الطلبات',
              ),
            ],
          ),
          body: CustomScrollView(
            controller: _scrollController,
            slivers: [
              if (_isChildUser && _balance != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _balanceCard(),
                  ),
                ),

              // Search Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Stitch.card,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'ابحث عن منتج...',
                        hintStyle: TextStyle(color: Colors.white60),
                        prefixIcon: Icon(Icons.search, color: Colors.white),
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                icon: Icon(Icons.close, color: Colors.white),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchQuery = '';
                                  });
                                },
                              ),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 15,
                        ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _searchQuery = value;
                        });
                      },
                    ),
                  ),
                ),
              ),

              // Categories
              SliverToBoxAdapter(
                child: Container(
                  height: 50,
                  margin: EdgeInsets.only(bottom: 16),
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _categories.length,
                    itemBuilder: (context, index) {
                      final category = _categories[index];
                      final isSelected = category == _selectedCategory;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedCategory = category;
                          });
                          _loadFirstPage();
                        },
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: 300),
                          margin: EdgeInsets.only(right: 12),
                          padding: EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected ? Stitch.gold : Stitch.card,
                            borderRadius: BorderRadius.circular(25),
                            border: Border.all(
                              color: isSelected
                                  ? Stitch.gold
                                  : Colors.white.withValues(alpha: 0.08),
                              width: 1.5,
                            ),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: Stitch.gold.withValues(alpha: 0.3),
                                      blurRadius: 8,
                                      offset: Offset(0, 4),
                                    ),
                                  ]
                                : [],
                          ),
                          child: Center(
                            child: Text(
                              category,
                              style: TextStyle(
                                color: isSelected ? Stitch.ground : Stitch.ink,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              if (_isChildUser)
                SliverToBoxAdapter(
                  child: Consumer<CartProvider>(
                    builder: (context, cart, child) {
                      final remaining =
                          (_childMonthlyPurchaseLimit - _monthlyPurchasedItems)
                              .clamp(0, _childMonthlyPurchaseLimit);
                      return Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: teal700.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: remaining == 0 ? red500 : teal300,
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: remaining == 0 ? red300 : teal100,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'حد الشراء الشهري: $_monthlyPurchasedItems/$_childMonthlyPurchaseLimit - المتبقي: $remaining',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (cart.totalQuantity > 0)
                              Text(
                                'في السلة: ${cart.totalQuantity}',
                                style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

              if (!isStoreOpen)
                SliverToBoxAdapter(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: red500.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: red300.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.storefront_outlined, color: red300),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'المعرض مغلق حالياً، يمكنك التصفح فقط.',
                            style: TextStyle(
                              color: red300,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              _buildProductsSliver(isStoreOpen),
              if (_isChildUser)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    child: _earnMoreTip(),
                  ),
                ),
            ],
          ),
          floatingActionButton: _buildModernCartButton(isStoreOpen),
        );
      },
    );
  }

  Widget _buildProductsSliver(bool isStoreOpen) {
    if (_isLoadingUser || (_initialProductsLoad && _isLoadingPage)) {
      return SliverPadding(
        padding: const EdgeInsets.all(16),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.7,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildLoadingCard(),
            childCount: 6,
          ),
        ),
      );
    }

    if (_productsError != null && _products.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 80, color: red500),
              const SizedBox(height: 16),
              Text(
                'حدث خطأ في تحميل المنتجات',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
              const SizedBox(height: 8),
              Text(
                _productsError.toString(),
                style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _loadFirstPage,
                child: Text('إعادة المحاولة', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      );
    }

    final query = _normalizeArabic(_searchQuery);
    final filtered = query.isEmpty
        ? _products
        : _products.where((prod) {
            return _normalizeArabic(prod.title).contains(query) ||
                _normalizeArabic(prod.description ?? '').contains(query) ||
                _normalizeArabic(prod.category ?? '').contains(query);
          }).toList();

    if (filtered.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.shopping_bag_outlined,
                  size: 80,
                  color: Stitch.inkMuted.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 16),
                Text(
                  _searchQuery.isNotEmpty ? 'لا توجد نتائج' : 'لا توجد منتجات',
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),
                const SizedBox(height: 8),
                Text(
                  _searchQuery.isNotEmpty
                      ? (_hasMore
                            ? 'لا نتائج ضمن المنتجات المحمّلة — حمّل المزيد للبحث في الباقي.'
                            : 'لا توجد نتائج مطابقة لبحثك')
                      : (_selectedCategory == 'الكل'
                            ? 'لم يتم إضافة أي منتجات بعد'
                            : 'لا توجد منتجات في هذه الفئة'),
                  style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                if (_searchQuery.isNotEmpty && _hasMore) ...[
                  const SizedBox(height: 12),
                  _isLoadingPage
                      ? CircularProgressIndicator(color: Colors.white)
                      : TextButton.icon(
                          onPressed: _loadNextPage,
                          icon: Icon(Icons.expand_more, color: Colors.white),
                          label: Text(
                            'عرض المزيد',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.7,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) =>
                  _buildProductCard(filtered[index], isStoreOpen),
              childCount: filtered.length,
            ),
          ),
        ),
        if (_hasMore)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Center(
                child: _isLoadingPage
                    ? CircularProgressIndicator(color: Colors.white)
                    : TextButton.icon(
                        onPressed: _loadNextPage,
                        icon: Icon(Icons.expand_more, color: Colors.white),
                        label: Text(
                          'عرض المزيد',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLoadingCard() {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 1.0),
      duration: Duration(milliseconds: 800),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Container(
            decoration: BoxDecoration(
              color: Stitch.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Stitch.inkMuted.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Image placeholder
                Expanded(
                  flex: 3,
                  child: Container(
                    decoration: BoxDecoration(
                      color: teal500.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    child: Center(
                      child: _buildShimmer(
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Text placeholders
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildShimmer(
                          child: Container(
                            width: double.infinity,
                            height: 16,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        SizedBox(height: 8),
                        _buildShimmer(
                          child: Container(
                            width: 80,
                            height: 14,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                        Spacer(),
                        _buildShimmer(
                          child: Container(
                            width: 60,
                            height: 20,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildShimmer({required Widget child}) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 1.0),
      duration: Duration(milliseconds: 1000),
      builder: (context, value, _) {
        return Opacity(opacity: 0.3 + (value * 0.4), child: child);
      },
      onEnd: () {
        // Loop the animation
        if (mounted) {
          setState(() {});
        }
      },
    );
  }

  Widget _buildProductCard(ProductModel product, bool isStoreOpen) {
    if (!_isChildUser || _balance == null) {
      return _buildProductCardBody(product, isStoreOpen);
    }
    return StreamBuilder<int>(
      stream: _balance,
      builder: (context, snap) {
        final have = snap.data;
        final price = _getDiscountedPrice(product).ceil();
        final missing = have == null ? 0 : price - have;
        if (missing <= 0) return _buildProductCardBody(product, isStoreOpen);
        return Stack(
          children: [
            Opacity(
              opacity: 0.55,
              child: _buildProductCardBody(product, isStoreOpen),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Container(
                key: Key('store-locked-${product.id}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xE600222A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.lock_rounded,
                      size: 14,
                      color: Stitch.gold,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'متبقي $missing كوبون',
                      style: const TextStyle(
                        color: Stitch.gold,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _balanceCard() => StreamBuilder<int>(
    stream: _balance,
    builder: (context, snap) => StitchCard(
      key: const Key('store-balance'),
      highlighted: true,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF1BE66), Stitch.goldDeep],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.stars_rounded,
              color: Stitch.ground,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'رصيد ثمار الخدمة',
                  style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
                ),
                Text(
                  '${snap.data ?? '…'} كوبون بركة',
                  style: const TextStyle(
                    color: Stitch.gold,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            key: const Key('store-history'),
            style: TextButton.styleFrom(
              foregroundColor: Stitch.ink,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
            ),
            onPressed: _me == null
                ? null
                : () => navigateTo(
                    context,
                    PointsHistoryScreen(
                      childId: _me!.id,
                      childName: _me!.fullName,
                      scope: FamilyScope.ofUser(_me!),
                    ),
                  ),
            icon: const Icon(Icons.history_rounded, size: 18),
            label: const Text('السجل'),
          ),
        ],
      ),
    ),
  );

  Widget _earnMoreTip() => StitchCard(
    key: const Key('store-earn-tip'),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Stitch.teal.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.lightbulb_outline_rounded,
            color: Stitch.aqua,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'كيف تحصل على كوبونات أكثر؟',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'احضر مدارس الأحد والقداس بانتظام، سمّع ألحانك لخادم الفصل، '
                'وشارك في مسابقات الكتاب المقدس ونجم الميلاد.',
                style: TextStyle(
                  color: Stitch.inkMuted,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildProductCardBody(ProductModel product, bool isStoreOpen) {
    final bool isOutOfStock = product.stock == 0;

    return GestureDetector(
      onTap: (isOutOfStock || !isStoreOpen)
          ? null
          : () {
              // Navigate to product details only if in stock
              _showProductDetails(product, isStoreOpen);
            },
      child: Hero(
        tag: 'product_${product.id}',
        child: Opacity(
          opacity: isOutOfStock ? 0.5 : 1.0,
          child: Container(
            decoration: BoxDecoration(
              color: isOutOfStock
                  ? teal700.withValues(alpha: 0.15)
                  : Stitch.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isOutOfStock
                    ? teal300.withValues(alpha: 0.15)
                    : Colors.white.withValues(alpha: 0.12),
              ),
              boxShadow: isOutOfStock
                  ? []
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: Offset(0, 5),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Product Image
                Expanded(
                  flex: 3,
                  child: Container(
                    decoration: BoxDecoration(
                      color: teal500.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                    ),
                    child: Stack(
                      children: [
                        if (product.imageUrls.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(20),
                            ),
                            child: CachedNetworkImage(
                              imageUrl: product.imageUrls.first,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              progressIndicatorBuilder:
                                  (context, url, downloadProgress) {
                                    return Center(
                                      child: CircularProgressIndicator(
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              teal100,
                                            ),
                                        value: downloadProgress.progress,
                                      ),
                                    );
                                  },
                              errorWidget: (context, url, error) {
                                return Center(
                                  child: Icon(
                                    Icons.broken_image,
                                    size: 60,
                                    color: Stitch.inkMuted.withValues(alpha: 0.5),
                                  ),
                                );
                              },
                            ),
                          ),
                        // Discount badge
                        if (_hasDiscount(product))
                          Positioned(
                            top: 8,
                            left: 8,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [red500, red700],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: red500.withValues(alpha: 0.5),
                                    blurRadius: 8,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                '-${product.discount}%',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        // Stock badge
                        if (product.stock < 10)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: product.stock == 0 ? red500 : brown500,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: product.stock == 0
                                    ? [
                                        BoxShadow(
                                          color: red500.withValues(alpha: 0.5),
                                          blurRadius: 8,
                                          offset: Offset(0, 2),
                                        ),
                                      ]
                                    : [],
                              ),
                              child: Text(
                                product.stock == 0 ? 'نفذ' : 'محدود',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        // Out of stock overlay
                        if (isOutOfStock)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(20),
                                ),
                              ),
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.remove_shopping_cart_outlined,
                                      color: Colors.white,
                                      size: 40,
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'غير متوفر',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Product Info
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                product.title,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (product.category != null) ...[
                              SizedBox(height: 3),
                              Text(
                                product.category!,
                                style: TextStyle(color: Stitch.inkMuted, fontSize: 10),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            Spacer(flex: 1),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_hasDiscount(product)) ...[
                                        Text(
                                          '${product.price.toStringAsFixed(0)} كوبون',
                                          style: TextStyle(
                                            color: Stitch.inkMuted.withValues(
                                              alpha: 0.6,
                                            ),
                                            fontSize: 11,
                                            decoration:
                                                TextDecoration.lineThrough,
                                            decorationColor: teal300.withValues(
                                              alpha: 0.6,
                                            ),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        SizedBox(height: 2),
                                      ],
                                      Text(
                                        '${_getDiscountedPrice(product).toStringAsFixed(0)} كوبون',
                                        style: TextStyle(
                                          color: _hasDiscount(product)
                                              ? red300
                                              : teal100,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                SizedBox(width: 6),
                                GestureDetector(
                                  onTap: (isOutOfStock || !isStoreOpen)
                                      ? null
                                      : () {
                                          final cart =
                                              Provider.of<CartProvider>(
                                                context,
                                                listen: false,
                                              );
                                          if (!isStoreOpen) {
                                            _showStoreClosedSnackBar();
                                            return;
                                          }
                                          if (!_canChildAddToCart(cart)) {
                                            _showChildLimitSnackBar();
                                            return;
                                          }
                                          cart.addItem(product);
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'تمت الإضافة إلى السلة',
                                              ),
                                              backgroundColor: teal500,
                                              behavior:
                                                  SnackBarBehavior.floating,
                                              duration: Duration(seconds: 1),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                          );
                                        },
                                  child: Container(
                                    padding: EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: (isOutOfStock || !isStoreOpen)
                                          ? Colors.white.withValues(alpha: 0.12)
                                          : teal100,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.add_shopping_cart,
                                      size: 14,
                                      color: (isOutOfStock || !isStoreOpen)
                                          ? teal500
                                          : teal900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showProductDetails(ProductModel product, bool isStoreOpen) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: teal700,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 2),
        ),
        child: Column(
          children: [
            // Handle bar
            Container(
              margin: EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Stitch.inkMuted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Product Image
                    Container(
                      height: 200,
                      decoration: BoxDecoration(
                        color: teal500.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: product.imageUrls.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: product.imageUrls.first,
                                fit: BoxFit.cover,
                                // width: double.infinity,
                                // height: double.infinity,
                                progressIndicatorBuilder:
                                    (context, url, downloadProgress) {
                                      return Center(
                                        child: CircularProgressIndicator(
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                teal100,
                                              ),
                                          value: downloadProgress.progress,
                                        ),
                                      );
                                    },
                                errorWidget: (context, url, error) {
                                  return Center(
                                    child: Icon(
                                      Icons.broken_image,
                                      size: 60,
                                      color: Stitch.inkMuted.withValues(alpha: 0.5),
                                    ),
                                  );
                                },
                              )
                            : Center(
                                child: Icon(
                                  Icons.image_not_supported,
                                  size: 60,
                                  color: Stitch.inkMuted.withValues(alpha: 0.5),
                                ),
                              ),
                      ),
                    ),
                    SizedBox(height: 24),
                    // Title
                    Text(
                      product.title,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 8),
                    // Category
                    if (product.category != null)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: teal500.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          product.category!,
                          style: TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    SizedBox(height: 16),
                    // Description
                    if (product.description != null)
                      Text(
                        product.description!,
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                    SizedBox(height: 24),
                    // Discount info (if applicable)
                    if (_hasDiscount(product))
                      Container(
                        padding: EdgeInsets.all(12),
                        margin: EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              red500.withValues(alpha: 0.2),
                              red700.withValues(alpha: 0.2),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: red300.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.local_offer, color: red300, size: 20),
                            SizedBox(width: 8),
                            Text(
                              'خصم ${product.discount}% - وفر ${(product.price - _getDiscountedPrice(product)).toStringAsFixed(0)} كوبون',
                              style: TextStyle(
                                color: red300,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Stock info
                    Row(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          color: Colors.white,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'متوفر: ${product.stock} قطعة',
                          style: TextStyle(color: Colors.white, fontSize: 14),
                        ),
                      ],
                    ),
                    SizedBox(height: 32),
                    // Price and Add to Cart
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'السعر',
                                style: TextStyle(color: Stitch.inkMuted, fontSize: 14),
                              ),
                              SizedBox(height: 4),
                              if (_hasDiscount(product)) ...[
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${product.price.toStringAsFixed(0)} كوبون',
                                    style: TextStyle(
                                      color: Stitch.inkMuted.withValues(alpha: 0.6),
                                      fontSize: 16,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: teal300.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(height: 4),
                              ],
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '${_getDiscountedPrice(product).toStringAsFixed(0)} كوبون',
                                  style: TextStyle(
                                    color: _hasDiscount(product)
                                        ? red300
                                        : teal100,
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: ElevatedButton(
                            onPressed: (product.stock > 0 && isStoreOpen)
                                ? () {
                                    final cart = Provider.of<CartProvider>(
                                      context,
                                      listen: false,
                                    );
                                    if (!isStoreOpen) {
                                      _showStoreClosedSnackBar();
                                      return;
                                    }
                                    if (!_canChildAddToCart(cart)) {
                                      _showChildLimitSnackBar();
                                      return;
                                    }
                                    cart.addItem(product);
                                    Navigator.pop(context);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('تمت الإضافة إلى السلة'),
                                        backgroundColor: teal500,
                                        behavior: SnackBarBehavior.floating,
                                        duration: Duration(seconds: 2),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                : null,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: teal100,
                              foregroundColor: teal900,
                              padding: EdgeInsets.symmetric(
                                vertical: 16,
                                horizontal: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                !isStoreOpen
                                    ? 'المعرض مغلق'
                                    : (product.stock > 0 ? 'أضف للسلة' : 'نفذ'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernCartButton(bool isStoreOpen) {
    return Consumer<CartProvider>(
      builder: (context, cart, child) {
        final int cartItemCount = cart.totalQuantity;

        return Container(
          margin: EdgeInsets.symmetric(horizontal: 20),
          height: 60,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [teal100, teal300],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.4),
                blurRadius: 20,
                offset: Offset(0, 8),
                spreadRadius: 2,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 15,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                if (!isStoreOpen) {
                  _showStoreClosedSnackBar();
                  return;
                }
                navigateTo(context, CartScreen());
              },
              borderRadius: BorderRadius.circular(30),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Cart Icon with Badge
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.shopping_cart_rounded,
                          color: teal900,
                          size: 28,
                        ),
                        if (cartItemCount > 0)
                          Positioned(
                            right: -8,
                            top: -8,
                            child: Container(
                              padding: EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: red500,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              constraints: BoxConstraints(
                                minWidth: 20,
                                minHeight: 20,
                              ),
                              child: Center(
                                child: Text(
                                  cartItemCount > 99
                                      ? '99+'
                                      : cartItemCount.toString(),
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(width: 12),
                    // Text
                    Text(
                      'عرض السلة',
                      style: TextStyle(
                        color: teal900,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    SizedBox(width: 8),
                    // Arrow Icon
                    Icon(Icons.arrow_forward_rounded, color: teal900, size: 20),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showStoreClosedSnackBar() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('المعرض مغلق حالياً، لا يمكن إتمام الشراء.'),
        backgroundColor: red500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
