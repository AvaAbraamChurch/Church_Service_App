import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/models/hymn_model.dart';
import '../stitch_widgets.dart';
import 'hymn_quarters.dart' show quarterLabel;

const String kCopticFont = 'Athanasius';

/// The three scripts a hymn can carry, in reading order (Coptic first).
enum HymnScript { coptic, arabized, arabic }

extension HymnScriptX on HymnScript {
  String get label => switch (this) {
    HymnScript.coptic => 'قبطي',
    HymnScript.arabized => 'قبطي معرّب',
    HymnScript.arabic => 'الترجمة',
  };

  String? textOf(HymnModel h) => switch (this) {
    HymnScript.coptic => h.copticLyrics,
    HymnScript.arabized => h.copticArlyrics,
    HymnScript.arabic => h.arabicLyrics,
  };
}

/// Splits lyrics into verses (blank-line separated), trimmed, non-empty.
List<String> hymnVerses(String? text) => (text ?? '')
    .split(RegExp(r'\n\s*\n'))
    .map((v) => v.trim())
    .where((v) => v.isNotEmpty)
    .toList();

/// Scripts present in [h], in reading order.
List<HymnScript> availableScripts(HymnModel h) => [
  for (final s in HymnScript.values)
    if (hymnVerses(s.textOf(h)).isNotEmpty) s,
];

/// Verse-by-verse (interlinear) view is possible when every shown script has
/// the same number of verses (> 1).
bool canInterleave(HymnModel h, Set<HymnScript> shown) {
  final counts = {for (final s in shown) hymnVerses(s.textOf(h)).length}
    ..remove(0);
  return counts.length == 1 && counts.first > 1;
}

/// Reader font size and which scripts are visible, kept on the device.
class HymnReaderPrefs {
  static const minScale = 0.8;
  static const maxScale = 1.6;

  static Future<double> scale() async =>
      (await SharedPreferences.getInstance()).getDouble('hymn_font_scale') ??
      1.0;

  static Future<void> setScale(double v) async =>
      (await SharedPreferences.getInstance()).setDouble('hymn_font_scale', v);

  static Future<Set<HymnScript>> shown() async {
    final list = (await SharedPreferences.getInstance()).getStringList(
      'hymn_scripts',
    );
    if (list == null) return HymnScript.values.toSet();
    return {
      for (final n in list) ...HymnScript.values.where((s) => s.name == n),
    };
  }

  static Future<void> setShown(Set<HymnScript> s) async =>
      (await SharedPreferences.getInstance()).setStringList('hymn_scripts', [
        for (final x in s) x.name,
      ]);
}

/// Stitch `_12`: hymn header, script toggles, font size and the lyrics —
/// Coptic always first and largest. [extras] (video, recitation) go after
/// the header; [footer] after the lyrics.
class HymnReaderView extends StatefulWidget {
  final HymnModel hymn;
  final List<Widget> extras;
  final List<Widget> footer;
  final ScrollController? controller;

  const HymnReaderView({
    super.key,
    required this.hymn,
    this.extras = const [],
    this.footer = const [],
    this.controller,
  });

  @override
  State<HymnReaderView> createState() => _HymnReaderViewState();
}

class _HymnReaderViewState extends State<HymnReaderView> {
  double _scale = 1.0;
  Set<HymnScript> _shown = HymnScript.values.toSet();
  bool _interleave = true;

