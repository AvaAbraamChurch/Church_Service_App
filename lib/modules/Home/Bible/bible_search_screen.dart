import 'dart:async';

import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/services/bible/bible_search_engine.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:church/core/utils/bible/bible_reference_parser.dart';
import 'package:flutter/material.dart';

import 'bible_reader_screen.dart';
import 'bible_widgets.dart';

/// One search box for everything:
/// * a reference ("يو 3: 16", "مز 23", "1 كو 13: 4-7") shows the passage;
/// * anything else is a word/phrase search across the Bible, with advanced
///   options (match mode, whole word, testament/books/chapters scope),
///   per-book result counts and highlighted matches.
class BibleSearchScreen extends StatelessWidget {
  /// Offered as a quick "this book only" filter when opened from the reader.
  final String? initialBookId;
  final String? initialText;

  const BibleSearchScreen({super.key, this.initialBookId, this.initialText});

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: BibleDataBuilder(
        builder: (context, data) => _SearchBody(
          data: data,
          initialBookId: initialBookId,
          initialText: initialText,
        ),
      ),
    );
  }
}

class _SearchBody extends StatefulWidget {
  final BibleData data;
  final String? initialBookId;
  final String? initialText;
  const _SearchBody({required this.data, this.initialBookId, this.initialText});

  @override
  State<_SearchBody> createState() => _SearchBodyState();
}

