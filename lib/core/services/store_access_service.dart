import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Gates access to the Store (both the customer-facing store and the
/// store admin dashboard) based on a minimum app version published via
/// Firebase Remote Config. Anyone running an app build older than
/// `min_store_version` is blocked from opening the store until they update,
/// so old client logic (e.g. the previous gender-based product filtering)
/// can never be used against the new class-based store data.
class StoreAccessService {
  StoreAccessService._();

  static const String minStoreVersionKey = 'min_store_version';
  static const String _googlePlayUrl =
      'https://play.google.com/store/apps/details?id=com.avaabraamchurch.nenshiri_emporo.app';

  static String get googlePlayUrl => _googlePlayUrl;

  /// Compares two dot-separated version strings.
  /// Returns positive if [version1] > [version2], negative if less, 0 if equal.
  static int _compareVersions(String version1, String version2) {
    final parts1 = version1.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final parts2 = version2.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    final maxLength = parts1.length > parts2.length ? parts1.length : parts2.length;
    while (parts1.length < maxLength) {
      parts1.add(0);
    }
    while (parts2.length < maxLength) {
      parts2.add(0);
    }

    for (var i = 0; i < maxLength; i++) {
      if (parts1[i] > parts2[i]) return 1;
      if (parts1[i] < parts2[i]) return -1;
    }
    return 0;
  }

  /// Returns the minimum store-compatible version configured remotely, or
  /// null if none is configured (in which case access is always allowed).
  static String? get _minStoreVersion {
    try {
      final value = FirebaseRemoteConfig.instance.getString(minStoreVersionKey);
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  /// Whether the app running on this device is allowed to open the store.
  /// Fails open (returns true) if the check itself errors out, so a Remote
  /// Config or platform issue never fully locks everyone out of the store.
  static Future<bool> isStoreAccessAllowed() async {
    try {
      final minVersion = _minStoreVersion;
      if (minVersion == null) return true;

      final packageInfo = await PackageInfo.fromPlatform();
      return _compareVersions(packageInfo.version, minVersion) >= 0;
    } catch (_) {
      return true;
    }
  }
}
