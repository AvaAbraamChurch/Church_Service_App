import 'package:church/core/constants/strings.dart' as s;
import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/family_option.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/utils/attendance_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:church/modules/Statistics/absent_children_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 11, 28, 15);
const fx = FamilyScope(userClass: 'X', userGender: 'M');
const fy = FamilyScope(userClass: 'Y', userGender: 'M');

UserModel user(String id, String type, {String cls = 'X', String? phone}) =>
    UserModel.fromMap({
      'fullName': id,
      'userType': type,
      'userClass': cls,
      'gender': 'M',
      if (phone != null) 'phoneNumber': phone,
    }, id: id);

AttendanceModel att(String uid, DateTime d) => AttendanceModel(
      id: '$uid-$d',
      userId: uid,
      userName: uid,
      userType: UserType.child,
      date: d,
      status: AttendanceStatus.present,
      attendanceType: s.sunday,
      createdAt: d,
    );

class FakeSource implements AbsenceSource {
  final List<FamilyOption> families;
  final Map<FamilyScope, List<UserModel>> kids;
  final Map<FamilyScope, List<AttendanceModel>> records;
  final List<FamilyScope> loaded = [];
  FakeSource(this.families, this.kids, this.records);

  @override
  Future<List<FamilyOption>> familiesFor(UserModel viewer) async => families;
  @override
  Future<List<UserModel>> children(FamilyScope f) async => kids[f] ?? const [];
  @override
  Future<List<AttendanceModel>> attendance(
      FamilyScope f, DateTime from, DateTime to) async {
    loaded.add(f);
    return records[f] ?? const [];
  }
}

Future<void> open(WidgetTester t, UserModel viewer, AbsenceSource src,
    {FamilyScope? initial}) async {
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: AbsentChildrenBody(
        viewer: viewer,
        source: src,
        now: () => today,
        initialFamily: initial,
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('lists absent kids by level with last attendance', (t) async {
    final src = FakeSource([const FamilyOption(fx)], {
      fx: [
        user('حاضر', 'CH'),
        user('مينا', 'CH', phone: '0100'),
        user('مارك', 'CH'),
      ],
    }, {
      fx: [
        att('حاضر', DateTime(2026, 11, 27)),
        att('مينا', DateTime(2026, 11, 13)),
      ],
    });
    await open(t, user('sv', 'SV'), src);

    expect(find.text('٣ أسابيع وأكتر'), findsOneWidget);
    expect(find.text('أسبوعين'), findsOneWidget);
    expect(find.text('مارك'), findsOneWidget);
    expect(find.text('مفيش حضور مسجّل'), findsOneWidget);
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text('آخر حضور: 13/11'), findsOneWidget);
    expect(find.text('غايب من 15 يوم'), findsOneWidget);
    expect(find.text('حاضر'), findsNothing);
    // Call button only where a phone exists.
    expect(find.byKey(const Key('absent-call-مينا')), findsOneWidget);
    expect(find.byKey(const Key('absent-call-مارك')), findsNothing);
    // One family → no picker.
    expect(find.byKey(const Key('absent-family-picker')), findsNothing);
  });

  testWidgets('empty family shows the all-good message', (t) async {
    final src = FakeSource([const FamilyOption(fx)], {
      fx: [user('حاضر', 'CH')],
    }, {
      fx: [att('حاضر', DateTime(2026, 11, 27))],
    });
    await open(t, user('sv', 'SV'), src);
    expect(find.text('مفيش غياب طويل في الأسرة دي 🎉'), findsOneWidget);
  });

  testWidgets('several families → picker switches family', (t) async {
    final src = FakeSource(
      [const FamilyOption(fx), const FamilyOption(fy)],
      {
        fx: [user('a', 'CH'), user('حاضر', 'CH')],
        fy: [user('b', 'CH', cls: 'Y'), user('حاضر٢', 'CH', cls: 'Y')],
      },
      {
        fx: [att('حاضر', DateTime(2026, 11, 27))],
        fy: [att('حاضر٢', DateTime(2026, 11, 27))],
      },
    );
    await open(t, user('pr', 'PR'), src);
    expect(find.byKey(const Key('absent-family-picker')), findsOneWidget);
    expect(find.text('a'), findsOneWidget);

    await t.tap(find.byKey(const Key('absent-family-picker')));
    await t.pumpAndSettle();
    await t.tap(find.text('Y — بنين').last);
    await t.pumpAndSettle();
    expect(find.text('b'), findsOneWidget);
    expect(find.text('a'), findsNothing);
    expect(src.loaded, [fx, fy]);
  });

  testWidgets('no families → message', (t) async {
    await open(t, user('sv', 'SV'), FakeSource(const [], const {}, const {}));
    expect(find.text('تعذر تحديد أسرتك'), findsOneWidget);
  });

  testWidgets('opens on the family named by the notification', (t) async {
    final src = FakeSource(
      [const FamilyOption(fx), const FamilyOption(fy)],
      {
        fx: [user('a', 'CH'), user('حاضر', 'CH')],
        fy: [user('b', 'CH', cls: 'Y'), user('حاضر٢', 'CH', cls: 'Y')],
      },
      {
        fx: [att('حاضر', DateTime(2026, 11, 27))],
        fy: [att('حاضر٢', DateTime(2026, 11, 27))],
      },
    );
    await open(t, user('pr', 'PR'), src, initial: fy);
    expect(find.text('b'), findsOneWidget);
    expect(find.text('a'), findsNothing);
    expect(src.loaded, [fy]);
  });

  testWidgets('unknown family from the notification falls back to first', (t) async {
    final src = FakeSource([const FamilyOption(fx)], {
      fx: [user('a', 'CH'), user('حاضر', 'CH')],
    }, {
      fx: [att('حاضر', DateTime(2026, 11, 27))],
    });
    await open(t, user('sv', 'SV'), src,
        initial: const FamilyScope(userClass: 'Z', userGender: 'M'));
    expect(find.text('a'), findsOneWidget);
  });
}
