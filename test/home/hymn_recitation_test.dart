import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/hymn_recitation.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/hymn_recitation_repository.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _child(String id, {String cls = 'X', String g = 'M'}) =>
    UserModel.fromMap({
      'fullName': 'طفل $id',
      'userType': 'CH',
      'userClass': cls,
      'gender': g,
    }, id: id);

const _hymn = HymnModel(
  id: 'h1',
  title: 'Khen efran',
  arabicTitle: 'خين أفران',
  copticTitle: '',
);

void main() {
  late FakeFirebaseFirestore fs;
  late HymnRecitationRepository repo;
  setUp(() {
    fs = FakeFirebaseFirestore();
    repo = HymnRecitationRepository(firestore: fs);
  });

  test('submit stamps the family and lands as pending', () async {
    await repo.submit(
      child: _child('c1'),
      hymn: _hymn,
      audioUrl: 'https://a/1.m4a',
      durationSec: 42,
    );
    final d = (await fs.collection('hymnRecitations').doc('h1_c1').get())
        .data()!;
    expect(d['status'], 'pending');
    expect(d['userClass'], 'X');
    expect(d['userGender'], 'M');
    expect(d['hymnTitle'], 'خين أفران');
    final mine = await repo.watchMine('c1').first;
    expect(mine['h1']!.isPending, isTrue);
  });

  test('pending list is scoped to the servant family', () async {
    await repo.submit(
      child: _child('c1'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 1,
    );
    await repo.submit(
      child: _child('c2', cls: 'Y'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 1,
    );
    final x = await repo
        .watchPending(
          scope: const FamilyScope(userClass: 'X', userGender: 'M'),
        )
        .first;
    expect(x.map((r) => r.childId), ['c1']);
    expect((await repo.watchPending().first).length, 2);
  });

  test(
    'approve removes from pending; re-submit after approval is refused',
    () async {
      await repo.submit(
        child: _child('c1'),
        hymn: _hymn,
        audioUrl: 'u',
        durationSec: 1,
      );
      await repo.review(
        recitationId: 'h1_c1',
        approve: true,
        reviewerId: 'sv1',
      );
      expect(await repo.watchPending().first, isEmpty);
      expect((await repo.watchMine('c1').first)['h1']!.isApproved, isTrue);
      expect(
        () => repo.submit(
          child: _child('c1'),
          hymn: _hymn,
          audioUrl: 'u2',
          durationSec: 1,
        ),
        throwsA(isA<HymnRecitationException>()),
      );
    },
  );

  test('needs-work keeps the note and allows a new try', () async {
    await repo.submit(
      child: _child('c1'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 1,
    );
    await repo.review(
      recitationId: 'h1_c1',
      approve: false,
      reviewerId: 'sv1',
      note: ' ركّز على الهزات ',
    );
    final r = (await repo.watchMine('c1').first)['h1']!;
    expect(r.needsRetry, isTrue);
    expect(r.servantNote, 'ركّز على الهزات');
    await repo.submit(
      child: _child('c1'),
      hymn: _hymn,
      audioUrl: 'u3',
      durationSec: 2,
    );
    expect((await repo.watchMine('c1').first)['h1']!.isPending, isTrue);
  });

  test('incomplete family is refused', () async {
    expect(
      () => repo.submit(
        child: _child('c9', cls: ''),
        hymn: _hymn,
        audioUrl: 'u',
        durationSec: 1,
      ),
      throwsA(isA<HymnRecitationException>()),
    );
  });
}
