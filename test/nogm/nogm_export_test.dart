import 'dart:convert';
import 'dart:typed_data';

import 'package:church/core/models/nogm/nogm_export.dart';
import 'package:church/core/models/nogm/nogm_leaderboard.dart';
import 'package:church/core/models/nogm/nogm_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/nogm_repository.dart';
import 'package:church/modules/Home/Nogm/nogm_leaderboard_screen.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

UserModel _child(String id, String name) => UserModel.fromMap({
  'fullName': name,
  'userType': 'CH',
  'userClass': 'X',
  'gender': 'M',
}, id: id);

const _season = NogmSeason(
  id: '2026',
  title: 'كيهك',
  isActive: true,
  starTarget: 100,
);

void main() {
  test('csvCell quotes commas/quotes and defuses formulas', () {
    expect(csvCell('a,b'), '"a,b"');
    expect(csvCell('say "hi"'), '"say ""hi"""');
    expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
    expect(csvCell(null), '');
  });

  test('buildSeasonCsv: BOM, header and one line per child', () {
    final kids = [_child('a', 'مينا'), _child('b', 'مارك, الصغير')];
    final progress = {
      'a': const NogmProgress(
        id: '2026_a',
        seasonId: '2026',
        userId: 'a',
        starPoints: 100,
        starReached: true,
        pendingCoupons: 25,
      ),
    };
    final csv = buildSeasonCsv(_season, rankChildren(kids, progress), progress);
    final lines = csv.trim().split('\n');
    expect(csv.startsWith('﻿'), isTrue);
    expect(lines.length, 3);
    expect(lines[1], '1,مينا,X,100,نعم,25,لا');
    expect(lines[2], '2,"مارك, الصغير",X,0,لا,0,لا');
  });

  testWidgets('the export button hands the CSV bytes to the exporter', (
    t,
  ) async {
    final fs = FakeFirebaseFirestore();
    await fs.collection('users').doc('c1').set({
      'fullName': 'مينا',
      'userType': 'CH',
      'userClass': 'X',
      'gender': 'M',
    });
    String? name;
    Uint8List? bytes;
    await t.pumpWidget(
      MaterialApp(
        home: NogmLeaderboardScreen(
          user: UserModel.fromMap({
            'fullName': 'أب',
            'userType': 'PR',
          }, id: 'pr1'),
          season: _season,
          repository: NogmRepository(firestore: fs),
          exporter: (n, b) async {
            name = n;
            bytes = b;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('nogm-export')));
    await t.pumpAndSettle();
    expect(name, endsWith('.csv'));
    expect(utf8.decode(bytes!), contains('مينا'));
  });
}
