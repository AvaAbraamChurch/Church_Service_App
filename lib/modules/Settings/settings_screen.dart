import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/notification_prefs.dart';
import '../../core/models/user/user_model.dart';
import '../../core/repositories/bible_repository.dart';
import '../../core/utils/userType_enum.dart';
import '../AccountSwitcher/account_switcher_screen.dart';
import '../Home/Hymns/hymn_reader_view.dart';
import '../Home/stitch_widgets.dart';
import '../Profile/avatar_customizer_screen.dart';
import '../Support/support_screen.dart';
import '../../core/constants/app_version.dart';

/// Settings (from the drawer): notifications, reading & fonts, account and
/// about. Everything here is the user's own — no staff controls.
class SettingsScreen extends StatefulWidget {
  final UserModel user;

  /// Persists notification switches (tests replace it).
  final Future<void> Function(String uid, NotificationPrefs p)? savePrefs;

  /// Reads the raw users/{uid} doc (for notificationPrefs).
  final Future<Map<String, dynamic>?> Function(String uid)? loadUserDoc;

  /// Called by «تسجيل الخروج» (the drawer passes the real logout flow).
  final Future<void> Function(BuildContext context)? onLogout;

  const SettingsScreen({
    super.key,
    required this.user,
    this.savePrefs,
    this.loadUserDoc,
    this.onLogout,
  });

