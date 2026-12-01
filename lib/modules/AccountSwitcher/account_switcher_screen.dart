import 'package:church/core/services/account_manager_service.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/modules/Auth/login/login_screen.dart';
import 'package:church/modules/Splash/splash_screen.dart';
import 'package:church/shared/widgets.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';

class AccountSwitcherScreen extends StatefulWidget {
  /// Injected in tests.
  final AccountManagerService? accountManager;

  const AccountSwitcherScreen({super.key, this.accountManager});

  @override
  State<AccountSwitcherScreen> createState() => _AccountSwitcherScreenState();
}

class _AccountSwitcherScreenState extends State<AccountSwitcherScreen> {
  late final AccountManagerService _accountManager =
      widget.accountManager ?? AccountManagerService();
  List<Map<String, dynamic>> _accounts = [];
  String? _activeAccountId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    setState(() => _loading = true);

    final accounts = await _accountManager.getSavedAccounts();
    final activeId = await _accountManager.getActiveAccountId();

    setState(() {
      _accounts = accounts;
      _activeAccountId = activeId;
      _loading = false;
    });
  }

  Future<void> _switchAccount(String userId, {String? password}) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    final result = await _accountManager.switchAccount(
      userId,
      password: password,
    );

    if (mounted) {
      Navigator.pop(context); // Close loading

      if (result == SwitchResult.needsPassword) {
        final typed = await _askPassword(userId, wrong: password != null);
        if (typed != null && mounted) {
          await _switchAccount(userId, password: typed);
        }
        return;
      }

      if (result == SwitchResult.ok) {
        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم التبديل إلى الحساب بنجاح'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 1),
          ),
        );

        // Wait a moment for the message to show
        await Future.delayed(const Duration(milliseconds: 500));

        if (!mounted) return;

        // Restart the app by navigating to splash screen and removing all previous routes
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const SplashScreen()),
          (route) => false, // Remove all previous routes
        );
      } else {
        // Show error dialog with option to login manually
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text(
              'فشل التبديل',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
            content: const Text(
              'تعذّر التبديل دلوقتي. اتأكد من الإنترنت وجرّب تاني. حسابك الحالي لسه مفتوح.',
              style: TextStyle(fontFamily: 'Alexandria'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context); // Close dialog
                  // Navigate to login screen
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (context) => const LoginScreen(),
                    ),
                    (route) => false,
                  );
                },
                child: const Text('تسجيل الدخول'),
              ),
            ],
          ),
        );
      }
    }
  }

  Future<void> _removeAccount(String userId, String email) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'إزالة الحساب',
          style: TextStyle(fontFamily: 'Alexandria'),
        ),
        content: Text(
          'هل تريد إزالة الحساب "$email" من القائمة؟',
          style: const TextStyle(fontFamily: 'Alexandria'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: readableFilled(Colors.red),
            foregroundColor: onColorFor(readableFilled(Colors.red)),),
            child: const Text('إزالة'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _accountManager.removeAccount(userId);
      _loadAccounts();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إزالة الحساب'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  /// Asks for the password of [userId]'s account (first time on this build,
  /// or after it changed). Returns null when cancelled.
  Future<String?> _askPassword(String userId, {required bool wrong}) {
    final account = _accounts.firstWhere(
      (a) => a['userId'] == userId,
      orElse: () => const {},
    );
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'اكتب كلمة المرور',
          style: TextStyle(fontFamily: 'Alexandria'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${account['displayName'] ?? ''}\n${account['email'] ?? ''}',
              style: const TextStyle(fontFamily: 'Alexandria', fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('switch-password'),
              controller: ctrl,
              obscureText: true,
              autofocus: true,
              textDirection: TextDirection.ltr,
              onSubmitted: (v) => Navigator.pop(ctx, v.trim().isEmpty ? null : v),
              decoration: InputDecoration(
                labelText: 'كلمة المرور',
                errorText: wrong ? 'كلمة المرور غلط، جرّب تاني' : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'هنحفظها على الجهاز ده علشان التبديل يبقى بضغطة بعد كده.',
              style: TextStyle(fontFamily: 'Alexandria', fontSize: 11),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            key: const Key('switch-password-ok'),
            onPressed: () => Navigator.pop(
              ctx,
              ctrl.text.trim().isEmpty ? null : ctrl.text,
            ),
            child: const Text('دخول'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: StitchPageHeader(
        title: 'تبديل الحساب',
        subtitle: 'الحسابات المحفوظة على الجهاز',
        icon: Icons.swap_horiz_rounded,
        actions: [
              // Debug button to reload accounts
              IconButton(
                icon: const Icon(Icons.refresh, color: Colors.white),
                onPressed: () {
                  _loadAccounts();
                },
              ),
            ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _accounts.isEmpty
          ? _buildEmptyState()
          : _buildAccountsList(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          navigateTo(context, const LoginScreen());
        },
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: const Color(0xFF00897B), // teal600
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'إضافة حساب',
          style: TextStyle(
            fontFamily: 'Alexandria',
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.account_circle_outlined,
            size: 120,
            color: Stitch.inkMuted,
          ),
          const SizedBox(height: 24),
          Text(
            'لا توجد حسابات محفوظة',
            style: TextStyle(
              fontSize: 20,
              color: Stitch.inkMuted,
              fontFamily: 'Alexandria',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'قم بإضافة حساب للبدء',
            style: TextStyle(
              fontSize: 14,
              color: Stitch.inkMuted,
              fontFamily: 'Alexandria',
            ),
          ),
        ],
      ),
    );
  }

  /// Label for the account: display name, else email, else a placeholder.
  String _nameOf(Map<String, dynamic> account) {
    for (final key in ['displayName', 'email']) {
      final v = account[key];
      if (v is String && v.trim().isNotEmpty) return v.trim();
    }
    return 'حساب بدون اسم';
  }

  /// First letter for the avatar: display name, else email, else "?".
  /// Saved accounts can have an empty or missing name, so never assume one.
  String _initialOf(Map<String, dynamic> account) {
    for (final key in ['displayName', 'email']) {
      final v = account[key];
      if (v is String && v.trim().isNotEmpty) {
        return v.trim().characters.first.toUpperCase();
      }
    }
    return '?';
  }

  Widget _buildAccountsList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _accounts.length,
      itemBuilder: (context, index) {
        final account = _accounts[index];
        final isActive = account['userId'] == _activeAccountId;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isActive
                  ? [Colors.green.withValues(alpha: 0.18), Colors.green.withValues(alpha: 0.10)]
                  : [Stitch.card, Stitch.card],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: isActive
                ? Border.all(color: Colors.green[600]!, width: 2)
                : Border.all(color: Colors.white.withValues(alpha: 0.1)),
            boxShadow: [
              BoxShadow(
                color: isActive
                    ? Colors.green.withValues(alpha: 0.3)
                    : Colors.grey.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: isActive ? null : () => _switchAccount(account['userId']),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    // Avatar
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: Colors.green[200],
                          backgroundImage: account['photoUrl'] != null
                              ? NetworkImage(account['photoUrl'])
                              : null,
                          child: account['photoUrl'] == null
                              ? Text(
                                  _initialOf(account),
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green[300],
                                  ),
                                )
                              : null,
                        ),
                        if (isActive)
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.green[600],
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.check,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    // Account Info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _nameOf(account),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green[200],
                                    fontFamily: 'Alexandria',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isActive)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green[600],
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'نشط',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: 'Alexandria',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            account['email'] ?? '',
                            style: TextStyle(
                              fontSize: 14,
                              color: Stitch.inkMuted,
                              fontFamily: 'Alexandria',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue[100],
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  account['userType'] ?? 'user',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.blue[700],
                                    fontFamily: 'Alexandria',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    // Remove Button
                    if (!isActive)
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () =>
                            _removeAccount(account['userId'], account['email']),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
