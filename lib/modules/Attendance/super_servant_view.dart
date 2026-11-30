import 'package:church/core/models/family_scope.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/blocs/attendance/attendance_cubit.dart';
import 'package:church/core/constants/strings.dart';
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/coupon_points_service.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/shared/avatar_display_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:church/shared/widgets.dart';

import '../Store/points_history_screen.dart';
import '../requests/requests_screen.dart';

/// Priest attendance screen — 2-step internal flow:
///   Step 1 — User type        (خدام · مخدومين)
///   Step 2 — Attendance list  (4-status cards)
///
/// The attendance type (pageIndex) is passed from [SuperServantView].
class SuperServantView extends StatefulWidget {
  final AttendanceCubit cubit;
  final int pageIndex;

  const SuperServantView(this.cubit, {super.key, this.pageIndex = -1});

  @override
  State<SuperServantView> createState() => _SuperServantViewState();
}

class _SuperServantViewState extends State<SuperServantView> {
  // ─── Step state ───────────────────────────────────────────────────────────

  String? selectedUserType; // Arabic label: superServant / servant / child

  // ─── Step 2 state ─────────────────────────────────────────────────────────
  final Map<String, AttendanceStatus> attendanceMap = {};
  final Map<String, int> userPointsMap = {};
  List<UserModel> filteredUsers = [];
  List<UserModel> selectedGroupUsers = [];
  List<UserModel> servants = [];
  List<UserModel> children = [];
  final searchController = TextEditingController();
  final CouponPointsService _pointsService = CouponPointsService();
  bool isSubmitting = false;

  // Filters
  String? selectedClass;
  AttendanceStatus? selectedStatusFilter; // null = الكل
  List<String> availableClasses = [];

  // ─── Attendance type definitions ──────────────────────────────────────────
  static const List<_AttendanceTypeDef> _attendanceTypes = [
    _AttendanceTypeDef(
      key: 'holy_mass',
      label: 'القداس',
      icon: Icons.church_rounded,
      index: 0,
      gradient: [Color(0xFF0D9488), Color(0xFF0F766E)],
    ),
    _AttendanceTypeDef(
      key: 'sunday_school',
      label: 'مدارس الأحد',
      icon: Icons.auto_stories_rounded,
      index: 1,
      gradient: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
    ),
    _AttendanceTypeDef(
      key: 'hymns',
      label: 'الألحان',
      icon: Icons.music_note_rounded,
      index: 2,
      gradient: [Color(0xFF8B5CF6), Color(0xFF7C3AED)],
    ),
    _AttendanceTypeDef(
      key: 'bible',
      label: 'درس الكتاب',
      icon: Icons.menu_book_rounded,
      index: 3,
      gradient: [Color(0xFFF59E0B), Color(0xFFD97706)],
    ),
    _AttendanceTypeDef(
      key: 'visit',
      label: 'الافتقاد',
      icon: Icons.home_rounded,
      index: 4,
      gradient: [Color(0xFF10B981), Color(0xFF059669)],
    ),
  ];

  // ─── Lifecycle ────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    searchController.addListener(_filterUsers);
    _refreshLists();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _refreshLists() {
    servants =
        widget.cubit.users
            ?.where((u) => u.userType.code == UserType.servant.code)
            .toList() ??
        [];
    children =
        widget.cubit.users
            ?.where((u) => u.userType.code == UserType.child.code)
            .toList() ??
        [];
  }

  void _initializeAttendance() {
    attendanceMap.clear();
    userPointsMap.clear();
    final List<UserModel> baseList;
    if (selectedUserType == servant) {
      baseList = servants;
    } else {
      baseList = children;
    }
    for (final user in baseList) {
      attendanceMap[user.id] = AttendanceStatus.absent;
      userPointsMap[user.id] = user.couponPoints;
    }
    selectedGroupUsers = List.from(baseList);
    filteredUsers = List.from(baseList);

    final classes = baseList.map((u) => u.userClass).toSet().toList()..sort();
    availableClasses = ['الكل', ...classes];
    selectedClass = 'الكل';
  }

