import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/blocs/auth/auth_cubit.dart';
import '../../core/blocs/auth/auth_states.dart';
import '../../core/models/bible/bible_sections.dart';
import '../../core/models/user/user_model.dart';
import '../../core/repositories/bible_repository.dart';
import '../../core/repositories/hymn_recitation_repository.dart';
import '../../core/repositories/users_reopsitory.dart';
import '../../core/services/cloudinary_upload_service.dart';
import '../../core/services/daily_progress_service.dart';
import '../../core/styles/button_themes.dart';
import '../../core/styles/colors.dart';
import '../../core/utils/gender_enum.dart';
import '../../core/utils/service_enum.dart';
import '../../core/utils/userType_enum.dart';
import '../../shared/avatar_display_widget.dart';
import '../../shared/widgets.dart';
import '../Auth/login/login_screen.dart';
import '../Home/stitch_widgets.dart';
import '../Store/admin_dashboard.dart';
import '../Store/store_screen.dart';
import 'avatar_customizer_screen.dart';
import 'profile_badges.dart';

/// «حسابي» (Stitch _6): identity, coupons, badges, personal data (editable),
/// password and logout.
class ProfileScreen extends StatefulWidget {
  /// The signed-in user; defaults to a live Firestore stream.
  final Stream<UserModel?>? userStream;

  /// Saves the editable fields; defaults to UsersRepository.updateUser.
  final Future<void> Function(String uid, Map<String, dynamic> data)? saveUser;

  /// Loads badge progress; defaults to device + Firestore sources.
  final Future<ProfileStats> Function(UserModel user)? loadStats;

  /// Signs out; defaults to AuthCubit + LoginScreen.
  final Future<void> Function(BuildContext context)? onLogout;

  const ProfileScreen({
    super.key,
    this.userStream,
    this.saveUser,
    this.loadStats,
    this.onLogout,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

/// Age in whole years on [today].
int ageOn(DateTime birthday, DateTime today) {
  var age = today.year - birthday.year;
  if (today.month < birthday.month ||
      (today.month == birthday.month && today.day < birthday.day)) {
    age--;
  }
  return age;
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _uploader = CloudinaryUploadService();
  late final Stream<UserModel?> _stream = widget.userStream ??
      UsersRepository()
          .getUserByIdStream(FirebaseAuth.instance.currentUser?.uid ?? '');

  bool _editing = false;
  bool _saving = false;
  File? _image;
  String? _avatarSvg;
  DateTime? _birthday;
  Future<ProfileStats>? _stats;

  final _name = TextEditingController();
  final _username = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  bool _isChild(UserModel u) => u.userType == UserType.child;

  void _fill(UserModel u) {
    _name.text = u.fullName;
    _username.text = u.username;
    _phone.text = u.phoneNumber ?? '';
    _address.text = u.address ?? '';
    _birthday = u.birthday;
  }

  void _startEdit(UserModel u) => setState(() {
        _fill(u);
        _editing = true;
      });

  void _cancel(UserModel u) => setState(() {
        _fill(u);
        _editing = false;
        _image = null;
        _avatarSvg = null;
      });

  Future<void> _save(UserModel u) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      String? imageUrl;
      if (_image != null) {
        imageUrl = await _uploader.uploadProfileImage(_image!, u.id);
      }
      final data = <String, dynamic>{
        'fullName': _name.text.trim(),
        'username': _username.text.trim(),
        'phoneNumber': _phone.text.trim(),
        'address': _address.text.trim(),
        if (imageUrl != null) 'profileImageUrl': imageUrl,
        if (_avatarSvg != null) 'avatar': _avatarSvg,
        if (_birthday != null) 'birthday': _birthday,
      };
      await (widget.saveUser ?? UsersRepository().updateUser)(u.id, data);
      if (!mounted) return;
      setState(() {
        _editing = false;
        _image = null;
        _avatarSvg = null;
      });
      _snack('اتحفظت بياناتك ✅');
    } catch (e) {
      if (mounted) _snack('مقدرناش نحفظ — جرّب تاني', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String text, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red.shade700 : Stitch.teal,
        behavior: SnackBarBehavior.floating,
      ));

  // ---------------------------------------------------------------- photo

  Future<void> _photoOptions(UserModel u) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Stitch.ground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              key: const Key('profile-photo-avatar'),
              leading: const Icon(Icons.face_rounded, color: Stitch.gold),
              title: const Text('اعمل أفاتار كرتوني',
                  style: TextStyle(color: Colors.white)),
              onTap: () => Navigator.pop(ctx, 'avatar'),
            ),
            ListTile(
              key: const Key('profile-photo-gallery'),
              leading:
                  const Icon(Icons.photo_library_rounded, color: Stitch.gold),
              title: const Text('اختار صورة من المعرض',
                  style: TextStyle(color: Colors.white)),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == 'avatar') await _openAvatar(u);
    if (choice == 'gallery') {
      final XFile? img = await _uploader.pickProfileImage();
      if (img != null) {
        setState(() {
          if (!_editing) _fill(u);
          _image = File(img.path);
          _avatarSvg = null;
          _editing = true;
        });
      }
    }
  }

