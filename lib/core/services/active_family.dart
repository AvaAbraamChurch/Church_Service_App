import 'package:church/core/models/user/user_model.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which of his classes a multi-class servant is working on right now.
///
/// A servant serves his own `userClass` plus any `servedClasses` a priest or
/// admin assigned (same gender). The chosen class is stored per user on the
/// device; [apply] swaps it into the signed-in servant's [UserModel] so every
/// screen that reads `userClass` follows the switch.
class ActiveFamily {
  ActiveFamily._();

  static const _prefix = 'activeFamily_';
  static SharedPreferences? _prefs;

  /// Bumped on every switch so open screens can rebuild.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static bool _isServant(UserModel u) =>
      u.userType == UserType.servant && !u.isAdmin;

  /// His own class first, then the assigned ones; trimmed, no blanks/dupes.
  static List<String> classesOf(UserModel u) {
    final home = (u.homeClass ?? u.userClass).trim();
    final all = <String>[
      home,
      if (_isServant(u)) ...u.servedClasses.map((c) => c.trim()),
    ];
    final seen = <String>{};
    return [
      for (final c in all)
        if (c.isNotEmpty && seen.add(c)) c,
    ];
  }

  static bool hasSeveral(UserModel u) => classesOf(u).length > 1;

  static String? selectedFor(String uid) => _prefs?.getString('$_prefix$uid');

  static Future<void> select(String uid, String userClass) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString('$_prefix$uid', userClass);
    changes.value++;
  }

  /// [apply] for whoever is signed in on this device.
  static UserModel applyForMe(UserModel u) {
    String? uid;
    try {
      uid = FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      uid = null; // Firebase not initialised (tests)
    }
    return apply(u, signedInUid: uid);
  }

  /// Returns [u] working on the selected class when it is the signed-in
  /// servant and the selection is still one of his classes; otherwise [u].
  static UserModel apply(UserModel u, {required String? signedInUid}) {
    if (signedInUid == null || u.id != signedInUid || !_isServant(u)) return u;
    final home = (u.homeClass ?? u.userClass).trim();
    final picked = selectedFor(u.id);
    final classes = classesOf(u);
    final target = picked != null && classes.contains(picked) ? picked : home;
    if (target == u.userClass && u.homeClass != null) return u;
    return u.copyWith(userClass: target, homeClass: home);
  }
}
