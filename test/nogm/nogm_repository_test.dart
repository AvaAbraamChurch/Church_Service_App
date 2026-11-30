import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _child(String id, {String cls = 'X', String gender = 'M'}) =>
    UserModel.fromMap({
      'fullName': 'Child $id',
      'userType': 'CH',
      'userClass': cls,
      'gender': gender,
    }, id: id);

NogmSeason _season({int target = 10, bool eid = false}) => NogmSeason(
      id: '2026',
      title: 'نجم الميلاد 2026',
      isActive: true,
      starTarget: target,
      eidAttendanceEnabled: eid,
    );

const _hymn = NogmItem(
    id: 'h1', seasonId: '2026', title: 'لحن', stars: 4, coupons: 2, kind: 'hymn');
const _night = NogmItem(
    id: 'n1', seasonId: '2026', title: 'سهرة', stars: 3, coupons: 1, kind: 'night');
const _eid = NogmItem(
    id: 'e1', seasonId: '2026', title: 'العيد', stars: 5, coupons: 3, kind: 'eid');

void main() {
  adminTests();
  servantTests();
  late FakeFirebaseFirestore fs;
  late NogmRepository repo;

  Future<bool> record(NogmSeason s, NogmEventType t, NogmItem i, UserModel c) =>
      repo.recordEvent(
          season: s, type: t, item: i, child: c, recordedBy: 'sv1');

  setUp(() {
    fs = FakeFirebaseFirestore();
    repo = NogmRepository(firestore: fs);
  });

  test('ids', () {
    expect(NogmRepository.progressId('2026', 'c1'), '2026_c1');
    expect(NogmRepository.eventId('2026', NogmEventType.hymn, 'h1', 'c1'),
        '2026_hymn_h1_c1');
    expect(NogmRepository.badgeId('2026'), 'nogm_2026');
  });

  test('first record works with no progress doc; stamps event and progress',
      () async {
    final ok = await record(_season(), NogmEventType.hymn, _hymn, _child('c1'));
    expect(ok, isTrue);
    final ev = await fs.collection('nogmEvents').doc('2026_hymn_h1_c1').get();
    expect(ev.exists, isTrue);
    expect(ev['userId'], 'c1');
    expect(ev['userClass'], 'X');
    expect(ev['userGender'], 'M');
    expect(ev['type'], 'hymn');
    expect(ev['itemId'], 'h1');
    final p = await fs.collection('nogmProgress').doc('2026_c1').get();
    expect(p['starPoints'], 4);
    expect(p['pendingCoupons'], 2);
    expect(p['userClass'], 'X');
    expect(p['userGender'], 'M');
    expect((p['counters'] as Map)['hymn'], 1);
  });

  test('second record is a no-op returning false (double mark)', () async {
    final c = _child('c1');
    expect(await record(_season(), NogmEventType.hymn, _hymn, c), isTrue);
    expect(await record(_season(), NogmEventType.hymn, _hymn, c), isFalse);
    final p = await fs.collection('nogmProgress').doc('2026_c1').get();
    expect(p['starPoints'], 4);
    expect(p['pendingCoupons'], 2);
    expect((p['counters'] as Map)['hymn'], 1);
  });

  // Concurrent double-marking is guaranteed by Firestore's transaction
  // retries on the deterministic event id; fake_cloud_firestore does not
  // serialise transactions, so that case is verified against the real
  // emulator in test/firestore_rules/nogm.rules.test.js.

  test('incomplete family throws family_incomplete and writes nothing',
      () async {
    for (final c in [_child('c1', cls: ''), _child('c2', gender: 'zzz')]) {
      await expectLater(
        record(_season(), NogmEventType.hymn, _hymn, c),
        throwsA(isA<NogmException>()
            .having((e) => e.code, 'code', 'family_incomplete')),
      );
    }
    expect((await fs.collection('nogmEvents').get()).docs, isEmpty);
    expect((await fs.collection('nogmProgress').get()).docs, isEmpty);
  });

  test('eid is refused while the season flag is off, allowed when on',
      () async {
    final c = _child('c1');
    await expectLater(
      record(_season(), NogmEventType.eid, _eid, c),
      throwsA(isA<NogmException>()
          .having((e) => e.code, 'code', 'eid_disabled')),
    );
    expect((await fs.collection('nogmEvents').get()).docs, isEmpty);
    expect(await record(_season(eid: true), NogmEventType.eid, _eid, c), isTrue);
  });

  test('inactive season is refused', () async {
    final s = NogmSeason(
        id: '2026', title: 't', isActive: false, starTarget: 10);
    await expectLater(
      record(s, NogmEventType.hymn, _hymn, _child('c1')),
      throwsA(isA<NogmException>()
          .having((e) => e.code, 'code', 'season_inactive')),
    );
  });

  test('non-child is refused', () async {
    final sv = UserModel.fromMap({
      'fullName': 'S',
      'userType': 'SV',
      'userClass': 'X',
      'gender': 'M',
    }, id: 's9');
    await expectLater(
      record(_season(), NogmEventType.hymn, _hymn, sv),
      throwsA(isA<NogmException>().having((e) => e.code, 'code', 'not_child')),
    );
  });

  test('reaching the target writes the badge exactly once', () async {
    final c = _child('c1');
    final s = _season(target: 7);
    await record(s, NogmEventType.hymn, _hymn, c); // 4
    expect((await fs.collection('users').doc('c1').collection('badges').get()).docs,
        isEmpty);
    await record(s, NogmEventType.night, _night, c); // 7 → reached
    final b = await fs
        .collection('users')
        .doc('c1')
        .collection('badges')
        .doc('nogm_2026')
        .get();
    expect(b.exists, isTrue);
    expect(b['title'], 'نجم الميلاد');
    expect(b['seasonId'], '2026');
    expect(b['userClass'], 'X');
    expect(b['userId'], 'c1');
    final p = await fs.collection('nogmProgress').doc('2026_c1').get();
    expect(p['starReached'], isTrue);
    // a further event does not recreate / duplicate the badge
    await record(_season(target: 7, eid: true), NogmEventType.eid, _eid, c);
    expect(
        (await fs.collection('users').doc('c1').collection('badges').get())
            .docs
            .length,
        1);
  });

  test('undo restores totals, never below zero, badge stays', () async {
    final c = _child('c1');
    final s = _season(target: 7);
    await record(s, NogmEventType.hymn, _hymn, c);
    await record(s, NogmEventType.night, _night, c); // reached, 7 / 3
    expect(
        await repo.undoEvent(
            season: s,
            type: NogmEventType.night,
            item: _night,
            child: c,
            recordedBy: 'sv1'),
        isTrue);
    var p = await fs.collection('nogmProgress').doc('2026_c1').get();
    expect(p['starPoints'], 4);
    expect(p['pendingCoupons'], 2);
    expect((p['counters'] as Map)['night'], 0);
    expect(
        (await fs.collection('nogmEvents').doc('2026_night_n1_c1').get())
            .exists,
        isFalse);
    // badge is sticky
    expect(
        (await fs
                .collection('users')
                .doc('c1')
                .collection('badges')
                .doc('nogm_2026')
                .get())
            .exists,
        isTrue);
    expect(p['starReached'], isTrue);
    // undoing something never recorded is a no-op false
    expect(
        await repo.undoEvent(
            season: s,
            type: NogmEventType.night,
            item: _night,
            child: c,
            recordedBy: 'sv1'),
        isFalse);
    // totals clamp at zero if progress was lowered externally
    await fs.collection('nogmProgress').doc('2026_c1').update(
        {'starPoints': 1, 'pendingCoupons': 0});
    await repo.undoEvent(
        season: s,
        type: NogmEventType.hymn,
        item: _hymn,
        child: c,
        recordedBy: 'sv1');
    p = await fs.collection('nogmProgress').doc('2026_c1').get();
    expect(p['starPoints'], 0);
    expect(p['pendingCoupons'], 0);
  });

  test('watchRecordedItemIds and item streams', () async {
    final c = _child('c1');
    await record(_season(), NogmEventType.hymn, _hymn, c);
    await record(_season(), NogmEventType.night, _night, _child('c2'));
    expect(await repo.watchRecordedItemIds('2026', 'c1').first, {'h1'});

    await fs.collection('nogmHymns').doc('h1').set(_hymn.toMap());
    await fs.collection('nogmNights').doc('n1').set(_night.toMap());
    await fs.collection('nogmNights').doc('e1').set(_eid.toMap());
    expect((await repo.watchHymns('2026').first).map((e) => e.id), ['h1']);
    expect((await repo.watchNights('2026', includeEid: false).first)
        .map((e) => e.id), ['n1']);
    expect((await repo.watchNights('2026', includeEid: true).first)
        .map((e) => e.id).toSet(), {'n1', 'e1'});
  });

  test('watchActiveSeason returns first active by startsAt, null if none',
      () async {
    expect(await repo.watchActiveSeason().first, isNull);
    await fs.collection('nogmSeasons').doc('2025').set({
      ..._season().toMap(),
      'startsAt': Timestamp.fromDate(DateTime(2025, 12, 1)),
      'isActive': false,
    });
    await fs.collection('nogmSeasons').doc('2026').set({
      ..._season().toMap(),
      'startsAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    });
    expect((await repo.watchActiveSeason().first)?.id, '2026');
  });
}

// ---- admin operations (Task 7) ----
void adminTests() {
  group('admin operations', () {
    late FakeFirebaseFirestore fs;
    late NogmRepository repo;
    setUp(() {
      fs = FakeFirebaseFirestore();
      repo = NogmRepository(firestore: fs);
    });

    test('saveSeason creates/updates; watchSeasons newest first', () async {
      await repo.saveSeason(NogmSeason(
          id: '2025',
          title: 'قديم',
          isActive: false,
          starTarget: 10,
          startsAt: DateTime(2025, 12, 1)));
      await repo.saveSeason(NogmSeason(
          id: '2026',
          title: 'جديد',
          isActive: true,
          starTarget: 80,
          startsAt: DateTime(2026, 12, 1)));
      final all = await repo.watchSeasons().first;
      expect(all.map((e) => e.id), ['2026', '2025']);
      await repo.saveSeason(NogmSeason(
          id: '2026', title: 'معدل', isActive: true, starTarget: 90));
      expect((await fs.collection('nogmSeasons').doc('2026').get())['title'],
          'معدل');
    });

    test('setEidAttendance flips the switch', () async {
      await repo.saveSeason(
          NogmSeason(id: '2026', title: 't', isActive: true, starTarget: 10));
      await repo.setEidAttendance('2026', true);
      expect(
          (await fs.collection('nogmSeasons').doc('2026').get())[
              'eidAttendanceEnabled'],
          isTrue);
    });

    test('saveItem routes by kind and returns the id; deleteItem removes',
        () async {
      final h = await repo.saveItem(const NogmItem(
          id: '', seasonId: '2026', title: 'لحن', stars: 3, coupons: 1, kind: 'hymn'));
      final n = await repo.saveItem(const NogmItem(
          id: '', seasonId: '2026', title: 'سهرة', stars: 2, coupons: 1, kind: 'night'));
      final e = await repo.saveItem(const NogmItem(
          id: '', seasonId: '2026', title: 'عيد', stars: 5, coupons: 2, kind: 'eid'));
      expect((await fs.collection('nogmHymns').doc(h).get()).exists, isTrue);
      expect((await fs.collection('nogmNights').doc(n).get())['kind'], 'night');
      expect((await fs.collection('nogmNights').doc(e).get())['kind'], 'eid');
      // update keeps the id
      final h2 = await repo.saveItem(NogmItem(
          id: h, seasonId: '2026', title: 'لحن2', stars: 4, coupons: 1, kind: 'hymn'));
      expect(h2, h);
      expect((await fs.collection('nogmHymns').doc(h).get())['stars'], 4);
      await repo.deleteItem(NogmItem(
          id: h, seasonId: '2026', title: '', stars: 0, coupons: 0, kind: 'hymn'));
      expect((await fs.collection('nogmHymns').doc(h).get()).exists, isFalse);
    });
  });
}


// ---- servant queries (Task 8) ----
void servantTests() {
  group('servant queries', () {
    late FakeFirebaseFirestore fs;
    late NogmRepository repo;

    Future<void> user(String id, String type, String cls, String gender) =>
        fs.collection('users').doc(id).set({
          'fullName': 'U $id',
          'userType': type,
          'userClass': cls,
          'gender': gender,
        });

    setUp(() async {
      fs = FakeFirebaseFirestore();
      repo = NogmRepository(firestore: fs);
      await user('c1', 'CH', 'X', 'M');
      await user('c2', 'CH', 'X', 'F');
      await user('c3', 'CH', 'Y', 'M');
      await user('c4', 'CH', 'X', 'ذكر'); // legacy Arabic gender word
      await user('sv1', 'SV', 'X', 'M');
    });

    test('a family servant only sees children of their own family', () async {
      final sv = UserModel.fromMap({
        'fullName': 'S', 'userType': 'SV', 'userClass': 'X', 'gender': 'M',
      }, id: 'sv1');
      final kids = await repo.watchChildren(sv).first;
      expect(kids.map((e) => e.id).toSet(), {'c1', 'c4'});
    });

    test('a priest sees every child', () async {
      final pr = UserModel.fromMap({
        'fullName': 'P', 'userType': 'PR', 'userClass': '', 'gender': 'M',
      }, id: 'pr1');
      final kids = await repo.watchChildren(pr).first;
      expect(kids.map((e) => e.id).toSet(), {'c1', 'c2', 'c3', 'c4'});
    });

    test('watchRecordedChildIds is scoped by item and family', () async {
      final sv = UserModel.fromMap({
        'fullName': 'S', 'userType': 'SV', 'userClass': 'X', 'gender': 'M',
      }, id: 'sv1');
      final season = NogmSeason(id: '2026', title: 't', isActive: true, starTarget: 10);
      const item = NogmItem(id: 'h1', seasonId: '2026', title: 'لحن',
          stars: 1, coupons: 1, kind: 'hymn');
      const other = NogmItem(id: 'h2', seasonId: '2026', title: 'لحن 2',
          stars: 1, coupons: 1, kind: 'hymn');
      final c1 = UserModel.fromMap({'fullName': 'a', 'userType': 'CH',
          'userClass': 'X', 'gender': 'M'}, id: 'c1');
      final c3 = UserModel.fromMap({'fullName': 'b', 'userType': 'CH',
          'userClass': 'Y', 'gender': 'M'}, id: 'c3');
      await repo.recordEvent(season: season, type: NogmEventType.hymn,
          item: item, child: c1, recordedBy: 'sv1');
      await repo.recordEvent(season: season, type: NogmEventType.hymn,
          item: other, child: c1, recordedBy: 'sv1');
      await repo.recordEvent(season: season, type: NogmEventType.hymn,
          item: item, child: c3, recordedBy: 'sv1');
      expect(await repo.watchRecordedChildIds('2026', 'h1', scope: FamilyScope.ofUser(sv)).first,
          {'c1'});
      expect(await repo.watchRecordedChildIds('2026', 'h1').first, {'c1', 'c3'});
    });
  });
}