  Future<void> _openAvatar(UserModel u) async {
    final svg = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AvatarCustomizerScreen(userId: u.id, existingAvatar: u.avatar),
      ),
    );
    if (svg != null && mounted) {
      setState(() {
        if (!_editing) _fill(u);
        _avatarSvg = svg;
        _image = null;
        _editing = true;
      });
    }
  }

  Future<void> _pickBirthday() async {
    final picked = await showDatePicker(
      context: context,
      initialDate:
          _birthday ?? DateTime.now().subtract(const Duration(days: 365 * 10)),
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _birthday = picked);
  }

  // ---------------------------------------------------------------- stats

  Future<ProfileStats> _defaultStats(UserModel u) async {
    int streak = 0, chapters = 0, hymns = 0;
    var nogm = <String>[];
    try {
      streak = await DailyProgressService().touchStreak(u.id);
    } catch (_) {}
    try {
      final ids = [
        for (final s in [...oldTestamentSections, ...newTestamentSections])
          ...s.bookIds,
      ];
      chapters = (await BiblePrefs.readCounts(ids))
          .values
          .fold(0, (a, b) => a + b);
    } catch (_) {}
    try {
      final mine = await HymnRecitationRepository().watchMine(u.id).first;
      hymns = mine.values.where((r) => r.isApproved).length;
    } catch (_) {}
    try {
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(u.id)
          .collection('badges')
          .get();
      nogm = [for (final d in snap.docs) '${d.data()['title'] ?? 'وسام'}'];
    } catch (_) {}
    return ProfileStats(
      streakDays: streak,
      chaptersRead: chapters,
      approvedHymns: hymns,
      coupons: u.couponPoints,
      nogmBadges: nogm,
    );
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('لأ'),
          ),
          TextButton(
            key: const Key('profile-logout-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('خروج', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (widget.onLogout != null) return widget.onLogout!(context);
    await AuthCubit().logOut();
    if (mounted) navigateAndFinish(context, LoginScreen());
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) => StreamBuilder<UserModel?>(
        stream: _stream,
        builder: (context, snap) {
          final u = snap.data;
          if (u == null) {
            return Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(
                child: snap.connectionState == ConnectionState.waiting
                    ? const CircularProgressIndicator(color: Stitch.gold)
                    : const Text('لم يتم العثور على بيانات المستخدم',
                        style: TextStyle(color: Colors.white)),
              ),
            );
          }
          if (!_editing) _fill(u);
          if (_isChild(u)) {
            _stats ??= (widget.loadStats ?? _defaultStats)(u);
          }
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Form(
              key: _formKey,
              child: ListView(
                key: const Key('profile-list'),
                padding: EdgeInsets.fromLTRB(
                    16, MediaQuery.of(context).padding.top + 12, 16, 110),
                children: [
                  _header(u),
                  const SizedBox(height: 16),
                  _identity(u),
                  const SizedBox(height: 14),
                  _coupons(u),
                  if (_isChild(u)) ...[
                    const SizedBox(height: 18),
                    _badges(),
                  ],
                  const SizedBox(height: 18),
                  _details(u),
                  if (_editing) ...[
                    const SizedBox(height: 14),
                    _saveBar(u),
                  ],
                  const SizedBox(height: 18),
                  _actions(),
                ],
              ),
            ),
          );
        },
      );

  Widget _header(UserModel u) => Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
                color: Stitch.gold, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              u.serviceType.displayName,
              style: const TextStyle(
                  color: Stitch.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
            ),
          ),
          const Text(
            'حسابي',
            style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold),
          ),
        ],
      );

  Widget _avatar(UserModel u) {
    if (_image != null) {
      return ClipOval(
        child: Image.file(_image!, width: 92, height: 92, fit: BoxFit.cover),
      );
    }
    final shown = _avatarSvg != null ? u.copyWith(avatar: _avatarSvg) : u;
    return AvatarDisplayWidget(
      user: shown,
      imageUrl: shown.profileImageUrl,
      name: shown.fullName,
      size: 92,
    );
  }

  Widget _identity(UserModel u) => StitchCard(
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Stitch.gold, Color(0xFFF4D086), Stitch.gold],
                    ),
                  ),
                  child: _avatar(u),
                ),
                PositionedDirectional(
                  bottom: 0,
                  end: -4,
                  child: Material(
                    color: Stitch.gold,
                    shape: const CircleBorder(),
                    child: InkWell(
                      key: const Key('profile-photo'),
                      customBorder: const CircleBorder(),
                      onTap: () => _photoOptions(u),
                      child: const Padding(
                        padding: EdgeInsets.all(7),
                        child: Icon(Icons.photo_camera_rounded,
                            size: 18, color: Stitch.ground),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              u.fullName,
              key: const Key('profile-name'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            StitchPill(
              [
                u.userType.label,
                if ((u.homeClass ?? u.userClass).isNotEmpty)
                  u.homeClass ?? u.userClass,
              ].join(' • '),
              icon: Icons.star_rounded,
              color: Stitch.gold,
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              key: const Key('profile-avatar'),
              onPressed: () => _openAvatar(u),
              style: TextButton.styleFrom(
                foregroundColor: Stitch.aqua,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
              label: const Text('تخصيص الصورة الرمزية'),
            ),
          ],
        ),
      );

  Widget _coupons(UserModel u) {
    final storeAdmin = u.storeAdmin && u.userType != UserType.child;
    return StitchCard(
      highlighted: true,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFFF4D086), Stitch.gold]),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.stars_rounded, color: Stitch.ground),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: '${u.couponPoints}',
                      style: const TextStyle(
                          color: Stitch.gold,
                          fontSize: 26,
                          fontWeight: FontWeight.bold),
                    ),
                    const TextSpan(
                      text: ' كوبون',
                      style: TextStyle(color: Stitch.inkMuted, fontSize: 13),
                    ),
                  ]),
                  key: const Key('profile-coupons'),
                ),
                const Text(
                  'نقاط الحضور ومسابقات الكنيسة',
                  style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            key: const Key('profile-store'),
            style: FilledButton.styleFrom(
              backgroundColor: Stitch.gold,
              foregroundColor: Stitch.ground,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => navigateTo(
              context,
              storeAdmin
                  ? AdminDashboard(currentUser: u)
                  : const StoreScreen(),
            ),
            icon: Icon(
                storeAdmin ? Icons.storefront_rounded : Icons.redeem_rounded,
                size: 18),
            label: Text(storeAdmin ? 'إدارة المعرض' : 'المتجر'),
          ),
        ],
      ),
    );
  }

  Widget _badges() => FutureBuilder<ProfileStats>(
        future: _stats,
        builder: (context, snap) {
          final list = profileBadges(snap.data ?? const ProfileStats());
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'الأوسمة والإنجازات',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  StitchPill(
                    '${unlockedCount(list)} / ${list.length}',
                    key: const Key('profile-badges-count'),
                    color: Stitch.gold,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 132,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => _badge(list[i]),
                ),
              ),
            ],
          );
        },
      );

  Widget _badge(ProfileBadge b) => Container(
        width: 108,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Stitch.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: b.unlocked
                ? Stitch.gold.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: b.unlocked
                      ? Stitch.gold.withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.06),
                  child: Icon(b.icon,
                      color: b.unlocked ? Stitch.gold : Colors.white38),
                ),
                if (!b.unlocked)
                  const PositionedDirectional(
                    bottom: -2,
                    end: -2,
                    child: Icon(Icons.lock_rounded,
                        size: 16, color: Colors.white54),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              b.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: b.unlocked ? Colors.white : Colors.white60,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              b.unlocked && b.level > 1 && b.title == 'مواظب'
                  ? 'المستوى ${b.level}'
                  : b.unlocked
                      ? 'نشط ✨'
                      : b.progressLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: b.unlocked ? Stitch.mint : Stitch.inkMuted,
                fontSize: 11,
              ),
            ),
          ],
        ),
      );

  // --------------------------------------------------------------- details

  Widget _details(UserModel u) {
    final birthday = _birthday;
    final bdText = birthday == null
        ? 'مش متسجّل'
        : '${birthday.day}/${birthday.month}/${birthday.year} '
            '(${ageOn(birthday, DateTime.now())} سنة)';
    return StitchCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _isChild(u) ? 'بيانات المخدوم' : 'بياناتي',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold),
                ),
              ),
              if (!_editing)
                IconButton(
                  key: const Key('profile-edit'),
                  tooltip: 'تعديل',
                  icon: const Icon(Icons.edit_rounded, color: Stitch.gold),
                  onPressed: () => _startEdit(u),
                ),
            ],
          ),
          const SizedBox(height: 4),
          _field(Icons.person_rounded, 'الاسم', _name, u.fullName,
              key: 'name', required: true),
          _field(Icons.alternate_email_rounded, 'اسم المستخدم', _username,
              u.username,
              key: 'username', required: true),
          _row(Icons.email_rounded, 'البريد الإلكتروني', u.email),
          _field(Icons.call_rounded, 'رقم الهاتف', _phone, u.phoneNumber ?? '',
              key: 'phone', keyboard: TextInputType.phone),
          _field(Icons.home_rounded, 'العنوان', _address, u.address ?? '',
              key: 'address'),
          _editing
              ? ListTile(
                  key: const Key('profile-birthday'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cake_rounded, color: Stitch.aqua),
                  title: const Text('تاريخ الميلاد',
                      style: TextStyle(color: Stitch.inkMuted, fontSize: 12)),
                  subtitle: Text(bdText,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 15)),
                  trailing:
                      const Icon(Icons.edit_calendar_rounded, color: Stitch.gold),
                  onTap: _pickBirthday,
                )
              : _row(Icons.cake_rounded, 'تاريخ الميلاد', bdText),
          _row(Icons.school_rounded, 'الفصل', u.homeClass ?? u.userClass),
          _row(Icons.groups_rounded, 'الخدمة', u.serviceType.displayName),
          _row(Icons.wc_rounded, 'النوع', u.gender.label),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, color: Stitch.aqua, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style:
                          const TextStyle(color: Stitch.inkMuted, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text(value.isEmpty ? '—' : value,
                      style:
                          const TextStyle(color: Colors.white, fontSize: 15)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _field(
    IconData icon,
    String label,
    TextEditingController c,
    String value, {
    required String key,
    bool required = false,
    TextInputType? keyboard,
  }) {
    if (!_editing) return _row(icon, label, value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TextFormField(
        key: Key('profile-field-$key'),
        controller: c,
        keyboardType: keyboard,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          prefixIcon: Icon(icon, color: Stitch.aqua),
          labelText: label,
          labelStyle: const TextStyle(color: Stitch.inkMuted),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.06),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
        ),
        validator: required
            ? (v) => (v ?? '').trim().isEmpty ? 'مطلوب' : null
            : null,
      ),
    );
  }

  Widget _saveBar(UserModel u) => Row(
        children: [
          Expanded(
            child: OutlinedButton(
              key: const Key('profile-cancel'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white38),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _saving ? null : () => _cancel(u),
              child: const Text('إلغاء'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: StitchButton(
              key: const Key('profile-save'),
              label: _saving ? 'جاري الحفظ…' : 'حفظ التعديلات',
              icon: Icons.check_rounded,
              gold: true,
              onPressed: _saving ? null : () => _save(u),
            ),
          ),
        ],
      );

  Widget _actions() => StitchCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            ListTile(
              key: const Key('profile-password'),
              leading: const Icon(Icons.lock_reset_rounded, color: Stitch.aqua),
              title: const Text('تغيير كلمة المرور',
                  style: TextStyle(color: Colors.white)),
              trailing: const Icon(Icons.chevron_left_rounded,
                  color: Stitch.inkMuted),
              onTap: () => showDialog(
                context: context,
                builder: (_) => const _ChangePasswordDialog(),
              ),
            ),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.1)),
            ListTile(
              key: const Key('profile-logout'),
              leading: const Icon(Icons.logout_rounded, color: Color(0xFFFF8A80)),
              title: const Text('تسجيل الخروج من الحساب',
                  style: TextStyle(color: Color(0xFFFF8A80))),
              onTap: _logout,
            ),
          ],
        ),
      );
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscureCurrentPassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.grey[900],
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: teal300.withValues(alpha: 0.3), width: 1),
      ),
      title: Row(
        children: [
          Icon(Icons.lock_reset, color: teal300, size: 28),
          const SizedBox(width: 12),
          const Text(
            'تغيير كلمة المرور',
            style: TextStyle(color: Colors.white, fontSize: 20),
          ),
        ],
      ),
      content: BlocConsumer<AuthCubit, AuthState>(
        listener: (context, state) {
          if (state is AuthPasswordChanged) {
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('تم تغيير كلمة المرور بنجاح'),
                backgroundColor: Colors.green,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
          } else if (state is AuthFailure) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.error),
                backgroundColor: Colors.red,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
          }
        },
        builder: (context, state) {
          final isLoading = state is AuthLoading;
          return SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Current Password
                  TextFormField(
                    controller: _currentPasswordController,
                    obscureText: _obscureCurrentPassword,
                    enabled: !isLoading,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور الحالية',
                      labelStyle: TextStyle(color: teal300),
                      prefixIcon: Icon(Icons.lock_outline, color: teal300),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureCurrentPassword ? Icons.visibility_off : Icons.visibility,
                          color: Colors.grey,
                        ),
                        onPressed: () => setState(() => _obscureCurrentPassword = !_obscureCurrentPassword),
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300.withValues(alpha: 0.3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300.withValues(alpha: 0.3)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300, width: 2),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'الرجاء إدخال كلمة المرور الحالية';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  // New Password
                  TextFormField(
                    controller: _newPasswordController,
                    obscureText: _obscureNewPassword,
                    enabled: !isLoading,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور الجديدة',
                      labelStyle: TextStyle(color: teal300),
                      prefixIcon: Icon(Icons.lock, color: teal300),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureNewPassword ? Icons.visibility_off : Icons.visibility,
                          color: Colors.grey,
                        ),
                        onPressed: () => setState(() => _obscureNewPassword = !_obscureNewPassword),
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300.withValues(alpha: 0.3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300.withValues(alpha: 0.3)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300, width: 2),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'الرجاء إدخال كلمة المرور الجديدة';
                      }
                      if (value.length < 6) {
                        return 'كلمة المرور يجب أن تكون 6 أحرف على الأقل';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  // Confirm Password
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirmPassword,
                    enabled: !isLoading,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'تأكيد كلمة المرور',
                      labelStyle: TextStyle(color: teal300),
                      prefixIcon: Icon(Icons.lock_clock, color: teal300),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscureConfirmPassword ? Icons.visibility_off : Icons.visibility,
                          color: Colors.grey,
                        ),
                        onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                      ),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300.withValues(alpha: 0.3)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300.withValues(alpha: 0.3)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: teal300, width: 2),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'الرجاء تأكيد كلمة المرور';
                      }
                      if (value != _newPasswordController.text) {
                        return 'كلمة المرور غير متطابقة';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'إلغاء',
            style: TextStyle(color: Colors.grey[400]),
          ),
        ),
        BlocBuilder<AuthCubit, AuthState>(
          builder: (context, state) {
            final isLoading = state is AuthLoading;
            return ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () {
                      if (_formKey.currentState!.validate()) {
                        AuthCubit.get(context).changePassword(
                          currentPassword: _currentPasswordController.text,
                          newPassword: _newPasswordController.text,
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: readableFilled(teal500),
                foregroundColor: onColorFor(readableFilled(teal500)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Text('تغيير'),
            );
          },
        ),
      ],
    );
  }
}