  static const playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.avaabraamchurch.nenshiri_emporo.app';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  NotificationPrefs _prefs = const NotificationPrefs();
  double _bibleFont = BiblePrefs.defaultFontSize;
  bool _tashkeel = true;
  double _hymnScale = 1.0;
  Set<HymnScript> _scripts = HymnScript.values.toSet();
  String _version = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final doc =
          await (widget.loadUserDoc ??
              (uid) async =>
                  (await FirebaseFirestore.instance
                          .collection('users')
                          .doc(uid)
                          .get())
                      .data())(widget.user.id);
      if (mounted) setState(() => _prefs = NotificationPrefs.fromUserData(doc));
    } catch (_) {}
    final f = await BiblePrefs.fontSize();
    final t = await BiblePrefs.showTashkeel();
    final h = await HymnReaderPrefs.scale();
    final s = await HymnReaderPrefs.shown();
    const v = kAppVersion;
    if (!mounted) return;
    setState(() {
      _bibleFont = f;
      _tashkeel = t;
      _hymnScale = h;
      _scripts = s.isEmpty ? HymnScript.values.toSet() : s;
      _version = v;
    });
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _setPrefs(NotificationPrefs p) async {
    final old = _prefs;
    setState(() => _prefs = p);
    try {
      await (widget.savePrefs ?? NotificationPrefs.save)(widget.user.id, p);
    } catch (_) {
      if (mounted) setState(() => _prefs = old);
      _snack('تعذّر حفظ الإعداد، جرّب تاني');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StitchScaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xCC00222A),
          foregroundColor: Colors.white,
          title: const Text(
            'الإعدادات',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: ListView(
          key: const Key('settings-list'),
          padding: const EdgeInsets.all(16),
          children: [
            _section(Icons.notifications_active_rounded, 'الإشعارات', [
              _switch(
                'settings-notif-coupons',
                Icons.stars_rounded,
                'الكوبونات',
                'لما الخادم يضيف أو يخصم كوبونات',
                _prefs.coupons,
                (v) => _setPrefs(_prefs.copyWith(coupons: v)),
              ),
              _switch(
                'settings-notif-nogm',
                Icons.star_rounded,
                'نجم الميلاد',
                'المسابقات الجديدة وتذكير السهرات وقداس العيد',
                _prefs.nogm,
                (v) => _setPrefs(_prefs.copyWith(nogm: v)),
              ),
              if (widget.user.userType == UserType.servant)
                _switch(
                  'settings-notif-absence',
                  Icons.person_off_rounded,
                  'تنبيهات الغياب',
                  'كل سبت: مين من أسرتك بقاله أسبوعين أو أكتر مش بيحضر',
                  _prefs.absence,
                  (v) => _setPrefs(_prefs.copyWith(absence: v)),
                ),
              if (widget.user.userType == UserType.servant)
                _switch(
                  'settings-notif-regulars',
                  Icons.workspace_premium_rounded,
                  'تقرير المواظبة الشهري',
                  'أول كل شهر: مين حضر ٤ مرات أو أكتر في القداس ومدارس الأحد والألحان ودرس الكتاب',
                  _prefs.regulars,
                  (v) => _setPrefs(_prefs.copyWith(regulars: v)),
                ),
              _note('إعلانات الكنيسة العامة بتوصل للكل دايماً.'),
            ]),
            _section(Icons.text_fields_rounded, 'القراءة والخط', [
              _sliderRow(
                'settings-bible-font',
                'خط الكتاب المقدس',
                _bibleFont,
                BiblePrefs.minFontSize,
                BiblePrefs.maxFontSize,
                '${_bibleFont.round()}',
                (v) => setState(() => _bibleFont = v),
                (v) => BiblePrefs.setFontSize(v),
              ),
              Text(
                'في البدء خلق الله السماوات والأرض',
                style: TextStyle(color: Stitch.ink, fontSize: _bibleFont),
              ),
              _switch(
                'settings-tashkeel',
                Icons.abc_rounded,
                'إظهار التشكيل',
                'في نص الكتاب المقدس',
                _tashkeel,
                (v) {
                  setState(() => _tashkeel = v);
                  BiblePrefs.setShowTashkeel(v);
                },
              ),
              const Divider(color: Colors.white12, height: 24),
              _sliderRow(
                'settings-hymn-font',
                'خط الألحان',
                _hymnScale,
                HymnReaderPrefs.minScale,
                HymnReaderPrefs.maxScale,
                '${(_hymnScale * 100).round()}%',
                (v) => setState(() => _hymnScale = v),
                (v) => HymnReaderPrefs.setScale(v),
              ),
              const SizedBox(height: 4),
              const Text(
                'اللغات اللي تظهر في اللحن',
                style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final s in HymnScript.values)
                    FilterChip(
                      key: Key('settings-script-${s.name}'),
                      label: Text(s.label),
                      selected: _scripts.contains(s),
                      showCheckmark: false,
                      selectedColor: Stitch.gold,
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        color: _scripts.contains(s)
                            ? Stitch.ground
                            : Stitch.ink,
                        fontWeight: FontWeight.bold,
                      ),
                      onSelected: (_) {
                        final next = {..._scripts};
                        if (next.contains(s)) {
                          if (next.length == 1) return;
                          next.remove(s);
                        } else {
                          next.add(s);
                        }
                        setState(() => _scripts = next);
                        HymnReaderPrefs.setShown(next);
                      },
                    ),
                ],
              ),
            ]),
            _section(Icons.person_rounded, 'الحساب', [
              _action(
                'settings-password',
                Icons.lock_reset_rounded,
                'تغيير كلمة السر',
                _changePassword,
              ),
              _action(
                'settings-avatar',
                Icons.face_rounded,
                'تعديل الصورة الرمزية',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AvatarCustomizerScreen(
                      userId: widget.user.id,
                      existingAvatar: widget.user.avatar,
                    ),
                  ),
                ),
              ),
              _action(
                'settings-switch',
                Icons.swap_horiz_rounded,
                'تبديل الحساب',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AccountSwitcherScreen(),
                  ),
                ),
              ),
              _action(
                'settings-logout',
                Icons.logout_rounded,
                'تسجيل الخروج',
                _logout,
                danger: true,
              ),
            ]),
            _section(Icons.info_outline_rounded, 'عن التطبيق', [
              _infoRow('الإصدار', _version.isEmpty ? '—' : _version),
              _action(
                'settings-help',
                Icons.support_agent_rounded,
                'المساعدة والدعم',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SupportScreen()),
                ),
              ),
              _action(
                'settings-rate',
                Icons.star_rate_rounded,
                'قيّم التطبيق على Google Play',
                () => launchUrl(
                  Uri.parse(SettingsScreen.playStoreUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ]),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- parts

  Widget _section(IconData icon, String title, List<Widget> children) =>
      StitchCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Stitch.gold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: Stitch.gold, size: 20),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      );

  Widget _switch(
    String key,
    IconData icon,
    String title,
    String sub,
    bool value,
    ValueChanged<bool> onChanged,
  ) => SwitchListTile(
    key: Key(key),
    contentPadding: EdgeInsets.zero,
    secondary: Icon(icon, color: Stitch.aqua),
    title: Text(title, style: const TextStyle(color: Colors.white)),
    subtitle: Text(
      sub,
      style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
    ),
    value: value,
    activeThumbColor: Stitch.gold,
    onChanged: onChanged,
  );

  Widget _note(String t) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        const Icon(Icons.info_outline, size: 14, color: Stitch.inkMuted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            t,
            style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
          ),
        ),
      ],
    ),
  );

  Widget _sliderRow(
    String key,
    String label,
    double value,
    double min,
    double max,
    String shown,
    ValueChanged<double> onChanged,
    ValueChanged<double> onEnd,
  ) => Row(
    children: [
      SizedBox(
        width: 110,
        child: Text(label, style: const TextStyle(color: Colors.white)),
      ),
      Expanded(
        child: Slider(
          key: Key(key),
          value: value.clamp(min, max),
          min: min,
          max: max,
          activeColor: Stitch.gold,
          inactiveColor: Colors.white12,
          onChanged: onChanged,
          onChangeEnd: onEnd,
        ),
      ),
      SizedBox(
        width: 44,
        child: Text(
          shown,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Stitch.gold),
        ),
      ),
    ],
  );

  Widget _action(
    String key,
    IconData icon,
    String title,
    VoidCallback onTap, {
    bool danger = false,
  }) => ListTile(
    key: Key(key),
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: danger ? const Color(0xFFFFB4AB) : Stitch.aqua),
    title: Text(
      title,
      style: TextStyle(color: danger ? const Color(0xFFFFB4AB) : Colors.white),
    ),
    trailing: const Icon(Icons.chevron_left, color: Stitch.inkMuted),
    onTap: onTap,
  );

  Widget _infoRow(String a, String b) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Text(a, style: const TextStyle(color: Colors.white)),
        const Spacer(),
        Text(b, style: const TextStyle(color: Stitch.gold)),
      ],
    ),
  );

  // --------------------------------------------------------------- actions

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تسجيل الخروج'),
          content: const Text('هل أنت متأكد من رغبتك في تسجيل الخروج؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const Key('settings-logout-confirm'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) await widget.onLogout?.call(context);
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: const Text('تغيير كلمة السر'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: current,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'كلمة السر الحالية',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: next,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'كلمة السر الجديدة (6 حروف على الأقل)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirm,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'تأكيد كلمة السر الجديدة',
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: const TextStyle(color: Color(0xFFFFB4AB)),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        final msg = validateNewPassword(
                          next.text,
                          confirm.text,
                        );
                        if (msg != null) return set(() => error = msg);
                        set(() {
                          busy = true;
                          error = null;
                        });
                        final r = await changePassword(current.text, next.text);
                        if (!ctx.mounted) return;
                        if (r == null) {
                          Navigator.pop(ctx);
                          _snack('اتغيرت كلمة السر ✓');
                        } else {
                          set(() {
                            busy = false;
                            error = r;
                          });
                        }
                      },
                child: Text(busy ? 'جاري الحفظ…' : 'حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      current.dispose();
      next.dispose();
      confirm.dispose();
    });
  }
}

/// Null when the new password is acceptable, otherwise an Arabic message.
String? validateNewPassword(String next, String confirm) {
  if (next.length < 6) return 'كلمة السر لازم تكون 6 حروف على الأقل';
  if (next != confirm) return 'كلمتين السر مش متطابقين';
  return null;
}

/// Re-authenticates with [current] then sets [next]. Null on success.
Future<String?> changePassword(String current, String next) async {
  final u = FirebaseAuth.instance.currentUser;
  if (u == null || u.email == null) return 'لازم تكون مسجّل دخول';
  try {
    await u.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: u.email!, password: current),
    );
    await u.updatePassword(next);
    return null;
  } on FirebaseAuthException catch (e) {
    return switch (e.code) {
      'wrong-password' || 'invalid-credential' => 'كلمة السر الحالية غلط',
      'weak-password' => 'كلمة السر الجديدة ضعيفة',
      'too-many-requests' => 'محاولات كتير، استنى شوية وجرّب',
      _ => 'تعذّر تغيير كلمة السر',
    };
  } catch (_) {
    return 'تعذّر تغيير كلمة السر';
  }
}
