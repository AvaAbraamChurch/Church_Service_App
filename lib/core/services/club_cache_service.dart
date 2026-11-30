import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Warms the Firestore local cache with all children documents on app launch,
/// so that QR-scan / short-ID lookups work offline.
///
/// Only staff (servants, super servants, priests, admins) may list children —
/// for anyone else the rules deny the query, so it is skipped.
class ClubCacheService {
  static final ClubCacheService _instance = ClubCacheService._internal();
  factory ClubCacheService() => _instance;
  ClubCacheService._internal();

  @visibleForTesting
  ClubCacheService.forTest();

  static const _staffTypes = {'SV', 'SS', 'PR'};

  bool _preloaded = false;

  /// Call from main() after Firebase is initialised. Returns whether the
  /// children were fetched. Errors are swallowed – preload is best-effort.
  Future<bool> preloadChildren({FirebaseFirestore? db, String? uid}) async {
    if (_preloaded) return true;
    try {
      final fs = db ?? FirebaseFirestore.instance;
      final me = db == null ? FirebaseAuth.instance.currentUser?.uid : uid;
      if (me == null) return false;
      final mine = (await fs.collection('users').doc(me).get()).data();
      final staff =
          mine != null &&
          (_staffTypes.contains(mine['userType']) || mine['isAdmin'] == true);
      if (!staff) return false;
      // Fetch from server-and-cache so the local SQLite store is populated.
      await fs
          .collection('users')
          .where('userType', isEqualTo: 'CH')
          .get(const GetOptions(source: Source.serverAndCache));
      _preloaded = true;
      return true;
    } catch (_) {
      // Network may be unavailable; the cache will warm progressively.
      return false;
    }
  }

  /// Re-triggers preload (e.g. on connectivity restored).
  void invalidate() => _preloaded = false;
}
