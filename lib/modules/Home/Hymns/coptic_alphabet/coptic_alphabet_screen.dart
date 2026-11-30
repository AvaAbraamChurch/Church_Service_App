import 'package:audioplayers/audioplayers.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'coptic_alphabet_data.dart';

const String _copticFont = 'Athanasius';

/// Loads (once) which letter/word recordings are bundled under
/// `assets/coptic/audio/`, so play buttons only appear when a clip exists.
class _CopticAudio {
  _CopticAudio._();
  static Future<Set<String>>? _available;

  static Future<Set<String>> available() => _available ??= () async {
        try {
          final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
          return manifest
              .listAssets()
              .where((a) => a.startsWith('assets/coptic/audio/'))
              .map((a) => a.substring('assets/'.length))
              .toSet();
        } catch (_) {
          return <String>{};
        }
      }();
}

/// Hymns School lesson: the 32 Coptic letters, each with its name, sound and
/// an example word. Fully offline.
class CopticAlphabetScreen extends StatelessWidget {
  const CopticAlphabetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final greek = <int>[];
    final demotic = <int>[];
    for (var i = 0; i < copticAlphabet.length; i++) {
      (copticAlphabet[i].origin == CopticLetterOrigin.greek ? greek : demotic)
          .add(i);
    }
    return ThemedScaffold(
      appBar: _appBar('الحروف القبطية'),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _intro()),
            _header('حروف من أصل يوناني', greek.length),
            _grid(context, greek),
            _header('حروف من أصل مصري (ديموطيقي)', demotic.length),
            _grid(context, demotic),
            const SliverToBoxAdapter(child: SizedBox(height: 40)),
          ],
        ),
      ),
    );
  }

  Widget _intro() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: teal900.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.2)),
        ),
        child: Text(
          'اللغة القبطية تُكتب بـ ٣٢ حرفاً: ٢٥ حرفاً من الأبجدية اليونانية، '
          'و٧ حروف من الكتابة المصرية القديمة. '
          'اضغط على أي حرف لتتعرف على اسمه ونطقه وكلمة تبدأ به.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 14,
            height: 1.8,
          ),
        ),
      ),
    );
  }

  Widget _header(String title, int count) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 10),
      sliver: SliverToBoxAdapter(
        child: Row(
          children: [
            Text(
              '$title ($count)',
              style: const TextStyle(
                color: AppColors.accent,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    AppColors.accent.withValues(alpha: 0.4),
                    Colors.transparent,
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(BuildContext context, List<int> indexes) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 110,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.82,
        ),
        itemCount: indexes.length,
        itemBuilder: (context, i) {
          final index = indexes[i];
          final l = copticAlphabet[index];
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CopticLetterScreen(initialIndex: index),
                ),
              ),
              child: Ink(
                decoration: BoxDecoration(
                  color: teal900.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.18)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${l.upper} ${l.lower}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontFamily: _copticFont,
                        fontSize: 30,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.nameAr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      l.sound,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One letter per page; swipe to move through the alphabet.
class CopticLetterScreen extends StatefulWidget {
  final int initialIndex;
  const CopticLetterScreen({super.key, required this.initialIndex});

  @override
  State<CopticLetterScreen> createState() => _CopticLetterScreenState();
}

class _CopticLetterScreenState extends State<CopticLetterScreen> {
  late final PageController _pages =
      PageController(initialPage: widget.initialIndex);
  final AudioPlayer _player = AudioPlayer();
  late int _index = widget.initialIndex;
  Set<String> _audio = const {};

  @override
  void initState() {
    super.initState();
    _CopticAudio.available().then((a) {
      if (mounted) setState(() => _audio = a);
    });
  }

  @override
  void dispose() {
    _player.dispose();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _play(String asset) async {
    try {
      await _player.stop();
      await _player.play(AssetSource(asset));
    } catch (e) {
      debugPrint('Coptic audio failed ($asset): $e');
    }
  }

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= copticAlphabet.length) return;
    _pages.animateToPage(next,
        duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final count = copticAlphabet.length;
    return ThemedScaffold(
      appBar: _appBar(
          'الحرف ${_arabicDigits(_index + 1)} من ${_arabicDigits(count)}'),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: count,
                onPageChanged: (i) {
                  _player.stop();
                  setState(() => _index = i);
                },
                itemBuilder: (_, i) => _letterPage(copticAlphabet[i]),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Row(
                  children: [
                    _navButton('السابق', Icons.chevron_left, _index > 0,
                        () => _go(-1)),
                    const Spacer(),
                    _navButton('التالي', Icons.chevron_right,
                        _index < count - 1, () => _go(1),
                        iconAfter: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navButton(String label, IconData icon, bool enabled,
      VoidCallback onTap,
      {bool iconAfter = false}) {
    final color = enabled ? AppColors.accent : Colors.white24;
    final children = [
      Icon(icon, color: color),
      Text(label, style: TextStyle(color: color, fontSize: 14)),
    ];
    return TextButton(
      onPressed: enabled ? onTap : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: iconAfter ? children.reversed.toList() : children,
      ),
    );
  }

  Widget _letterPage(CopticLetter l) {
    final hasLetterAudio = _audio.contains(l.letterAudioAsset);
    final hasWordAudio = _audio.contains(l.wordAudioAsset);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        children: [
          // Big letter + name
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border:
                  Border.all(color: AppColors.accent.withValues(alpha: 0.22)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  teal800.withValues(alpha: 0.72),
                  teal900.withValues(alpha: 0.72),
                ],
              ),
            ),
            child: Column(
              children: [
                Text(
                  '${l.upper} ${l.lower}',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontFamily: _copticFont,
                    fontSize: 84,
                    height: 1.2,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l.nameAr,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  l.nameEn,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 14,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                _chip(l.origin == CopticLetterOrigin.greek
                    ? 'من أصل يوناني'
                    : 'من أصل مصري (ديموطيقي)'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Sound
          _panel(
            title: 'النطق',
            icon: Icons.record_voice_over_rounded,
            trailing: hasLetterAudio
                ? _playButton(() => _play(l.letterAudioAsset))
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.sound,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (l.soundNote != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    l.soundNote!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 14,
                      height: 1.7,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Example word
          if (l.word != null)
            _panel(
              title: 'كلمة بحرف ${l.nameAr}',
              icon: Icons.menu_book_rounded,
              trailing: hasWordAudio
                  ? _playButton(() => _play(l.wordAudioAsset))
                  : null,
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    Text(
                      l.word!,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontFamily: _copticFont,
                        fontSize: 40,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l.wordSound!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'معناها: ${l.wordMeaning}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
        ),
        child: Text(text,
            style: const TextStyle(color: AppColors.accent, fontSize: 12)),
      );

  Widget _playButton(VoidCallback onTap) => IconButton.filled(
        tooltip: 'استمع',
        style: IconButton.styleFrom(
          backgroundColor: AppColors.accent.withValues(alpha: 0.18),
          foregroundColor: readableOn(
            Color.alphaBlend(
                AppColors.accent.withValues(alpha: 0.18), AppColors.background),
            AppColors.accent,
          ),
        ),
        icon: const Icon(Icons.volume_up_rounded),
        onPressed: onTap,
      );

  Widget _panel({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: teal900.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

PreferredSizeWidget _appBar(String title) => AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      iconTheme: const IconThemeData(color: Colors.white),
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
    );

String _arabicDigits(int n) {
  const d = '٠١٢٣٤٥٦٧٨٩';
  return n.toString().split('').map((c) => d[int.parse(c)]).join();
}
