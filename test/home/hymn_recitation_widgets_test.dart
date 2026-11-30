import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/hymn_recitation_repository.dart';
import 'package:church/modules/Home/Hymns/hymn_recitation_widgets.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRecorder implements RecitationRecorder {
  bool allowed = true;
  bool started = false;
  @override
  Future<bool> hasPermission() async => allowed;
  @override
  Future<void> start() async => started = true;
  @override
  Future<String?> stop() async => '/tmp/r.m4a';
  @override
  Future<void> cancel() async {}
  @override
  void dispose() {}
}

UserModel _u(String id, String type, {String cls = 'X'}) => UserModel.fromMap({
  'fullName': 'اسم $id',
  'userType': type,
  'userClass': cls,
  'gender': 'M',
}, id: id);

const _hymn = HymnModel(
  id: 'h1',
  title: 't',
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

  Widget wrap(Widget w) => MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: ListView(children: [w])),
    ),
  );

  testWidgets('child records, stops, sends → pending', (t) async {
    final rec = _FakeRecorder();
    String? uploadedFor;
    await t.pumpWidget(
      wrap(
        HymnRecitationCard(
          child: _u('c1', 'CH'),
          hymn: _hymn,
          repository: repo,
          recorder: rec,
          upload: (path, child) async {
            uploadedFor = child;
            return 'https://cdn/x.m4a';
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hymn-record-start')));
    await t.pump();
    expect(rec.started, isTrue);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('00:03'), findsOneWidget);
    await t.tap(find.byKey(const Key('hymn-record-stop')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hymn-record-send')));
    await t.pumpAndSettle();
    expect(uploadedFor, 'c1');
    final d = (await fs.collection('hymnRecitations').doc('h1_c1').get())
        .data()!;
    expect(d['status'], 'pending');
    expect(d['audioUrl'], 'https://cdn/x.m4a');
    expect(d['durationSec'], 3);
    expect(find.text('في انتظار الخادم'), findsOneWidget);
  });

  testWidgets('no microphone permission → nothing starts', (t) async {
    final rec = _FakeRecorder()..allowed = false;
    await t.pumpWidget(
      wrap(
        HymnRecitationCard(
          child: _u('c1', 'CH'),
          hymn: _hymn,
          repository: repo,
          recorder: rec,
          upload: (_, __) async => 'u',
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hymn-record-start')));
    await t.pumpAndSettle();
    expect(rec.started, isFalse);
    expect(find.text('محتاجين إذن الميكروفون عشان تسجّل'), findsOneWidget);
  });

  testWidgets('approved hymn shows the badge and no record button', (t) async {
    await repo.submit(
      child: _u('c1', 'CH'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 5,
    );
    await repo.review(recitationId: 'h1_c1', approve: true, reviewerId: 'sv1');
    await t.pumpWidget(
      wrap(
        HymnRecitationCard(
          child: _u('c1', 'CH'),
          hymn: _hymn,
          repository: repo,
          recorder: _FakeRecorder(),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('برافو! اللحن ده اتعتمد ✓'), findsOneWidget);
    expect(find.byKey(const Key('hymn-record-start')), findsNothing);
  });

  testWidgets('servant approves one and asks another to retry with a note', (
    t,
  ) async {
    await repo.submit(
      child: _u('c1', 'CH'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 65,
    );
    await repo.submit(
      child: _u('c2', 'CH'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 5,
    );
    await repo.submit(
      child: _u('c3', 'CH', cls: 'Y'),
      hymn: _hymn,
      audioUrl: 'u',
      durationSec: 5,
    );
    await t.pumpWidget(
      MaterialApp(
        home: HymnRecitationsReviewScreen(
          reviewer: _u('sv1', 'SV'),
          repository: repo,
          playAudio: false,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('recitation-h1_c3')), findsNothing);
    expect(find.text('لحن خين أفران • 1:05'), findsOneWidget);
    await t.tap(find.byKey(const Key('recitation-approve-h1_c1')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('recitation-retry-h1_c2')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('recitation-note')), 'الهزات');
    await t.tap(find.byKey(const Key('recitation-note-send')));
    await t.pumpAndSettle();
    final c1 = (await fs.collection('hymnRecitations').doc('h1_c1').get())
        .data()!;
    final c2 = (await fs.collection('hymnRecitations').doc('h1_c2').get())
        .data()!;
    expect(c1['status'], 'approved');
    expect(c1['reviewedBy'], 'sv1');
    expect(c2['status'], 'needsWork');
    expect(c2['servantNote'], 'الهزات');
    expect(find.text('مفيش تسميعات مستنية مراجعة 👌'), findsOneWidget);
    await t.tap(find.byKey(const Key('recitation-tab-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('recitation-done-h1_c1')), findsOneWidget);
    expect(find.byKey(const Key('recitation-done-h1_c2')), findsOneWidget);
    expect(find.byKey(const Key('recitation-done-h1_c3')), findsNothing);
  });
}