class _SearchBodyState extends State<_SearchBody> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _debounce;

  /// Verses shown per results page.
  static const _pageSize = 25;
  int _page = 0;

  int get _pageCount => (_results.hits.length / _pageSize).ceil();

  BibleSearchQuery _query = const BibleSearchQuery(text: '');
  BibleSearchResults _results = BibleSearchResults.empty;
  Map<String, int> _facets = const {};
  BibleReferenceResult? _ref;
  List<String> _recent = const [];
  bool _tashkeel = true;

  Bible get _bible => widget.data.bible;

  @override
  void initState() {
    super.initState();
    BiblePrefs.recentSearches().then((r) {
      if (mounted) setState(() => _recent = r);
    });
    BiblePrefs.showTashkeel().then((t) {
      if (mounted) setState(() => _tashkeel = t);
    });
    final t = widget.initialText;
    if (t != null && t.isNotEmpty) {
      _controller.text = t;
      _query = _query.copyWith(text: t);
      _run();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), () {
      _query = _query.copyWith(text: text);
      _run();
    });
  }

  void _setText(String text) {
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    _query = _query.copyWith(text: text);
    _run();
    BiblePrefs.addRecentSearch(text);
  }

  void _applyQuery(BibleSearchQuery q) {
    _query = q.copyWith(text: _controller.text);
    _run();
  }

  void _run() {
    final text = _query.text.trim();
    if (text.isEmpty) {
      setState(() {
        _ref = null;
        _results = BibleSearchResults.empty;
        _facets = const {};
      });
      return;
    }
    final ref = BibleReferenceParser.parse(text, bible: _bible);
    final engine = widget.data.search;
    var results = BibleSearchResults.empty;
    var facets = const <String, int>{};
    // A full reference (with numbers) shows only the passage; a bare book
    // name ("يوحنا") is also a valid word, so search the text too.
    if (ref == null || ref.isBookOnly) {
      results = engine.search(_query);
      facets = _query.bookIds.isEmpty
          ? results.countsByBook
          : engine
              .search(
                _query.copyWith(
                  bookIds: const {},
                  chapterFrom: () => null,
                  chapterTo: () => null,
                ),
                maxHits: 0,
              )
              .countsByBook;
    }
    setState(() {
      _ref = ref;
      _results = results;
      _facets = facets;
      _page = 0;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _goToPage(int page) {
    final p = page.clamp(0, _pageCount - 1);
    if (p == _page) return;
    setState(() => _page = p);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _openReader(String bookId, int chapter,
      {int? verse, int? verseEnd, bool highlight = false}) {
    FocusScope.of(context).unfocus();
    BiblePrefs.addRecentSearch(_controller.text);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BibleReaderScreen(
          bookId: bookId,
          chapter: chapter,
          focusVerse: verse,
          focusVerseEnd: verseEnd,
          highlight: highlight ? _query : null,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: BibleStyle.appBar(
          '',
          titleWidget: TextField(
            controller: _controller,
            focusNode: _focus,
            autofocus: widget.initialText == null,
            onChanged: _onChanged,
            onSubmitted: (t) {
              BiblePrefs.addRecentSearch(t);
              _query = _query.copyWith(text: t);
              _run();
            },
            textInputAction: TextInputAction.search,
            cursorColor: Colors.white,
            style: const TextStyle(
                fontFamily: BibleStyle.uiFont, color: Colors.white, fontSize: 16),
            decoration: const InputDecoration(
              hintText: 'كلمة، عبارة، أو شاهد مثل يو ٣: ١٦',
              hintStyle: TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  color: AppColors.textOnDarkFaint,
                  fontSize: 14),
              border: InputBorder.none,
            ),
          ),
          actions: [
            if (_controller.text.isNotEmpty)
              IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.close),
                onPressed: () {
                  _controller.clear();
                  _onChanged('');
                  _focus.requestFocus();
                },
              ),
            IconButton(
              tooltip: 'بحث متقدم',
              icon: Badge(
                isLabelVisible: _query.hasFilters,
                smallSize: 8,
                backgroundColor: AppColors.accent,
                child: const Icon(Icons.tune),
              ),
              onPressed: _openAdvanced,
            ),
          ],
        ),
        body: Column(
          children: [
            _scopeBar(),
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: BibleStyle.page,
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _content(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scopeBar() {
    final initialBook =
        widget.initialBookId == null ? null : _bible.book(widget.initialBookId!);
    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
          padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
          child: ChoiceChip(
            label: Text(label,
                style: TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 12,
                    color: selected ? Colors.white : teal900)),
            selected: selected,
            selectedColor: teal500,
            backgroundColor: Colors.white,
            showCheckmark: false,
            onSelected: (_) => onTap(),
          ),
        );
    final noBooks = _query.bookIds.isEmpty;
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
        children: [
          chip('الكل', noBooks && _query.scope == BibleSearchScope.all,
              () => _applyQuery(_query.copyWith(
                  scope: BibleSearchScope.all, bookIds: const {}))),
          chip('العهد القديم',
              noBooks && _query.scope == BibleSearchScope.oldTestament,
              () => _applyQuery(_query.copyWith(
                  scope: BibleSearchScope.oldTestament, bookIds: const {}))),
          chip('العهد الجديد',
              noBooks && _query.scope == BibleSearchScope.newTestament,
              () => _applyQuery(_query.copyWith(
                  scope: BibleSearchScope.newTestament, bookIds: const {}))),
          chip('الأسفار القانونية الثانية',
              noBooks && _query.scope == BibleSearchScope.deuterocanonical,
              () => _applyQuery(_query.copyWith(
                  scope: BibleSearchScope.deuterocanonical, bookIds: const {}))),
          if (initialBook != null)
            chip(
                '${initialBook.name} فقط',
                _query.bookIds.length == 1 &&
                    _query.bookIds.contains(initialBook.id),
                () => _applyQuery(_query.copyWith(bookIds: {initialBook.id}))),
        ],
      ),
    );
  }

  Widget _content() {
    final text = _query.text.trim();
    if (text.isEmpty) return _emptyState();

    final ref = _ref;
    if (ref != null && ref.error != null) {
      return BibleMessage(
        icon: Icons.info_outline,
        text: ref.error!,
        onDark: false,
      );
    }
    if (ref != null && ref.passage != null) return _passageView(ref.passage!);

    final start = _page * _pageSize;
    final end = (start + _pageSize).clamp(0, _results.hits.length);
    final pageHits =
        _results.total == 0 ? const <BibleSearchHit>[] : _results.hits.sublist(start, end);

    return CustomScrollView(
      controller: _scroll,
      slivers: [
        if (ref != null && ref.isBookOnly)
          SliverToBoxAdapter(child: _bookShortcut(ref.book.id)),
        SliverToBoxAdapter(child: _resultsHeader()),
        if (_results.total == 0)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: BibleMessage(
              icon: Icons.search_off,
              text: 'لا توجد نتائج',
              subtext: 'جرّب كلمة أخرى، أو غيّر نطاق البحث من الإعدادات المتقدمة',
              onDark: false,
            ),
          )
        else
          SliverList.builder(
            itemCount: pageHits.length,
            itemBuilder: (context, i) => _hitTile(pageHits[i]),
          ),
        if (_pageCount > 1) SliverToBoxAdapter(child: _pager()),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.huge)),
      ],
    );
  }

  Widget _resultsHeader() {
    final bookCount = _facets.length;
    final selectedBook =
        _query.bookIds.length == 1 ? _query.bookIds.first : null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Text(
              _results.total == 0
                  ? ''
                  : '${toArabicDigits(_results.total)} آية'
                      '${selectedBook == null && bookCount > 0 ? ' في ${toArabicDigits(bookCount)} سفر' : ''}'
                      '${_pageCount > 1 ? ' · عرض ${toArabicDigits(_page * _pageSize + 1)}–'
                          '${toArabicDigits((_page * _pageSize + _pageSize).clamp(0, _results.hits.length))}' : ''}',
              style: const TextStyle(
                  fontFamily: BibleStyle.uiFont,
                  fontSize: 13,
                  color: AppColors.textOnLightMuted),
            ),
          ),
          if (_facets.length > 1 || _query.bookIds.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                children: [
                  _facetChip(
                    'كل الأسفار',
                    null,
                    _query.bookIds.isEmpty,
                    () => _applyQuery(_query.copyWith(
                        bookIds: const {},
                        chapterFrom: () => null,
                        chapterTo: () => null)),
                  ),
                  for (final e in _facets.entries)
                    _facetChip(
                      _bible.book(e.key)?.name ?? e.key,
                      e.value,
                      _query.bookIds.length == 1 &&
                          _query.bookIds.contains(e.key),
                      () => _applyQuery(_query.copyWith(
                          bookIds: {e.key},
                          chapterFrom: () => null,
                          chapterTo: () => null)),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Page numbers to show: first, last, and a window around the current page,
  /// with null marking a gap ("…").
  List<int?> _pageWindow() {
    final n = _pageCount;
    if (n <= 7) return [for (var i = 0; i < n; i++) i];
    final from = (_page - 1).clamp(1, n - 4);
    final to = (_page + 1).clamp(3, n - 2);
    return [
      0,
      if (from > 1) null,
      for (var i = from; i <= to; i++) i,
      if (to < n - 2) null,
      n - 1,
    ];
  }

  Widget _pager() {
    final last = _pageCount - 1;
    Widget arrow(IconData icon, String tip, int target, bool enabled) =>
        IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          color: teal700,
          disabledColor: teal200,
          icon: Icon(icon),
          onPressed: enabled ? () => _goToPage(target) : null,
        );
    Widget number(int i) {
      final selected = i == _page;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: selected ? teal600 : Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: selected ? null : () => _goToPage(i),
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: Text(
                  toArabicDigits(i + 1),
                  style: TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 13,
                    color: selected ? Colors.white : teal900,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.sm, AppSpacing.lg, AppSpacing.sm, 0),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                arrow(Icons.first_page, 'الصفحة الأولى', 0, _page > 0),
                arrow(Icons.chevron_left, 'السابق', _page - 1, _page > 0),
                for (final i in _pageWindow())
                  i == null
                      ? const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Text('…', style: TextStyle(color: teal700)),
                        )
                      : number(i),
                arrow(Icons.chevron_right, 'التالي', _page + 1, _page < last),
                arrow(Icons.last_page, 'الصفحة الأخيرة', last, _page < last),
              ],
            ),
          ),
          Text(
            'صفحة ${toArabicDigits(_page + 1)} من ${toArabicDigits(_pageCount)}',
            style: const TextStyle(
                fontFamily: BibleStyle.uiFont,
                fontSize: 12,
                color: AppColors.textOnLightMuted),
          ),
        ],
      ),
    );
  }

  Widget _facetChip(String label, int? count, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
      child: FilterChip(
        label: Text(
          count == null ? label : '$label (${toArabicDigits(count)})',
          style: TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 12,
            color: selected ? Colors.white : teal900,
          ),
        ),
        selected: selected,
        showCheckmark: false,
        selectedColor: teal600,
        backgroundColor: teal50,
        side: const BorderSide(color: teal200),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _hitTile(BibleSearchHit hit) {
    final text = _tashkeel ? hit.text : stripDiacritics(hit.text);
    return InkWell(
      onTap: () => _openReader(hit.bookId, hit.chapter,
          verse: hit.verse, highlight: true),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0x14000000))),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              verseLabel(hit.bookId, hit.chapter, hit.verse),
              style: const TextStyle(
                  fontFamily: BibleStyle.uiFont, fontSize: 13, color: teal700),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text.rich(
              verseSpan(
                number: hit.verse,
                text: text,
                fontSize: 17,
                highlights: BibleSearchEngine.highlightRanges(text, _query),
                showNumber: false,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bookShortcut(String bookId) {
    final book = _bible.book(bookId);
    if (book == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
      child: Material(
        color: teal50,
        borderRadius: AppRadius.button,
        child: ListTile(
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
          leading: const Icon(Icons.menu_book_rounded, color: teal600),
          title: Text('افتح ${book.info.fullName}',
              style: const TextStyle(
                  fontFamily: BibleStyle.uiFont, color: teal900, fontSize: 14)),
          subtitle: Text('${toArabicDigits(book.chapters.length)} أصحاح',
              style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 12)),
          trailing: const Icon(Icons.chevron_left, color: teal600),
          onTap: () async {
            final n = await showChapterPicker(context, book);
            if (n != null) _openReader(book.id, n);
          },
        ),
      ),
    );
  }

  Widget _passageView(BiblePassage p) {
    final book = _bible.book(p.bookId)!;
    final rows = <Widget>[];
    var verseCount = 0;
    const maxVerses = 60;
    for (var c = p.chapter; c <= p.lastChapter && verseCount < maxVerses; c++) {
      final ch = book.chapter(c);
      if (ch == null) continue;
      if (p.lastChapter != p.chapter || p.isWholeChapter) {
        rows.add(Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.xs),
          child: Text(
            book.id == 'PSA'
                ? 'المزمور ${toArabicDigits(c)}'
                : 'الأصحاح ${toArabicDigits(c)}',
            style: const TextStyle(
                fontFamily: BibleStyle.uiFont, color: teal700, fontSize: 14),
          ),
        ));
      }
      for (final v in ch.verses) {
        final afterStart = c > p.chapter || p.verseStart == null || v.number >= p.verseStart!;
        final beforeEnd = c < p.lastChapter || p.verseEnd == null || v.number <= p.verseEnd!;
        final singleVerseOnly = p.verseStart != null &&
            p.verseEnd == null &&
            p.endChapter == null &&
            v.number != p.verseStart;
        if (!afterStart || !beforeEnd || singleVerseOnly) continue;
        if (verseCount++ >= maxVerses) break;
        rows.add(Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text.rich(verseSpan(
            number: v.number,
            text: _tashkeel ? v.text : stripDiacritics(v.text),
            fontSize: 18,
          )),
        ));
      }
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(
          p.label(),
          style: const TextStyle(
              fontFamily: BibleStyle.uiFont, fontSize: 18, color: teal800),
        ),
        const SizedBox(height: AppSpacing.sm),
        ...rows,
        if (verseCount >= maxVerses)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.sm),
            child: Text('…',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, color: teal600)),
          ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: teal600,
            foregroundColor: onColorFor(teal600),
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.button),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
          ),
          onPressed: () => _openReader(
            p.bookId,
            p.chapter,
            verse: p.verseStart,
            verseEnd: p.endChapter == null ? p.verseEnd : null,
          ),
          icon: const Icon(Icons.chrome_reader_mode_outlined),
          label: const Text('اقرأ في السياق',
              style: TextStyle(fontFamily: BibleStyle.uiFont)),
        ),
      ],
    );
  }

  Widget _emptyState() {
    const examples = [
      'يو ٣: ١٦',
      'مز ٢٣',
      '١ كو ١٣: ٤-٧',
      'مت ٥: ٣-١٢',
      'محبة',
      'الراعي الصالح',
    ];
    Widget chip(String t) => Padding(
          padding: const EdgeInsetsDirectional.only(
              end: AppSpacing.sm, bottom: AppSpacing.sm),
          child: ActionChip(
            label: Text(t,
                style: const TextStyle(
                    fontFamily: BibleStyle.uiFont, fontSize: 13, color: teal900)),
            backgroundColor: Colors.white,
            side: const BorderSide(color: teal200),
            onPressed: () => _setText(t),
          ),
        );
    const titleStyle = TextStyle(
        fontFamily: BibleStyle.uiFont, fontSize: 14, color: teal800);
    const bodyStyle = TextStyle(
        fontFamily: BibleStyle.uiFont,
        fontSize: 13,
        height: 1.7,
        color: AppColors.textOnLightMuted);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        if (_recent.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(child: Text('عمليات البحث الأخيرة', style: titleStyle)),
              TextButton(
                onPressed: () async {
                  await BiblePrefs.clearRecentSearches();
                  if (mounted) setState(() => _recent = const []);
                },
                child: const Text('مسح',
                    style: TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 12)),
              ),
            ],
          ),
          Wrap(children: [for (final r in _recent) chip(r)]),
          const SizedBox(height: AppSpacing.lg),
        ],
        const Text('جرّب', style: titleStyle),
        const SizedBox(height: AppSpacing.sm),
        Wrap(children: [for (final e in examples) chip(e)]),
        const SizedBox(height: AppSpacing.xl),
        const Text('طرق البحث', style: titleStyle),
        const SizedBox(height: AppSpacing.sm),
        const Text(
          '• بالشاهد: اكتب اسم السفر أو اختصاره ثم الأصحاح والآية — '
          '«يوحنا ٣: ١٦»، «يو ٣: ١٦-١٨»، «١ كو ١٣»، «مز ٢٣».\n'
          '• بالكلمة: اكتب كلمة أو أكثر — يتجاهل البحث التشكيل والهمزات '
          '(«محبه» تجد «مَحَبَّةٌ»).\n'
          '• من زر الإعدادات المتقدمة ⚙ يمكنك: البحث بعبارة مطابقة، أو بأي '
          'كلمة، أو بالكلمة كاملة، وتحديد العهد أو أسفار وأصحاحات معينة.',
          style: bodyStyle,
        ),
      ],
    );
  }

  // ----------------------------------------------------------- advanced

  Future<void> _openAdvanced() async {
    final result = await showModalBottomSheet<BibleSearchQuery>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (_) => _AdvancedSheet(bible: _bible, query: _query),
    );
    if (result != null) _applyQuery(result);
  }
}

