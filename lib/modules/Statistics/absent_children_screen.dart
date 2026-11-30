import 'package:church/core/models/attendance/attendance_model.dart';
import 'package:church/core/models/family_option.dart';
import 'package:church/core/models/family_scope.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/attendance_repository.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/statistics/absence_calculator.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/utils/gender_enum.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the «الغايبين» screen reads its data (fakeable in tests).
abstract class AbsenceSource {
  /// Families [viewer] may look at (same rule as the statistics screen).
  Future<List<FamilyOption>> familiesFor(UserModel viewer);
  Future<List<UserModel>> children(FamilyScope family);
  Future<List<AttendanceModel>> attendance(
    FamilyScope family,
    DateTime from,
    DateTime toExclusive,
  );
}

class FirestoreAbsenceSource implements AbsenceSource {
  final UsersRepository _users;
  final AttendanceRepository _attendance;

  FirestoreAbsenceSource({FirebaseFirestore? firestore})
    : _users = UsersRepository(firestore: firestore),
      _attendance = AttendanceRepository(firestore: firestore);

  @override
  Future<List<FamilyOption>> familiesFor(UserModel viewer) async {
    final List<UserModel> kids;
    if (viewer.userType == UserType.servant && !viewer.isAdmin) {
      kids = const [];
    } else if (viewer.userType == UserType.priest || viewer.isAdmin) {
      kids = await _users.getUsersByMultipleTypesForPriest(['CH']).first;
    } else {
      kids = await _users.getUsersByMultipleTypesAndGender([
        'CH',
      ], viewer.gender.code).first;
    }
    return familyOptionsFor(viewer, kids);
  }

  @override
  Future<List<UserModel>> children(FamilyScope family) async {
    try {
      return await _users.fetchUsersByMultipleTypes(family.userClass, [
        'CH',
      ], family.userGender);
    } catch (_) {
      return _users.fetchUsersByMultipleTypes(
        family.userClass,
        ['CH'],
        family.userGender,
        source: Source.serverAndCache,
      );
    }
  }

  @override
  Future<List<AttendanceModel>> attendance(
    FamilyScope family,
    DateTime from,
    DateTime toExclusive,
  ) => _attendance.getFamilyAttendance(family, from, toExclusive);
}

/// «الغايبين»: the family's children who haven't attended for 2 / 3+ weeks
/// (same rule as the weekly absence alert).
class AbsentChildrenScreen extends StatelessWidget {
  final UserModel viewer;
  final AbsenceSource? source;

  /// Family to open on (e.g. from a tapped absence alert); falls back to the
  /// viewer's first family when it isn't one of theirs.
  final FamilyScope? initialFamily;

  const AbsentChildrenScreen({
    super.key,
    required this.viewer,
    this.source,
    this.initialFamily,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StitchScaffold(
        appBar: const StitchPageHeader(
          title: 'الغايبين',
          icon: Icons.person_off_rounded,
        ),
        body: AbsentChildrenBody(
          viewer: viewer,
          source: source,
          initialFamily: initialFamily,
        ),
      ),
    );
  }
}

/// Body of [AbsentChildrenScreen] (kept apart so it can be tested without
/// ThemedScaffold, which needs Firebase Remote Config).
class AbsentChildrenBody extends StatefulWidget {
  final UserModel viewer;
  final AbsenceSource? source;
  final DateTime Function()? now;
  final FamilyScope? initialFamily;

  const AbsentChildrenBody({
    super.key,
    required this.viewer,
    this.source,
    this.now,
    this.initialFamily,
  });

  @override
  State<AbsentChildrenBody> createState() => _AbsentChildrenBodyState();
}

class _AbsentChildrenBodyState extends State<AbsentChildrenBody> {
  late final AbsenceSource _source =
      widget.source ?? FirestoreAbsenceSource();
  List<FamilyOption> _families = const [];
  FamilyOption? _selected;
  List<ChildAbsence>? _absent;
  bool _loading = true;
  String? _error;
  int _seq = 0;