  void _showCouponEditDialog(UserModel user) {
    final pointsController = TextEditingController();
    final reasonController = TextEditingController(text: 'تعديل نقاط الحضور');
    final currentPoints = userPointsMap[user.id] ?? user.couponPoints;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: teal100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.confirmation_num_rounded,
                color: teal700,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.fullName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Alexandria',
                    ),
                  ),
                  Text(
                    'النقاط الحالية: $currentPoints',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                      fontFamily: 'Alexandria',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pointsController,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^-?\d*')),
                ],
                decoration: InputDecoration(
                  labelText: 'عدد النقاط',
                  hintText: 'أدخل عدد النقاط (موجب أو سالب)',
                  prefixIcon: Icon(Icons.add_circle_outline, color: teal500),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: teal500, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'السبب',
                  hintText: 'سبب التعديل',
                  prefixIcon: Icon(Icons.notes, color: teal500),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: teal500, width: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'إلغاء',
              style: TextStyle(color: Colors.grey, fontFamily: 'Alexandria'),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final pointsText = pointsController.text.trim();
              final reason = reasonController.text.trim();
              if (pointsText.isEmpty || reason.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('الرجاء ملء جميع الحقول'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              final delta = int.tryParse(pointsText);
              if (delta == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('الرجاء إدخال رقم صحيح'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }
              Navigator.pop(ctx);
              try {
                await _pointsService.setPoints(
                  user.id,
                  delta,
                  reason,
                  widget.cubit.currentUser?.id ?? 'system',
                );
                final newPoints = await _pointsService.getUserPoints(user.id);
                if (mounted) {
                  setState(() => userPointsMap[user.id] = newPoints);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'تم ${delta >= 0 ? 'إضافة' : 'خصم'} ${delta.abs()} نقطة بنجاح',
                        style: const TextStyle(fontFamily: 'Alexandria'),
                      ),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } on CouponWeeklyLimitException catch (e) {
                if (mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'تم الوصول للحد الأسبوعي (${e.cap} نقطة) لهذا الطفل. المتبقي هذا الأسبوع: ${e.remaining}',
                        style: const TextStyle(fontFamily: 'Alexandria'),
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );
              } on CouponInsufficientBalanceException {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'الرصيد لا يكفي للخصم',
                        style: TextStyle(fontFamily: 'Alexandria'),
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
              } on CouponChildNotFoundException {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'تعذر العثور على المخدوم',
                        style: TextStyle(fontFamily: 'Alexandria'),
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              } catch (e) {
                if (mounted)
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('خطأ: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: readableFilled(teal500),
              foregroundColor: onColorFor(readableFilled(teal500)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: const Text(
              'تطبيق',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontFamily: 'Alexandria',
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _filterUsers() {
    final query = searchController.text.trim().toLowerCase();
    setState(() {
      List<UserModel> tmp = List.from(selectedGroupUsers);
      if (selectedClass != null && selectedClass != 'الكل')
        tmp = tmp.where((u) => u.userClass == selectedClass).toList();
      if (selectedStatusFilter != null)
        tmp = tmp
            .where((u) =>
                (attendanceMap[u.id] ?? AttendanceStatus.absent) ==
                selectedStatusFilter)
            .toList();
      if (query.isNotEmpty)
        tmp = tmp
            .where((u) => u.fullName.toLowerCase().contains(query))
            .toList();
      filteredUsers = tmp;
    });
  }

  void _showAddUserSheet() {
    final allUsers = widget.cubit.users ?? [];
    final existing = selectedGroupUsers.map((u) => u.id).toSet();
    final candidates = allUsers.where((u) {
      if (existing.contains(u.id)) return false;
      if (selectedUserType == servant)
        return u.userType.code == UserType.servant.code;
      if (selectedUserType == child)
        return u.userType.code == UserType.child.code;
      return false;
    }).toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddUserSheet(
        candidates: candidates,
        accentColor: _currentTypeDef.gradient[0],
        onAdd: (user) {
          setState(() {
            selectedGroupUsers.add(user);
            attendanceMap[user.id] = AttendanceStatus.absent;
          });
          _filterUsers();
        },
      ),
    );
  }

  _AttendanceTypeDef get _currentTypeDef => _attendanceTypes.firstWhere(
    (t) => t.index == widget.pageIndex,
    orElse: () => _attendanceTypes[0],
  );

  String _attendanceTypeString(int index) {
    switch (index) {
      case 0:
        return holyMass;
      case 1:
        return sunday;
      case 2:
        return hymns;
      case 3:
        return bibleClass;
      case 4:
        return visit;
      default:
        return '';
    }
  }

  // ─── Submit ───────────────────────────────────────────────────────────────
  Future<void> _submitAttendance() async {
    if (isSubmitting) return;

    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(DateTime.now().year - 1),
      lastDate: DateTime.now(),
      helpText: 'اختر تاريخ الحضور',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.light(
            primary: _currentTypeDef.gradient[0],
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: teal900,
          ),
        ),
        child: child!,
      ),
    );
    if (date == null || !mounted) return;

    setState(() => isSubmitting = true);
    try {
      final now = DateTime.now();
      final attendanceDate = DateTime(date.year, date.month, date.day);

      final list = attendanceMap.entries.map((e) {
        final user = selectedGroupUsers.firstWhere((u) => u.id == e.key);
        final scope = FamilyScope.ofUser(user);
        return AttendanceModel(
          id: '',
          userId: user.id,
          userName: user.fullName,
          userType: user.userType,
          date: attendanceDate,
          attendanceType: _attendanceTypeString(widget.pageIndex),
          status: e.value,
          checkInTime:
              (e.value == AttendanceStatus.present ||
                  e.value == AttendanceStatus.late)
              ? now
              : null,
          createdAt: now,
          userClass: scope.userClass,
          userGender: scope.userGender,
        );
      }).toList();

      await widget.cubit.batchTakeAttendance(list);

      if (mounted) {
        setState(() {
          attendanceMap.clear();
          selectedUserType = null;
          selectedGroupUsers = [];
          filteredUsers = [];
        });
        _showSnack('تم حفظ الحضور بنجاح ✓');
      }
    } catch (e) {
      _showSnack('خطأ في تسجيل الحضور: $e', error: true);
    } finally {
      if (mounted) setState(() => isSubmitting = false);
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(fontFamily: 'Alexandria', fontSize: 14),
        ),
        backgroundColor: error ? Colors.red[600] : Colors.green[600],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ─── Router ───────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: selectedUserType == null
          ? _buildUserTypeStep()
          : _buildAttendanceStep(),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // STEP 1 — User type selection
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildUserTypeStep() {
    final typeDef = _currentTypeDef;
    return Column(
      children: [
        // Curved gradient header
        _CurvedHeader(
          icon: typeDef.icon,
          title: 'حضور ${typeDef.label}',
          subtitle: 'اختر نوع المستخدمين',
          gradient: typeDef.gradient,
          onBack: () => Navigator.pop(context),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            children: [
              _UserTypeCard(
                title: 'الخدام',
                subtitle: 'تسجيل حضور الخدام',
                icon: Icons.people_alt_rounded,
                color: red500,
                count: servants.length,
                onTap: () {
                  setState(() {
                    selectedUserType = servant;
                    _initializeAttendance();
                  });
                },
              ),
              const SizedBox(height: 14),
              _UserTypeCard(
                title: 'المخدومين',
                subtitle: 'تسجيل حضور المخدومين',
                icon: Icons.child_care_rounded,
                color: sage500,
                count: children.length,
                onTap: () {
                  setState(() {
                    selectedUserType = child;
                    _initializeAttendance();
                  });
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // STEP 2 — Attendance taking
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildAttendanceStep() {
    final typeDef = _currentTypeDef;
    final userLabel = selectedUserType == servant ? 'الخدام' : 'المخدومين';

    return LayoutBuilder(
      builder: (context, _) {
        final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
        return Column(
          children: [
            // Compact header
            _ListHeader(
              title: '${typeDef.label} · $userLabel',
              gradient: typeDef.gradient,
              icon: typeDef.icon,
              presentCount: attendanceMap.values
                  .where((s) => s == AttendanceStatus.present)
                  .length,
              filteredCount: filteredUsers.length,
              totalCount: selectedGroupUsers.length,
              searchEmpty: searchController.text.isEmpty,
              onBack: () => setState(() {
                selectedUserType = null;
                attendanceMap.clear();
                searchController.clear();
                filteredUsers = [];
                selectedGroupUsers = [];
              }),
              onAddUser: _showAddUserSheet,
              keyboardVisible: keyboardVisible,
            ),
            const SizedBox(height: 10),

            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _SearchBar(
                controller: searchController,
                primaryColor: typeDef.gradient[0],
              ),
            ),
            const SizedBox(height: 8),

            // Filters
            if (availableClasses.length > 1) ...[
              _FilterRow(
                label: classroom,
                icon: Icons.class_,
                chips: availableClasses,
                selected: selectedClass ?? 'الكل',
                onSelect: (v) => setState(() {
                  selectedClass = v;
                  _filterUsers();
                }),
              ),
              const SizedBox(height: 8),
            ],

            _StatusFilterRow(
              selected: selectedStatusFilter,
              onSelect: (s) => setState(() {
                selectedStatusFilter = s;
                _filterUsers();
              }),
            ),
            const SizedBox(height: 12),

            // User list
            Flexible(
              child: filteredUsers.isEmpty
                  ? _EmptySearch()
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: filteredUsers.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final user = filteredUsers[i];
                        final status =
                            attendanceMap[user.id] ?? AttendanceStatus.absent;
                        return _AttendanceCard(
                          user: user,
                          currentPoints:
                              userPointsMap[user.id] ?? user.couponPoints,
                          status: status,
                          accentColor: typeDef.gradient[0],
                          onStatusChanged: (s) =>
                              setState(() => attendanceMap[user.id] = s),
                          onEditCoupons: () => _showCouponEditDialog(user),
                        );
                      },
                    ),
            ),

            // Submit + requests buttons
            if (!keyboardVisible)
              _BottomBar(
                cubit: widget.cubit,
                isSubmitting: isSubmitting,
                onSubmit: _submitAttendance,
                onRequests: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RequestsScreen(cubit: widget.cubit),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// Data class
// ════════════════════════════════════════════════════════════════════════════

class _AttendanceTypeDef {
  final String key, label;
  final IconData icon;
  final int index;
  final List<Color> gradient;
  const _AttendanceTypeDef({
    required this.key,
    required this.label,
    required this.icon,
    required this.index,
    required this.gradient,
  });
}

// ════════════════════════════════════════════════════════════════════════════
// Sub-widgets — all shared with the same design language
// ════════════════════════════════════════════════════════════════════════════

// ─── Curved gradient header (Step 1) ─────────────────────────────────────────

class _CurvedHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> gradient;
  final VoidCallback? onBack;
  const _CurvedHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.gradient,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(36),
          bottomRight: Radius.circular(36),
        ),
        boxShadow: [
          BoxShadow(
            color: gradient[0].withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 20, 24),
          child: Row(
            children: [
              if (onBack != null)
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: onBack,
                )
              else
                const SizedBox(width: 16),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        fontFamily: 'Alexandria',
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.85),
                        fontFamily: 'Alexandria',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Compact list header (Step 2) ─────────────────────────────────────────────

class _ListHeader extends StatelessWidget {
  final String title;
  final List<Color> gradient;
  final IconData icon;
  final int filteredCount, totalCount, presentCount;
  final bool searchEmpty, keyboardVisible;
  final VoidCallback onBack;
  final VoidCallback onAddUser;
  const _ListHeader({
    required this.title,
    required this.gradient,
    required this.icon,
    required this.filteredCount,
    required this.totalCount,
    required this.presentCount,
    required this.searchEmpty,
    required this.onBack,
    required this.onAddUser,
    required this.keyboardVisible,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
        boxShadow: [
          BoxShadow(
            color: gradient[0].withValues(alpha: 0.3),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 16, 16),
          child: Row(
            children: [
              if (!keyboardVisible)
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: onBack,
                ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: Colors.white, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFamily: 'Alexandria',
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 14, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      '$presentCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        fontFamily: 'Alexandria',
                      ),
                    ),
                    Text(
                      ' / $totalCount',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        fontFamily: 'Alexandria',
                      ),
                    ),
                  ],
                ),
              ),
              if (!searchEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$filteredCount نتيجة',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                      fontFamily: 'Alexandria',
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onAddUser,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.person_add_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── User type card ───────────────────────────────────────────────────────────

class _UserTypeCard extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final Color color;
  final int count;
  final VoidCallback onTap;
  const _UserTypeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.15),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: color.withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: teal900,
                          fontFamily: 'Alexandria',
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[600],
                          fontFamily: 'Alexandria',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$count مستخدم',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: color,
                            fontFamily: 'Alexandria',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: color,
                    size: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Attendance card ──────────────────────────────────────────────────────────

class _AttendanceCard extends StatelessWidget {
  final UserModel user;
  final int currentPoints;
  final AttendanceStatus status;
  final Color accentColor;
  final ValueChanged<AttendanceStatus> onStatusChanged;
  final VoidCallback onEditCoupons;
  const _AttendanceCard({
    required this.user,
    required this.currentPoints,
    required this.status,
    required this.accentColor,
    required this.onStatusChanged,
    required this.onEditCoupons,
  });

  Color get _statusColor {
    switch (status) {
      case AttendanceStatus.present:
        return Colors.green;
      case AttendanceStatus.absent:
        return Colors.red;
      case AttendanceStatus.late:
        return Colors.orange;
      case AttendanceStatus.excused:
        return Colors.blue;
    }
  }

  IconData get _statusIcon {
    switch (status) {
      case AttendanceStatus.present:
        return Icons.check_circle;
      case AttendanceStatus.absent:
        return Icons.cancel;
      case AttendanceStatus.late:
        return Icons.access_time;
      case AttendanceStatus.excused:
        return Icons.info;
    }
  }

  String get _statusText {
    switch (status) {
      case AttendanceStatus.present:
        return 'حاضر';
      case AttendanceStatus.absent:
        return 'غائب';
      case AttendanceStatus.late:
        return 'متأخر';
      case AttendanceStatus.excused:
        return 'معتذر';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _statusColor.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: _statusColor),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: _statusColor, width: 2),
                            ),
                            child: AvatarDisplayWidget(
                              user: user,
                              size: 48,
                              showBorder: false,
                              borderWidth: 0,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.fullName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: teal900,
                                    fontFamily: 'Alexandria',
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        _statusColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(_statusIcon,
                                          size: 13, color: _statusColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        _statusText,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: _statusColor,
                                          fontFamily: 'Alexandria',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _StatusBtn(
                              label: 'حاضر',
                              icon: Icons.check_circle,
                              color: Colors.green,
                              isSelected: status == AttendanceStatus.present,
                              onTap: () =>
                                  onStatusChanged(AttendanceStatus.present),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _StatusBtn(
                              label: 'غائب',
                              icon: Icons.cancel,
                              color: Colors.red,
                              isSelected: status == AttendanceStatus.absent,
                              onTap: () =>
                                  onStatusChanged(AttendanceStatus.absent),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _StatusBtn(
                              label: 'متأخر',
                              icon: Icons.access_time,
                              color: Colors.orange,
                              isSelected: status == AttendanceStatus.late,
                              onTap: () =>
                                  onStatusChanged(AttendanceStatus.late),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _StatusBtn(
                              label: 'معتذر',
                              icon: Icons.info,
                              color: Colors.blue,
                              isSelected: status == AttendanceStatus.excused,
                              onTap: () =>
                                  onStatusChanged(AttendanceStatus.excused),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.confirmation_num_rounded,
                              size: 15, color: Color(0xFFF59E0B)),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '$currentPoints',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFD97706),
                                fontFamily: 'Alexandria',
                              ),
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: onEditCoupons,
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: const Text(
                              'تعديل النقاط',
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'Alexandria',
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: readableOn(Colors.white, const Color(0xFFD97706)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: const Size(0, 34),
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
      ),
    );
  }
}

// ─── Status button ───

class _StatusBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  const _StatusBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: isSelected ? color : color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 6,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? Colors.white : color, size: 20),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : color,
                  fontFamily: 'Alexandria',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Search bar ───

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final Color primaryColor;
  const _SearchBar({required this.controller, required this.primaryColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        textAlignVertical: TextAlignVertical.center,
        style: const TextStyle(fontFamily: 'Alexandria', fontSize: 14),
        decoration: InputDecoration(
          hintText: 'ابحث عن مستخدم...',
          hintStyle: TextStyle(
            color: Colors.grey[400],
            fontFamily: 'Alexandria',
            fontSize: 14,
          ),
          prefixIcon: Icon(Icons.search_rounded, color: primaryColor, size: 20),
          suffixIcon: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (_, val, __) => val.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Color(0xFF94A3B8),
                    ),
                    onPressed: controller.clear,
                  )
                : const SizedBox.shrink(),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
    );
  }
}

// ─── Filter row ───────────────────────────────────────────────────────────────

class _FilterRow extends StatelessWidget {
  final String label;
  final IconData icon;
  final List<String> chips;
  final String selected;
  final ValueChanged<String> onSelect;
  const _FilterRow({
    required this.label,
    required this.icon,
    required this.chips,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Icon(icon, color: teal300, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: chips.map((c) {
                  final isSel = selected == c;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => onSelect(c),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSel ? teal500 : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: isSel
                                  ? teal500.withValues(alpha: 0.35)
                                  : Colors.black.withValues(alpha: 0.08),
                              blurRadius: isSel ? 8 : 5,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          c,
                          style: TextStyle(
                            color: isSel ? Colors.white : teal900,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            fontFamily: 'Alexandria',
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterRow extends StatelessWidget {
  final AttendanceStatus? selected;
  final ValueChanged<AttendanceStatus?> onSelect;
  const _StatusFilterRow({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final options = <(AttendanceStatus?, String, Color, IconData)>[
      (null, 'الكل', teal500, Icons.groups_rounded),
      (AttendanceStatus.present, 'حاضر', Colors.green, Icons.check_circle),
      (AttendanceStatus.absent, 'غائب', Colors.red, Icons.cancel),
      (AttendanceStatus.late, 'متأخر', Colors.orange, Icons.access_time),
      (AttendanceStatus.excused, 'معتذر', Colors.blue, Icons.info),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          const Icon(Icons.filter_list_rounded, color: teal300, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 32,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: options.map((o) {
                  final isSel = selected == o.$1;
                  final color = o.$3;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => onSelect(o.$1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSel ? color : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: isSel
                                  ? color.withValues(alpha: 0.35)
                                  : Colors.black.withValues(alpha: 0.08),
                              blurRadius: isSel ? 8 : 5,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(o.$4,
                                size: 15, color: isSel ? Colors.white : color),
                            const SizedBox(width: 5),
                            Text(
                              o.$2,
                              style: TextStyle(
                                color: isSel ? Colors.white : color,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                fontFamily: 'Alexandria',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final AttendanceCubit cubit;
  final bool isSubmitting;
  final VoidCallback onSubmit;
  final VoidCallback onRequests;
  const _BottomBar({
    required this.cubit,
    required this.isSubmitting,
    required this.onSubmit,
    required this.onRequests,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Submit button
          Expanded(
            flex: 3,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: isSubmitting
                    ? LinearGradient(
                        colors: [Colors.grey[300]!, Colors.grey[400]!],
                      )
                    : const LinearGradient(
                        colors: [Color(0xFF0D9488), Color(0xFF0F766E)],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      ),
                boxShadow: isSubmitting
                    ? []
                    : [
                        BoxShadow(
                          color: teal500.withValues(alpha: 0.4),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: isSubmitting ? null : onSubmit,
                  borderRadius: BorderRadius.circular(16),
                  child: Center(
                    child: isSubmitting
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'حفظ الحضور',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  fontFamily: 'Alexandria',
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Requests button with badge
          StreamBuilder<List<dynamic>>(
            stream: cubit.streamPendingAttendanceRequestsForSuperServant(),
            builder: (context, snapshot) {
              final count = (snapshot.data ?? []).length;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    height: 54,
                    width: 54,
                    decoration: BoxDecoration(
                      color: teal100,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: teal300, width: 1.5),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onRequests,
                        borderRadius: BorderRadius.circular(16),
                        child: Icon(
                          Icons.request_page_rounded,
                          color: teal700,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                  if (count > 0)
                    Positioned(
                      right: -8,
                      top: -8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 24,
                          minHeight: 24,
                        ),
                        child: Center(
                          child: Text(
                            count > 99 ? '99+' : '$count',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── Empty search ─────────────────────────────────────────────────────────────

class _EmptySearch extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 14),
          Text(
            'لا توجد نتائج',
            style: TextStyle(
              fontSize: 16,
              color: Colors.grey[500],
              fontFamily: 'Alexandria',
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Add user bottom sheet ────────────────────────────────────────────────────

class _AddUserSheet extends StatefulWidget {
  final List<UserModel> candidates;
  final Color accentColor;
  final ValueChanged<UserModel> onAdd;
  const _AddUserSheet({
    required this.candidates,
    required this.accentColor,
    required this.onAdd,
  });

  @override
  State<_AddUserSheet> createState() => _AddUserSheetState();
}

class _AddUserSheetState extends State<_AddUserSheet> {
  final _ctrl = TextEditingController();
  List<UserModel> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = List.from(widget.candidates);
    _ctrl.addListener(_filter);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _filter() {
    final q = _ctrl.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? List.from(widget.candidates)
          : widget.candidates
                .where((u) => u.fullName.toLowerCase().contains(q))
                .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (_, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(
                    Icons.person_add_rounded,
                    color: widget.accentColor,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'إضافة مستخدم',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: teal900,
                      fontFamily: 'Alexandria',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TextField(
                  controller: _ctrl,
                  style: const TextStyle(
                    fontFamily: 'Alexandria',
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم المستخدم...',
                    hintStyle: TextStyle(
                      color: Colors.grey[400],
                      fontFamily: 'Alexandria',
                      fontSize: 13,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: widget.accentColor,
                      size: 18,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _filtered.isEmpty
                  ? Center(
                      child: Text(
                        'لا يوجد مستخدمون إضافيون',
                        style: TextStyle(
                          color: Colors.grey[500],
                          fontFamily: 'Alexandria',
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final user = _filtered[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          tileColor: Colors.grey[50],
                          leading: AvatarDisplayWidget(
                            user: user,
                            size: 44,
                            showBorder: false,
                            borderWidth: 0,
                          ),
                          title: Text(
                            user.fullName,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: teal900,
                              fontFamily: 'Alexandria',
                            ),
                          ),
                          subtitle: user.userClass.isNotEmpty
                              ? Text(
                                  user.userClass,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                    fontFamily: 'Alexandria',
                                  ),
                                )
                              : null,
                          trailing: GestureDetector(
                            onTap: () {
                              widget.onAdd(user);
                              Navigator.pop(context);
                            },
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: widget.accentColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
