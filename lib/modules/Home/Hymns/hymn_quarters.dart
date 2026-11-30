import 'package:flutter/material.dart';

import '../stitch_widgets.dart';
import 'hymn_reader_view.dart' show hymnVerses, kCopticFont;

// «الأرباع»: a hymn's lyrics are stored as one text per script with a blank
// line between quarters (see hymnVerses). The editor works quarter by quarter
// so the Coptic, Arabized and Arabic of each quarter always line up.

const _ordinals = [
  'الأول',
  'الثاني',
  'الثالث',
  'الرابع',
  'الخامس',
  'السادس',
  'السابع',
  'الثامن',
  'التاسع',
  'العاشر',
  'الحادي عشر',
  'الثاني عشر',
  'الثالث عشر',
  'الرابع عشر',
  'الخامس عشر',
  'السادس عشر',
  'السابع عشر',
  'الثامن عشر',
  'التاسع عشر',
  'العشرون',
];

/// «الربع الأول», «الربع الثاني», … (0-based [i]).
String quarterLabel(int i) =>
    'الربع ${i < _ordinals.length ? _ordinals[i] : '${i + 1}'}';

class HymnQuarter {
  final String coptic;
  final String arabized;
  final String arabic;
  const HymnQuarter({this.coptic = '', this.arabized = '', this.arabic = ''});

  List<String> get texts => [coptic, arabized, arabic];
  bool get isEmpty => texts.every((t) => t.trim().isEmpty);
}

/// Lines up the stored texts quarter by quarter.
List<HymnQuarter> splitQuarters({
  String? coptic,
  String? arabized,
  String? arabic,
}) {
  final c = hymnVerses(coptic),
      z = hymnVerses(arabized),
      a = hymnVerses(arabic);
  final n = [c.length, z.length, a.length].reduce((x, y) => x > y ? x : y);
  String at(List<String> l, int i) => i < l.length ? l[i] : '';
  return [
    for (var i = 0; i < n; i++)
      HymnQuarter(coptic: at(c, i), arabized: at(z, i), arabic: at(a, i)),
  ];
}

String _clean(String t) => t.trim().replaceAll(RegExp(r'\n\s*\n'), '\n');

String? _join(Iterable<String> parts) {
  final kept = parts.map(_clean).where((t) => t.isNotEmpty).toList();
  return kept.isEmpty ? null : kept.join('\n\n');
}

/// Back to one text per script (null when a script is unused).
({String? coptic, String? arabized, String? arabic}) joinQuarters(
  List<HymnQuarter> quarters,
) {
  final q = quarters.where((x) => !x.isEmpty).toList();
  return (
    coptic: _join(q.map((x) => x.coptic)),
    arabized: _join(q.map((x) => x.arabized)),
    arabic: _join(q.map((x) => x.arabic)),
  );
}

/// Quarters missing a script that other quarters use (they won't line up).
List<int> quarterMismatch(List<HymnQuarter> quarters) {
  final used = [
    for (var s = 0; s < 3; s++)
      quarters.any((q) => q.texts[s].trim().isNotEmpty),
  ];
  return [
    for (final (i, q) in quarters.indexed)
      if (!q.isEmpty &&
          [
            for (var s = 0; s < 3; s++) used[s] && q.texts[s].trim().isEmpty,
          ].any((x) => x))
        i,
  ];
}

/// Splits one quarter into quarters of [lines] lines each (per script).
List<HymnQuarter> splitEvery(HymnQuarter q, int lines) {
  List<String> chunks(String t) {
    final l = t
        .split('\n')
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    return [
      for (var i = 0; i < l.length; i += lines)
        l.sublist(i, (i + lines).clamp(0, l.length)).join('\n'),
    ];
  }

  final c = chunks(q.coptic), z = chunks(q.arabized), a = chunks(q.arabic);
  final n = [c.length, z.length, a.length].reduce((x, y) => x > y ? x : y);
  String at(List<String> l, int i) => i < l.length ? l[i] : '';
  return [
    for (var i = 0; i < n; i++)
      HymnQuarter(coptic: at(c, i), arabized: at(z, i), arabic: at(a, i)),
  ];
}

// ------------------------------------------------------------------ editor

class _QuarterControllers {
  final coptic = TextEditingController();
  final arabized = TextEditingController();
  final arabic = TextEditingController();
  _QuarterControllers([HymnQuarter q = const HymnQuarter()]) {
    coptic.text = q.coptic;
    arabized.text = q.arabized;
    arabic.text = q.arabic;
  }
  HymnQuarter get value => HymnQuarter(
    coptic: coptic.text,
    arabized: arabized.text,
    arabic: arabic.text,
  );
  void dispose() {
    coptic.dispose();
    arabized.dispose();
    arabic.dispose();
  }
}

/// Holds the quarters being edited.
class HymnLyricsController extends ChangeNotifier {
  final List<_QuarterControllers> _q = [_QuarterControllers()];

  int get length => _q.length;
  List<HymnQuarter> get quarters => [for (final c in _q) c.value];

  void load({String? coptic, String? arabized, String? arabic}) {
    _set(splitQuarters(coptic: coptic, arabized: arabized, arabic: arabic));
  }

  void _set(List<HymnQuarter> qs) {
    for (final c in _q) {
      c.dispose();
    }
    _q
      ..clear()
      ..addAll(
        qs.isEmpty ? [_QuarterControllers()] : qs.map(_QuarterControllers.new),
      );
    notifyListeners();
  }

  /// Call after typing so warnings (missing language) refresh.
  void edited() => notifyListeners();

  void add() {
    _q.add(_QuarterControllers());
    notifyListeners();
  }