class _AdvancedSheet extends StatefulWidget {
  final Bible bible;
  final BibleSearchQuery query;
  const _AdvancedSheet({required this.bible, required this.query});

  @override
  State<_AdvancedSheet> createState() => _AdvancedSheetState();
}

class _AdvancedSheetState extends State<_AdvancedSheet> {
  late BibleSearchQuery q = widget.query;

  static const _label = TextStyle(
      fontFamily: BibleStyle.uiFont, fontSize: 14, color: AppColors.textOnLight);
  static const _small = TextStyle(
      fontFamily: BibleStyle.uiFont, fontSize: 12, color: AppColors.textOnLightMuted);

  BibleBook? get _singleBook =>
      q.bookIds.length == 1 ? widget.bible.book(q.bookIds.first) : null;

  @override
  Widget build(BuildContext context) {
    final single = _singleBook;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl,
              AppSpacing.xl + MediaQuery.of(context).viewInsets.bottom),
          children: [
            const Text('بحث متقدم',
                style: TextStyle(
                    fontFamily: BibleStyle.uiFont, fontSize: 18, color: teal900)),
            const SizedBox(height: AppSpacing.lg),
            const Text('طريقة المطابقة', style: _label),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<BibleSearchMode>(
              segments: const [
                ButtonSegment(
                    value: BibleSearchMode.allWords,
                    label: Text('كل الكلمات',
                        style: TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 12))),
                ButtonSegment(
                    value: BibleSearchMode.anyWord,
                    label: Text('أي كلمة',
                        style: TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 12))),
                ButtonSegment(
                    value: BibleSearchMode.exactPhrase,
                    label: Text('عبارة مطابقة',
                        style: TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 12))),
              ],
              selected: {q.mode},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => q = q.copyWith(mode: s.first)),
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('الكلمة كاملة', style: _label),
              subtitle: const Text(
                  '«قلب» تطابق «وبالقلب» ولا تطابق «قلبي» أو «تقلب»',
                  style: _small),
              value: q.wholeWord,
              onChanged: (v) => setState(() => q = q.copyWith(wholeWord: v)),
            ),
            const Divider(),
            const Text('نطاق البحث', style: _label),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final (s, l) in const [
                  (BibleSearchScope.all, 'كل الكتاب'),
                  (BibleSearchScope.oldTestament, 'العهد القديم'),
                  (BibleSearchScope.newTestament, 'العهد الجديد'),
                  (BibleSearchScope.deuterocanonical, 'القانونية الثانية'),
                ])
                  ChoiceChip(
                    label: Text(l, style: const TextStyle(
                        fontFamily: BibleStyle.uiFont, fontSize: 12)),
                    selected: q.bookIds.isEmpty && q.scope == s,
                    onSelected: (_) => setState(() => q = q.copyWith(
                        scope: s,
                        bookIds: const {},
                        chapterFrom: () => null,
                        chapterTo: () => null)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.library_books_outlined, color: teal600),
              title: Text(
                q.bookIds.isEmpty
                    ? 'أسفار محددة…'
                    : (single != null
                        ? 'السفر: ${single.name}'
                        : 'أسفار محددة: ${toArabicDigits(q.bookIds.length)}'),
                style: _label,
              ),
              trailing: const Icon(Icons.chevron_left),
              onTap: _pickBooks,
            ),
            if (single != null) ...[
              const Text('الأصحاحات', style: _label),
              Row(
                children: [
                  const Text('من ', style: _small),
                  _chapterDropdown(single, q.chapterFrom,
                      (v) => setState(() => q = q.copyWith(chapterFrom: () => v))),
                  const SizedBox(width: AppSpacing.lg),
                  const Text('إلى ', style: _small),
                  _chapterDropdown(single, q.chapterTo,
                      (v) => setState(() => q = q.copyWith(chapterTo: () => v))),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: teal600,
                    foregroundColor: onColorFor(teal600),),
                    onPressed: () => Navigator.pop(context, q),
                    child: const Text('تطبيق',
                        style: TextStyle(fontFamily: BibleStyle.uiFont)),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                OutlinedButton(
                  onPressed: () => Navigator.pop(
                      context, BibleSearchQuery(text: widget.query.text)),
                  child: const Text('إعادة الضبط',
                      style: TextStyle(fontFamily: BibleStyle.uiFont)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chapterDropdown(BibleBook book, int? value, ValueChanged<int?> onChanged) {
    return DropdownButton<int?>(
      value: value,
      hint: const Text('الكل', style: _small),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('الكل', style: _small)),
        for (final c in book.chapters)
          DropdownMenuItem<int?>(
              value: c.number,
              child: Text(toArabicDigits(c.number), style: _small)),
      ],
      onChanged: onChanged,
    );
  }

  Future<void> _pickBooks() async {
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
      builder: (_) => _BookMultiPicker(bible: widget.bible, initial: q.bookIds),
    );
    if (picked != null) {
      setState(() => q = q.copyWith(
          bookIds: picked, chapterFrom: () => null, chapterTo: () => null));
    }
  }
}

