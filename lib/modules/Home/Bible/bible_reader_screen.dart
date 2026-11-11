import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/services/bible/bible_search_engine.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bible_search_screen.dart';
import 'bible_widgets.dart';

/// Chapter-by-chapter reader for one book. Swipe between chapters, tap the
/// title to jump, tap verses to select and copy them. Opened from the books
/// list, from "continue reading", or from a search result (then the target
/// verse is scrolled into view and the search words are highlighted).
class BibleReaderScreen extends StatelessWidget {
  final String bookId;
  final int chapter;
  final int? focusVerse;
  final int? focusVerseEnd;
  final BibleSearchQuery? highlight;

  const BibleReaderScreen({
    super.key,
    required this.bookId,
    required this.chapter,
    this.focusVerse,
    this.focusVerseEnd,
    this.highlight,
  });

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: BibleDataBuilder(
        builder: (context, data) {
          final book = data.bible.book(bookId);
          if (book == null) {
            return const BibleMessage(
                icon: Icons.help_outline, text: 'السفر غير موجود');
          }
          return _ReaderBody(
            data: data,
            book: book,
            initialChapter: chapter,
            focusVerse: focusVerse,
            focusVerseEnd: focusVerseEnd,
            highlight: highlight,
          );
        },
      ),
    );
  }
}

class _ReaderBody extends StatefulWidget {
  final BibleData data;
  final BibleBook book;
  final int initialChapter;
  final int? focusVerse;
  final int? focusVerseEnd;
  final BibleSearchQuery? highlight;

  const _ReaderBody({
    required this.data,
    required this.book,
    required this.initialChapter,
    this.focusVerse,
    this.focusVerseEnd,
    this.highlight,
  });

  @override
  State<_ReaderBody> createState() => _ReaderBodyState();
}

class _ReaderBodyState extends State<_ReaderBody> {
  late final PageController _pages;
  late int _index;
  double _fontSize = BiblePrefs.defaultFontSize;
  bool _tashkeel = true;
  final Set<int> _selected = {};

  BibleBook get _book => widget.book;
  BibleChapter get _chapter => _book.chapters[_index];