  void removeAt(int i) {
    if (_q.length == 1) {
      _set(const []);
      return;
    }
    _q.removeAt(i).dispose();
    notifyListeners();
  }

  void move(int i, int delta) {
    final j = i + delta;
    if (j < 0 || j >= _q.length) return;
    final c = _q.removeAt(i);
    _q.insert(j, c);
    notifyListeners();
  }

  /// Turns a single big quarter into quarters of [lines] lines.
  void splitAll(int lines) =>
      _set([for (final q in quarters) ...splitEvery(q, lines)]);

  ({String? coptic, String? arabized, String? arabic}) get texts =>
      joinQuarters(quarters);

  @override
  void dispose() {
    for (final c in _q) {
      c.dispose();
    }
    super.dispose();
  }
}

/// Shared dark field style for the hymn add/edit screens.
InputDecoration hymnFieldDecoration(
  String label, {
  String? hint,
  IconData? icon,
}) => InputDecoration(
  labelText: label,
  hintText: hint,
  prefixIcon: icon == null ? null : Icon(icon, color: Stitch.aqua),
  labelStyle: const TextStyle(color: Stitch.inkMuted),
  floatingLabelStyle: const TextStyle(color: Stitch.gold),
  hintStyle: const TextStyle(color: Colors.white38),
  filled: true,
  fillColor: Colors.white.withValues(alpha: 0.07),
  alignLabelWithHint: true,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Stitch.gold, width: 1.4),
  ),
);

/// Section title used by the hymn add/edit screens.
class HymnFormHeading extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? subtitle;
  const HymnFormHeading(
    this.title, {
    super.key,
    required this.icon,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12, top: 8),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Stitch.gold.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: Stitch.gold, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// «الكلمات»: one card per ربع with its Coptic, Arabized and Arabic.
class HymnLyricsEditor extends StatelessWidget {
  final HymnLyricsController controller;
  const HymnLyricsEditor({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final bad = quarterMismatch(controller.quarters).toSet();
      final single =
          controller.length == 1 &&
          controller.quarters.first.texts.any((t) => t.split('\n').length > 4);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (single) _splitHint(context),
          for (var i = 0; i < controller.length; i++) ...[
            _card(context, i, bad.contains(i)),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            key: const Key('hymn-quarter-add'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Stitch.gold,
              side: BorderSide(color: Stitch.gold.withValues(alpha: 0.7)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: controller.add,
            icon: const Icon(Icons.add_rounded),
            label: Text('إضافة ${quarterLabel(controller.length)}'),
          ),
        ],
      );
    },
  );

  Widget _splitHint(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: StitchCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'الكلمات كلها في ربع واحد. قسّمها تلقائي:',
            style: TextStyle(color: Colors.white),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final n in [1, 2, 4])
                ActionChip(
                  key: Key('hymn-split-$n'),
                  backgroundColor: Stitch.card,
                  side: BorderSide(color: Stitch.gold.withValues(alpha: 0.6)),
                  label: Text(
                    n == 1 ? 'كل سطر ربع' : 'كل $n سطور ربع',
                    style: const TextStyle(color: Stitch.gold),
                  ),
                  onPressed: () => controller.splitAll(n),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _card(BuildContext context, int i, bool mismatch) {
    final c = controller._q[i];
    return Container(
      key: Key('hymn-quarter-$i'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: Stitch.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: mismatch
              ? Colors.orangeAccent.withValues(alpha: 0.8)
              : Colors.white.withValues(alpha: 0.10),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Stitch.gold.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  quarterLabel(i),
                  style: const TextStyle(
                    color: Stitch.gold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const Spacer(),
              _icon(
                Icons.arrow_upward_rounded,
                'لفوق',
                i == 0 ? null : () => controller.move(i, -1),
                'up-$i',
              ),
              _icon(
                Icons.arrow_downward_rounded,
                'لتحت',
                i == controller.length - 1 ? null : () => controller.move(i, 1),
                'down-$i',
              ),
              _icon(
                Icons.delete_outline_rounded,
                'حذف الربع',
                () => controller.removeAt(i),
                'del-$i',
              ),
            ],
          ),
          if (mismatch)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'ناقص لغة في الربع ده — كمّلها علشان اللغات تتقابل',
                style: TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            key: Key('hymn-q$i-coptic'),
            controller: c.coptic,
            minLines: 2,
            maxLines: null,
            textDirection: TextDirection.ltr,
            onChanged: (_) => controller.edited(),
            style: const TextStyle(
              fontFamily: kCopticFont,
              fontFamilyFallback: ['Alexandria'],
              color: Colors.white,
              fontSize: 20,
              height: 1.5,
            ),
            decoration: hymnFieldDecoration('قبطي'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: Key('hymn-q$i-arabized'),
            controller: c.arabized,
            minLines: 2,
            maxLines: null,
            onChanged: (_) => controller.edited(),
            style: const TextStyle(
              color: Stitch.gold,
              fontSize: 16,
              height: 1.6,
            ),
            decoration: hymnFieldDecoration('قبطي معرّب'),
          ),
          const SizedBox(height: 10),
          TextField(
            key: Key('hymn-q$i-arabic'),
            controller: c.arabic,
            minLines: 2,
            maxLines: null,
            onChanged: (_) => controller.edited(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              height: 1.6,
            ),
            decoration: hymnFieldDecoration('عربي'),
          ),
        ],
      ),
    );
  }

  Widget _icon(IconData icon, String tip, VoidCallback? onTap, String key) =>
      IconButton(
        key: Key('hymn-quarter-$key'),
        tooltip: tip,
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
        icon: Icon(
          icon,
          size: 20,
          color: onTap == null ? Colors.white24 : Colors.white70,
        ),
      );
}
