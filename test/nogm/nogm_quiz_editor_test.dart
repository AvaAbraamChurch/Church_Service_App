import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_quiz_repository.dart';
import 'package:church/core/services/nogm_notifier.dart';
import 'package:church/modules/Home/Nogm/nogm_quiz_editor_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'saving creates the quiz, keeps answers in the key, pops the id',
    (t) async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('users').doc('c1').set({
        'userType': 'CH',
        'userClass': 'X',
      });
      final sent = <String>[];
      t.view.physicalSize = const Size(900, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final host = UserModel.fromMap({
        'fullName': 'H',
        'userType': 'PR',
        'userClass': '',
        'gender': 'M',
      }, id: 'pr1');
      final season = NogmSeason(
        id: '2026',
        title: 't',
        isActive: true,
        starTarget: 50,
      );
      String? popped;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => TextButton(
              onPressed: () async => popped = await Navigator.push<String>(
                ctx,
                MaterialPageRoute(
                  builder: (_) => NogmQuizEditorScreen(
                    host: host,
                    season: season,
                    repository: NogmQuizRepository(firestore: fs),
                    notifier: NogmNotifier(
                      firestore: fs,
                      sender:
                          ({
                            required userId,
                            required title,
                            required body,
                            required data,
                            required type,
                            fcmTokens,
                          }) async => sent.add('$userId|$title|$body'),
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await t.tap(find.text('open'));
      await t.pumpAndSettle();

      // saving an empty form is refused
      await t.tap(find.byKey(const Key('nogm-quiz-save')));
      await t.pump();
      expect((await fs.collection('nogmQuizzes').get()).docs, isEmpty);

      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), 'مسابقة الأسبوع');
      await t.enterText(fields.at(7), 'مين ولد في بيت لحم؟');
      await t.enterText(fields.at(8), 'المسيح');
      await t.enterText(fields.at(9), 'موسى');
      await t.tap(find.byKey(const Key('nogm-correct-0-0')));
      await t.pump();
      await t.tap(find.byKey(const Key('nogm-quiz-save')));
      await t.pumpAndSettle();

      final docs = (await fs.collection('nogmQuizzes').get()).docs;
      expect(docs.length, 1);
      expect(popped, docs.first.id);
      expect(docs.first['title'], 'مسابقة الأسبوع');
      expect(docs.first['seasonId'], '2026');
      expect(docs.first.data().containsKey('answers'), isFalse);
      final key = await fs
          .collection('nogmQuizzes')
          .doc(docs.first.id)
          .collection('private')
          .doc('key')
          .get();
      expect(key['answers'], ['0']);
      expect(sent, hasLength(1));
      expect(sent.single, contains('c1|'));
      expect(sent.single, contains('مسابقة الأسبوع'));
    },
  );
}