class _BookMultiPicker extends StatefulWidget {
  final Bible bible;
  final Set<String> initial;
  const _BookMultiPicker({required this.bible, required this.initial});

  @override
  State<_BookMultiPicker> createState() => _BookMultiPickerState();
}

class _BookMultiPickerState extends State<_BookMultiPicker> {
  late final Set<String> _sel = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final ot = widget.bible.books.where((b) => b.testament == Testament.old);
    final nt = widget.bible.books.where((b) => b.testament == Testament.newT);
    Widget header(String t, Iterable<BibleBook> books) {
      final all = books.every((b) => _sel.contains(b.id));
      return CheckboxListTile(
        title: Text(t,
            style: const TextStyle(
                fontFamily: BibleStyle.uiFont, fontSize: 15, color: teal800)),
        value: all,
        onChanged: (v) => setState(() {
          for (final b in books) {
            v == true ? _sel.add(b.id) : _sel.remove(b.id);
          }
        }),
      );
    }

    Widget tile(BibleBook b) => CheckboxListTile(
          dense: true,
          title: Text(b.name,
              style: const TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 13)),
          subtitle: b.isDeutero
              ? const Text('قانوني ثانٍ',
                  style: TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 11))
              : null,
          value: _sel.contains(b.id),
          onChanged: (v) => setState(() {
            v == true ? _sel.add(b.id) : _sel.remove(b.id);
          }),
        );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  header('العهد القديم', ot),
                  for (final b in ot) tile(b),
                  const Divider(),
                  header('العهد الجديد', nt),
                  for (final b in nt) tile(b),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: teal600,
                        foregroundColor: onColorFor(teal600),),
                        onPressed: () => Navigator.pop(context, _sel),
                        child: Text(
                          _sel.isEmpty
                              ? 'كل الأسفار'
                              : 'تم (${toArabicDigits(_sel.length)})',
                          style: const TextStyle(fontFamily: BibleStyle.uiFont),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    TextButton(
                      onPressed: () => setState(_sel.clear),
                      child: const Text('مسح',
                          style: TextStyle(fontFamily: BibleStyle.uiFont)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