  @override
  void initState() {
    super.initState();
    final i = _book.indexOfChapter(widget.initialChapter);
    _index = i < 0 ? 0 : i;
    _pages = PageController(initialPage: _index);
    BiblePrefs.saveLastRead(_book.id, _chapter.number);
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final f = await BiblePrefs.fontSize();
    final t = await BiblePrefs.showTashkeel();
    if (!mounted) return;
    setState(() {
      _fontSize = f;
      _tashkeel = t;
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onPageChanged(int i) {
    setState(() {
      _index = i;
      _selected.clear();
    });
    BiblePrefs.saveLastRead(_book.id, _chapter.number);
  }

  Future<void> _pickChapter() async {
    final n = await showChapterPicker(context, _book, current: _chapter.number);
    if (n == null) return;
    final i = _book.indexOfChapter(n);
    if (i >= 0) _pages.jumpToPage(i);
  }

  void _goTo(int i) {
    if (i < 0 || i >= _book.chapters.length) return;
    _pages.animateToPage(i,
        duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _toggleVerse(int n) => setState(() {
        if (!_selected.remove(n)) _selected.add(n);
      });

  String _selectionLabel() {
    final nums = _selected.toList()..sort();
    final contiguous = nums.last - nums.first + 1 == nums.length;
    final verses = contiguous
        ? (nums.length == 1
            ? toArabicDigits(nums.first)
            : '${toArabicDigits(nums.first)}-${toArabicDigits(nums.last)}')
        : nums.map(toArabicDigits).join('، ');
    return '${_book.name} ${toArabicDigits(_chapter.number)}: $verses';
  }

  Future<void> _copySelection() async {
    final nums = _selected.toList()..sort();
    final text = nums
        .map((n) => _chapter.verse(n))
        .whereType<BibleVerse>()
        .map((v) => _tashkeel ? v.text : stripDiacritics(v.text))
        .join(' ');
    await Clipboard.setData(ClipboardData(text: '$text\n(${_selectionLabel()})'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('تم نسخ الآيات', style: TextStyle(fontFamily: BibleStyle.uiFont)),
      duration: Duration(seconds: 2),
    ));
    setState(_selected.clear);
  }

  void _openTextSettings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void update(VoidCallback fn) {
            setState(fn);
            setSheet(() {});
          }

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('إعدادات القراءة',
                      style: TextStyle(
                          fontFamily: BibleStyle.uiFont,
                          fontSize: 16,
                          color: AppColors.textOnLight)),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      const Icon(Icons.text_decrease, color: teal700),
                      Expanded(
                        child: Slider(
                          value: _fontSize,
                          min: BiblePrefs.minFontSize,
                          max: BiblePrefs.maxFontSize,
                          divisions: 10,
                          activeColor: teal500,
                          onChanged: (v) => update(() => _fontSize = v),
                          onChangeEnd: BiblePrefs.setFontSize,
                        ),
                      ),
                      const Icon(Icons.text_increase, color: teal700),
                    ],
                  ),
                  Text(
                    'فِي الْبَدْءِ كَانَ الْكَلِمَةُ',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: _fontSize, color: BibleStyle.text),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: teal500,
                    title: const Text('إظهار التشكيل',
                        style: TextStyle(
                            fontFamily: BibleStyle.uiFont,
                            color: AppColors.textOnLight)),
                    value: _tashkeel,
                    onChanged: (v) {
                      update(() => _tashkeel = v);
                      BiblePrefs.setShowTashkeel(v);
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: BibleStyle.appBar(
          '',
          titleWidget: InkWell(
            onTap: _pickChapter,
            borderRadius: AppRadius.button,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      '${_book.name} ${toArabicDigits(_chapter.number)}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: BibleStyle.uiFont),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'بحث',
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BibleSearchScreen(initialBookId: _book.id),
                ),
              ),
            ),
            IconButton(
              tooltip: 'إعدادات القراءة',
              icon: const Icon(Icons.text_fields),
              onPressed: _openTextSettings,
            ),
          ],
        ),
        body: Container(
          decoration: const BoxDecoration(
            color: BibleStyle.page,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
          ),
          margin: const EdgeInsets.only(top: AppSpacing.sm),
          clipBehavior: Clip.antiAlias,
          child: PageView.builder(
            controller: _pages,
            itemCount: _book.chapters.length,
            onPageChanged: _onPageChanged,
            itemBuilder: (context, i) {
              final ch = _book.chapters[i];
              final isInitial = ch.number == widget.initialChapter;
              return BibleChapterView(
                key: ValueKey('${_book.id}-${ch.number}'),
                book: _book,
                chapter: ch,
                fontSize: _fontSize,
                tashkeel: _tashkeel,
                focusVerse: isInitial ? widget.focusVerse : null,
                focusVerseEnd: isInitial ? widget.focusVerseEnd : null,
                highlight: widget.highlight,
                selected: i == _index ? _selected : const {},
                onVerseTap: _toggleVerse,
                onPrev: i > 0 ? () => _goTo(i - 1) : null,
                onNext: i < _book.chapters.length - 1 ? () => _goTo(i + 1) : null,
              );
            },
          ),
        ),
        bottomNavigationBar: _selected.isEmpty
            ? null
            : SafeArea(
                child: Container(
                  color: teal800,
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selectionLabel(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: BibleStyle.uiFont, color: Colors.white),
                        ),
                      ),
                      IconButton(
                        tooltip: 'نسخ',
                        icon: const Icon(Icons.copy, color: Colors.white),
                        onPressed: _copySelection,
                      ),
                      IconButton(
                        tooltip: 'إلغاء التحديد',
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => setState(_selected.clear),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// One chapter, as a scrollable list of tappable verses. Public so the live
/// reading session can reuse it.
class BibleChapterView extends StatefulWidget {
  final BibleBook book;
  final BibleChapter chapter;
  final double fontSize;
  final bool tashkeel;
  final int? focusVerse;
  final int? focusVerseEnd;
  final BibleSearchQuery? highlight;
  final Set<int> selected;
  final ValueChanged<int>? onVerseTap;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const BibleChapterView({
    super.key,
    required this.book,
    required this.chapter,
    required this.fontSize,
    required this.tashkeel,
    this.focusVerse,
    this.focusVerseEnd,
    this.highlight,
    this.selected = const {},
    this.onVerseTap,
    this.onPrev,
    this.onNext,
  });

  @override
  State<BibleChapterView> createState() => _BibleChapterViewState();
}

class _BibleChapterViewState extends State<BibleChapterView> {
  final GlobalKey _focusKey = GlobalKey();
  int? _scrolledTo;

  @override
  void initState() {
    super.initState();
    _scheduleFocusScroll();
  }

  @override
  void didUpdateWidget(covariant BibleChapterView old) {
    super.didUpdateWidget(old);
    if (old.focusVerse != widget.focusVerse) _scheduleFocusScroll();
  }

  void _scheduleFocusScroll() {
    final target = widget.focusVerse;
    if (target == null || target == _scrolledTo) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _focusKey.currentContext;
      if (ctx == null) return;
      _scrolledTo = target;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.15,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  bool _inFocus(int n) {
    final s = widget.focusVerse;
    if (s == null) return false;
    final e = widget.focusVerseEnd ?? s;
    return n >= s && n <= e;
  }

  @override
  Widget build(BuildContext context) {
    final ch = widget.chapter;
    final h = widget.highlight;
    final hasHighlight = h != null && h.text.trim().isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.xl, AppSpacing.lg, AppSpacing.huge),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ch.number == widget.book.chapters.first.number &&
                    widget.book.chapters.length > 1
                ? '${widget.book.info.fullName}\nالأصحاح ${toArabicDigits(ch.number)}'
                : (widget.book.id == 'PSA'
                    ? 'المزمور ${toArabicDigits(ch.number)}'
                    : 'الأصحاح ${toArabicDigits(ch.number)}'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: BibleStyle.uiFont,
              fontSize: 18,
              height: 1.6,
              color: teal700,
            ),
          ),
          if (ch.title != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              widget.tashkeel ? ch.title! : stripDiacritics(ch.title!),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: widget.fontSize * 0.8,
                fontStyle: FontStyle.italic,
                color: AppColors.textOnLightMuted,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          for (final v in ch.verses) _verse(v, hasHighlight ? h : null),
          const SizedBox(height: AppSpacing.xxl),
          Row(
            children: [
              if (widget.onPrev != null)
                TextButton.icon(
                  onPressed: widget.onPrev,
                  icon: const Icon(Icons.chevron_right),
                  label: const Text('الأصحاح السابق',
                      style: TextStyle(fontFamily: BibleStyle.uiFont)),
                ),
              const Spacer(),
              if (widget.onNext != null)
                TextButton.icon(
                  onPressed: widget.onNext,
                  icon: const Icon(Icons.chevron_left),
                  label: const Text('الأصحاح التالي',
                      style: TextStyle(fontFamily: BibleStyle.uiFont)),
                  iconAlignment: IconAlignment.end,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _verse(BibleVerse v, BibleSearchQuery? h) {
    final text = widget.tashkeel ? v.text : stripDiacritics(v.text);
    final ranges = h == null
        ? const <(int, int)>[]
        : BibleSearchEngine.highlightRanges(text, h);
    final isFocus = _inFocus(v.number);
    final isSelected = widget.selected.contains(v.number);
    final bg = isSelected
        ? BibleStyle.selected
        : (isFocus ? BibleStyle.target : Colors.transparent);

    return Container(
      key: v.number == widget.focusVerse ? _focusKey : null,
      margin: const EdgeInsets.only(bottom: AppSpacing.xxs),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.input,
      ),
      child: InkWell(
        borderRadius: AppRadius.input,
        onTap: widget.onVerseTap == null ? null : () => widget.onVerseTap!(v.number),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
          child: Text.rich(
            verseSpan(
              number: v.number,
              text: text,
              fontSize: widget.fontSize,
              highlights: ranges,
            ),
            textAlign: TextAlign.justify,
          ),
        ),
      ),
    );
  }
}
