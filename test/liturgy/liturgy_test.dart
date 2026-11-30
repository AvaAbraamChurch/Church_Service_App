import 'package:church/core/models/liturgy_note.dart';
import 'package:church/core/repositories/liturgy_notes_repository.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/service_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Home/Liturgy/liturgy_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _user(String id, UserType t) => UserModel(
  id: id,
  shortId: id,
  fullName: 'أبونا $id',
  username: id,
  email: '$id@x',
  userType: t,
  gender: Gender.male,
  userClass: 'أولى',
  serviceType: ServiceType.primaryBoys,
);

Widget _app(Widget w) => MaterialApp(
  home: Directionality(textDirection: TextDirection.rtl, child: w),
);

void main() {
  late FakeFirebaseFirestore db;
  late LiturgyNotesRepository repo;
  setUp(() {
    db = FakeFirebaseFirestore();
    repo = LiturgyNotesRepository(firestore: db);
  });

  test(
    'a servant writes a note as himself; rules-required fields are set',
    () async {
      final sv = _user('sv', UserType.servant);
      await repo.save(
        author: sv,
        title: '  الشورية  ',
        body: 'الشورية بتطلع البخور…',
        section: LiturgyNote.sections[0],
      );
      final d = (await db.collection('liturgyNotes').get()).docs.single.data();
      expect(d['title'], 'الشورية');
      expect(d['createdBy'], 'sv');
      expect(d['authorName'], 'أبونا sv');
      expect(d['tag'], LiturgyNote.sections[0]);
    },
  );

  test('editing keeps the original author', () async {
    final a = _user('a', UserType.servant), b = _user('b', UserType.servant);
    await repo.save(author: a, title: 't', body: 'b', section: 'عام');
    final id = (await db.collection('liturgyNotes').get()).docs.single.id;
    await repo.save(author: b, id: id, title: 't2', body: 'b2', section: 'عام');
    final d = (await db.collection('liturgyNotes').doc(id).get()).data()!;
    expect(d['createdBy'], 'a');
    expect(d['title'], 't2');
  });

  test('notes come grouped in the order of the liturgy', () async {
    final sv = _user('sv', UserType.servant);
    await repo.save(
      author: sv,
      title: 'التناول',
      body: 'x',
      section: LiturgyNote.sections[3],
    );
    await repo.save(
      author: sv,
      title: 'البخور',
      body: 'x',
      section: LiturgyNote.sections[0],
    );
    final notes = await repo.watchAll().first;
    final groups = groupLiturgyNotes(notes);
    expect(groups.keys.toList(), [
      LiturgyNote.sections[0],
      LiturgyNote.sections[3],
    ]);
  });

  testWidgets('a child reads, cannot write', (t) async {
    await repo.save(
      author: _user('sv', UserType.servant),
      title: 'رشم الصليب',
      body: 'بنرشم الصليب علشان…',
      section: 'عام',
    );
    await t.pumpWidget(
      _app(LiturgyScreen(user: _user('c', UserType.child), repository: repo)),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('liturgy-add')), findsNothing);
    await t.tap(find.text('رشم الصليب'));
    await t.pumpAndSettle();
    expect(find.text('بنرشم الصليب علشان…'), findsOneWidget);
    expect(find.byKey(const Key('liturgy-edit')), findsNothing);
  });

  testWidgets('a servant adds a note from the screen', (t) async {
    await t.pumpWidget(
      _app(
        LiturgyScreen(user: _user('sv', UserType.servant), repository: repo),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('لسه مفيش شروحات'), findsOneWidget);
    await t.tap(find.byKey(const Key('liturgy-add')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('liturgy-title')), 'الحمل');
    await t.enterText(find.byKey(const Key('liturgy-body')), 'اختيار القربانة');
    await t.tap(find.byKey(const Key('liturgy-save')));
    await t.pumpAndSettle();
    expect(find.text('الحمل'), findsOneWidget);
    expect(
      (await db.collection('liturgyNotes').get()).docs.single['createdBy'],
      'sv',
    );
  });

  testWidgets('saving needs a title and a body', (t) async {
    await t.pumpWidget(
      _app(
        LiturgyScreen(user: _user('sv', UserType.servant), repository: repo),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liturgy-add')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('liturgy-save')));
    await t.pumpAndSettle();
    expect(find.text('اكتب العنوان'), findsOneWidget);
    expect((await db.collection('liturgyNotes').get()).docs, isEmpty);
  });
}