  DateTime get _today => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _loadFamilies();
  }

  Future<void> _loadFamilies() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final families = await _source.familiesFor(widget.viewer);
      if (!mounted) return;
      if (families.isEmpty) {
        setState(() {
          _families = const [];
          _loading = false;
          _error = 'تعذر تحديد أسرتك';
        });
        return;
      }
      setState(() => _families = families);
      final wanted = widget.initialFamily;
      await _select(
        families.firstWhere(
          (f) => f.scope == wanted,
          orElse: () => families.first,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل البيانات';
      });
    }
  }

  Future<void> _select(FamilyOption f) async {
    final seq = ++_seq;
    setState(() {
      _selected = f;
      _loading = true;
      _error = null;
    });
    try {
      final today = _today;
      final day = DateTime(today.year, today.month, today.day);
      final results = await Future.wait<Object>([
        _source.children(f.scope),
        _source.attendance(
          f.scope,
          day.subtract(const Duration(days: kAbsenceLookbackDays)),
          day.add(const Duration(days: 1)),
        ),
      ]);
      if (!mounted || seq != _seq) return;
      setState(() {
        _absent = absencesFor(
          results[0] as List<UserModel>,
          results[1] as List<AttendanceModel>,
          today,
        );
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = 'تعذر تحميل البيانات';
      });
    }
  }

  Future<void> _refresh() async {
    final f = _selected;
    if (f == null) {
      await _loadFamilies();
    } else {
      await _select(f);
    }
  }

  Future<void> _call(UserModel c) async {
    final phone = c.phoneNumber?.trim();
    if (phone == null || phone.isEmpty) return;
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر فتح الاتصال')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: RefreshIndicator(onRefresh: _refresh, child: _body()),
    );
  }

  Widget _message(String text, {bool retry = false}) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      if (_families.length > 1) _familyPicker(),
      const SizedBox(height: 40),
      Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textOnDark, fontSize: 15),
        ),
      ),
      if (retry)
        Center(
          child: TextButton.icon(
            onPressed: () {
              _refresh();
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة المحاولة'),
          ),
        ),
    ],
  );

  Widget _body() {
    if (_loading && _absent == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _message(_error!, retry: _error != 'تعذر تحديد أسرتك');
    }
    final absent = _absent ?? const <ChildAbsence>[];
    final three = absent.where((c) => c.level == AbsenceLevel.three).toList();
    final two = absent.where((c) => c.level == AbsenceLevel.two).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_families.length > 1) _familyPicker(),
        const Padding(
          padding: EdgeInsets.only(top: 8, bottom: 4, right: 4),
          child: Text(
            'مين بقاله أسبوعين أو أكتر مش بيحضر أي خدمة',
            style: TextStyle(color: AppColors.textOnDark, fontSize: 13),
          ),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (absent.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(
              child: Text(
                'مفيش غياب طويل في الأسرة دي 🎉',
                style: TextStyle(color: AppColors.textOnDark, fontSize: 15),
              ),
            ),
          )
        else ...[
          if (three.isNotEmpty) ..._group('٣ أسابيع وأكتر', three),
          if (two.isNotEmpty) ..._group('أسبوعين', two),
        ],
      ],
    );
  }

  List<Widget> _group(String title, List<ChildAbsence> items) => [
    Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8, right: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: AppColors.textOnDark,
          fontFamily: 'Alexandria',
        ),
      ),
    ),
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(children: [for (final a in items) _row(a)]),
    ),
  ];

  Widget _row(ChildAbsence a) {
    final c = a.child;
    final last = a.lastAttended;
    final hasPhone = (c.phoneNumber ?? '').trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.fullName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  last == null
                      ? 'مفيش حضور مسجّل'
                      : 'آخر حضور: ${last.day}/${last.month}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.white,
                  ),
                ),
                if (last != null)
                  Text(
                    'غايب من ${a.days} يوم',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          if (hasPhone)
            TextButton.icon(
              key: Key('absent-call-${c.id}'),
              onPressed: () => _call(c),
              icon: const Icon(Icons.phone_rounded, size: 18),
              label: const Text('اتصال'),
            ),
        ],
      ),
    );
  }

  Widget _familyPicker() {
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: DropdownButton<FamilyOption>(
        key: const Key('absent-family-picker'),
        isExpanded: true,
        underline: const SizedBox.shrink(),
        dropdownColor: Stitch.ground,
        iconEnabledColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontFamily: 'Alexandria'),
        value: _selected,
        items: [
          for (final f in _families)
            DropdownMenuItem(value: f, child: Text(f.label)),
        ],
        onChanged: (f) {
          if (f != null && f != _selected) _select(f);
        },
      ),
    );
  }
}