  HymnModel get _h => widget.hymn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sc = await HymnReaderPrefs.scale();
    final sh = await HymnReaderPrefs.shown();
    if (mounted) {
      setState(() {
        _scale = sc;
        _shown = sh.isEmpty ? HymnScript.values.toSet() : sh;
      });
    }
  }

  void _zoom(double d) {
    final v = (_scale + d).clamp(
      HymnReaderPrefs.minScale,
      HymnReaderPrefs.maxScale,
    );
    setState(() => _scale = v.toDouble());
    HymnReaderPrefs.setScale(_scale);
  }

  void _toggle(HymnScript s) {
    final next = {..._shown};
    if (next.contains(s)) {
      if (next.length == 1) return; // keep at least one script
      next.remove(s);
    } else {
      next.add(s);
    }
    setState(() => _shown = next);
    HymnReaderPrefs.setShown(next);
  }

  @override
  Widget build(BuildContext context) {
    final available = availableScripts(_h);
    final visible = [
      for (final s in available)
        if (_shown.contains(s)) s,
    ];
    final shown = visible.isEmpty ? available : visible;
    final interleaved =
        _interleave && shown.length > 1 && canInterleave(_h, shown.toSet());
    return ListView(
      key: const Key('hymn-reader'),
      controller: widget.controller,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 140),
      children: [
        _header(),
        if (available.isNotEmpty) _toolbar(available, shown),
        if (available.isEmpty)
          const StitchCard(
            child: Text(
              'لا توجد كلمات لهذا اللحن بعد.',
              style: TextStyle(color: Stitch.inkMuted),
            ),
          )
        else if (interleaved)
          _interleavedLyrics(shown)
        else
          for (final s in shown) _scriptCard(s),
        ...widget.extras,
        ...widget.footer,
      ],
    );
  }

  Widget _header() => StitchCard(
    key: const Key('hymn-header'),
    highlighted: true,
    child: Column(
      children: [
        if ((_h.occasion ?? '').trim().isNotEmpty)
          StitchPill(_h.occasion!.trim(), color: Stitch.gold),
        if (_h.copticTitle.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            _h.copticTitle,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontFamily: kCopticFont,
              fontSize: 32,
              color: Stitch.gold,
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'لحن ${_h.arabicTitle.isNotEmpty ? _h.arabicTitle : _h.title}',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        if ((_h.description ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            _h.description!.trim(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Stitch.inkMuted,
              fontSize: 13,
              height: 1.7,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _toolbar(List<HymnScript> available, List<HymnScript> shown) {
    final canLine = shown.length > 1 && canInterleave(_h, shown.toSet());
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final s in available)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: FilterChip(
                        key: Key('hymn-script-${s.name}'),
                        label: Text(s.label),
                        selected: _shown.contains(s),
                        showCheckmark: false,
                        selectedColor: Stitch.gold,
                        backgroundColor: Stitch.card,
                        side: BorderSide.none,
                        labelStyle: TextStyle(
                          color: _shown.contains(s)
                              ? Stitch.ground
                              : Stitch.ink,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                        onSelected: (_) => _toggle(s),
                      ),
                    ),
                  if (canLine)
                    IconButton(
                      key: const Key('hymn-interleave'),
                      tooltip: _interleave ? 'كل لغة لوحدها' : 'ربع بربع',
                      onPressed: () =>
                          setState(() => _interleave = !_interleave),
                      icon: Icon(
                        _interleave
                            ? Icons.view_agenda_outlined
                            : Icons.view_stream_rounded,
                        color: Stitch.aqua,
                      ),
                    ),
                ],
              ),
            ),
          ),
          _sizeButton('A-', -0.1, 'hymn-font-down'),
          const SizedBox(width: 4),
          _sizeButton('A+', 0.1, 'hymn-font-up'),
        ],
      ),
    );
  }

  Widget _sizeButton(String label, double d, String key) => Material(
    color: Stitch.card,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      key: Key(key),
      borderRadius: BorderRadius.circular(10),
      onTap: () => _zoom(d),
      child: SizedBox(
        width: 40,
        height: 36,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    ),
  );

  TextStyle _style(HymnScript s) => switch (s) {
    HymnScript.coptic => TextStyle(
      fontFamily: kCopticFont,
      fontFamilyFallback: const ['Alexandria'],
      fontSize: 28 * _scale,
      height: 1.7,
      color: Colors.white,
    ),
    HymnScript.arabized => TextStyle(
      fontSize: 18 * _scale,
      height: 1.9,
      color: Stitch.gold,
      fontWeight: FontWeight.w600,
    ),
    HymnScript.arabic => TextStyle(
      fontSize: 16 * _scale,
      height: 1.9,
      color: Stitch.ink,
    ),
  };

  TextDirection _dir(HymnScript s) =>
      s == HymnScript.coptic ? TextDirection.ltr : TextDirection.rtl;

  Widget _scriptCard(HymnScript s) {
    final verses = hymnVerses(s.textOf(_h));
    return StitchCard(
      key: Key('hymn-lyrics-${s.name}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                s == HymnScript.coptic
                    ? Icons.auto_stories_rounded
                    : Icons.translate_rounded,
                color: Stitch.gold,
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                s.label,
                style: const TextStyle(
                  color: Stitch.gold,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final (i, v) in verses.indexed)
            Padding(
              padding: EdgeInsets.only(bottom: i < verses.length - 1 ? 14 : 0),
              child: _verse(i, v, s),
            ),
        ],
      ),
    );
  }

  Widget _verse(int i, String text, HymnScript s) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: Stitch.gold.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            quarterLabel(i),
            style: const TextStyle(
              color: Stitch.gold,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(text, textDirection: _dir(s), style: _style(s)),
    ],
  );

  Widget _interleavedLyrics(List<HymnScript> shown) {
    final per = {for (final s in shown) s: hymnVerses(s.textOf(_h))};
    final n = per.values.first.length;
    return Column(
      key: const Key('hymn-lyrics-interleaved'),
      children: [
        for (var i = 0; i < n; i++)
          StitchCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  quarterLabel(i),
                  key: Key('hymn-quarter-label-$i'),
                  style: const TextStyle(
                    color: Stitch.gold,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                for (final s in shown)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      per[s]![i],
                      textDirection: _dir(s),
                      style: _style(s),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
