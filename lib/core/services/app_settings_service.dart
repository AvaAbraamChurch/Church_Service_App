import 'package:cloud_firestore/cloud_firestore.dart';

/// Reads and writes global app feature flags stored in `settings/features`.
///
/// Currently exposes the Club tab open/close switch that admins control from
/// the admin dashboard. Defaults to enabled when the document/field is missing
/// so the app behaves normally before an admin ever touches the setting.
class AppSettingsService {
  final FirebaseFirestore _firestore;

  AppSettingsService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _featuresDoc =>
      _firestore.collection('settings').doc('features');

  static const String _clubEnabledKey = 'clubEnabled';

  /// Live updates of whether the Club tab is open. Defaults to `true`.
  Stream<bool> clubEnabledStream() {
    return _featuresDoc.snapshots().map((doc) {
      final value = doc.data()?[_clubEnabledKey];
      return value is bool ? value : true;
    });
  }

  /// One-shot read of the Club open/close flag. Defaults to `true`.
  Future<bool> getClubEnabled() async {
    try {
      final doc = await _featuresDoc.get();
      final value = doc.data()?[_clubEnabledKey];
      return value is bool ? value : true;
    } catch (_) {
      return true;
    }
  }

  /// Opens (`true`) or closes (`false`) the Club tab for everyone.
  Future<void> setClubEnabled(bool enabled) async {
    await _featuresDoc.set(
      {_clubEnabledKey: enabled, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }
}
