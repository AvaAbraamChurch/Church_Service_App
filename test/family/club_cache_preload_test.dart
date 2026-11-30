import 'package:church/core/services/club_cache_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'only staff warm the children cache (children may not list users)',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('users').doc('kid').set({'userType': 'CH'});
      await db.collection('users').doc('sv').set({'userType': 'SV'});
      await db.collection('users').doc('pr').set({'userType': 'PR'});

      expect(
        await ClubCacheService.forTest().preloadChildren(db: db, uid: 'kid'),
        isFalse,
      );
      expect(
        await ClubCacheService.forTest().preloadChildren(db: db, uid: null),
        isFalse,
      );
      expect(
        await ClubCacheService.forTest().preloadChildren(db: db, uid: 'sv'),
        isTrue,
      );
      expect(
        await ClubCacheService.forTest().preloadChildren(db: db, uid: 'pr'),
        isTrue,
      );
    },
  );
}
