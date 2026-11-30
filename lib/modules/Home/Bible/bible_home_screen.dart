import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/models/bible/bible_sections.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';

import '../stitch_widgets.dart';
import 'bible_reader_screen.dart';
import 'bible_search_screen.dart';
import 'bible_widgets.dart';
import 'quizzes/bible_quizzes_screen.dart';
import 'sessions/bible_sessions_screen.dart';

/// Entry point of the Bible section: search, continue reading, and the books
/// of the Old and New Testaments (St-Takla.org Arabic Van Dyck text, offline).
class BibleHomeScreen extends StatelessWidget {
  final UserModel? user;

  /// Optional slot rendered above the books. Defaults to the live reading
  /// sessions banner and the Bible-study quiz card when [user] is given.
  final Widget? header;

  const BibleHomeScreen({super.key, this.user, this.header});

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTabController(
          length: 2,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: BibleStyle.appBar(
              'الكتاب المقدس',
              actions: [
                IconButton(
                  tooltip: 'بحث',
                  icon: const Icon(Icons.search),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const BibleSearchScreen(),
                    ),
                  ),
                ),
              ],
            ),
            body: BibleDataBuilder(
              builder: (context, data) => _HomeBody(
                bible: data.bible,
                header:
                    header ??
                    (user == null
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              BibleSessionsBanner(user: user!),
                              const SizedBox(height: AppSpacing.md),
                              BibleQuizBanner(user: user!),
                            ],
                          )),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeBody extends StatefulWidget {
  final Bible bible;
  final Widget? header;
  const _HomeBody({required this.bible, this.header});

  @override
  State<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends State<_HomeBody> {
  BiblePassage? _last;
  Map<String, int> _read = const {};

  @override
  void initState() {
    super.initState();
    _refreshLast();
  }

  Future<void> _refreshLast() async {
    final l = await BiblePrefs.lastRead();
    final r = await BiblePrefs.readCounts(widget.bible.books.map((b) => b.id));
    if (mounted) {
      setState(() {
        _last = l;
        _read = r;
      });
    }
  }

  Future<void> _open(String bookId, int chapter) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BibleReaderScreen(bookId: bookId, chapter: chapter),
      ),
    );
    _refreshLast();
  }

  Future<void> _openBook(BibleBook book) async {
    if (book.chapters.length == 1) {
      return _open(book.id, book.chapters.first.number);
    }
    final n = await showChapterPicker(context, book);
    if (n != null) await _open(book.id, n);
  }

  /// Quick picks under the search bar (only those present in the asset).
  static const _suggestions = [
    ('مزمور ٢٣', 'PSA', 23),
    ('يوحنا ٣', 'JHN', 3),
    ('متى ٥', 'MAT', 5),
    ('التكوين ١', 'GEN', 1),
  ];

  @override
  Widget build(BuildContext context) {
    final ot = widget.bible.books
        .where((b) => b.testament == Testament.old)
        .toList();
    final nt = widget.bible.books
        .where((b) => b.testament == Testament.newT)
        .toList();
    final last = _last;
    final lastBook = last == null ? null : widget.bible.book(last.bookId);

    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchBar(context),
                const SizedBox(height: 10),
                _suggestionRow(),
                if (lastBook != null) ...[
                  const SizedBox(height: 16),
                  _continueCard(lastBook, last!.chapter),
                ],
                if (widget.header != null) ...[
                  const SizedBox(height: 16),
                  widget.header!,
                ],
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabsHeader(ot.length, nt.length),
        ),
      ],
      body: TabBarView(
        children: [
          _sections(ot, oldTestamentSections),
          _sections(nt, newTestamentSections),
        ],
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    return Material(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('bible-search'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BibleSearchScreen()),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.search, color: Stitch.aqua),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'ابحث في أسفار وآيات الكتاب المقدس…',
                  style: TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 14,
                    color: Stitch.inkMuted,
                  ),
                ),
              ),
              Icon(Icons.tune, color: Stitch.aqua, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _suggestionRow() {
    final present = {for (final b in widget.bible.books) b.id: b};
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          const Padding(
            padding: EdgeInsetsDirectional.only(end: 8),
            child: Center(
              child: Text(
                'اقتراحات:',
                style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
              ),
            ),
          ),
          for (final (label, id, ch) in _suggestions)
            if ((present[id]?.chapters.length ?? 0) >= ch)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ActionChip(
                  key: Key('bible-suggest-$id'),
                  avatar: const Icon(
                    Icons.auto_stories_outlined,
                    size: 14,
                    color: Stitch.gold,
                  ),
                  label: Text(label),
                  labelStyle: const TextStyle(
                    color: Stitch.ink,
                    fontSize: 12,
                    fontFamily: BibleStyle.uiFont,
                  ),
                  backgroundColor: Stitch.card,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  onPressed: () => _open(id, ch),
                ),
              ),
        ],
      ),
    );
  }

  Widget _continueCard(BibleBook book, int chapter) {
    final total = book.chapters.length;
    final read = _read[book.id] ?? 0;
    final title = book.id == 'PSA'
        ? 'المزمور ${toArabicDigits(chapter)}'
        : '${book.info.fullName} • الإصحاح ${toArabicDigits(chapter)}';
    return StitchCard(
      key: const Key('bible-continue'),
      highlighted: true,
      onTap: () => _open(book.id, chapter),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.bookmark_rounded, color: Stitch.gold, size: 20),
              SizedBox(width: 6),
              Text(
                'أكمل القراءة',
                style: TextStyle(
                  color: Stitch.gold,
                  fontWeight: FontWeight.bold,
                  fontFamily: BibleStyle.uiFont,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
              fontFamily: BibleStyle.uiFont,
            ),
          ),
          const SizedBox(height: 12),
          StitchProgress(
            value: total == 0 ? 0 : read / total,
            label:
                'قريت ${toArabicDigits(read)} من ${toArabicDigits(total)} ${book.id == 'PSA' ? 'مزمور' : 'أصحاح'}',
            trailing: total == 0 ? null : '${(read * 100 / total).round()}%',
            color: Stitch.gold,
          ),
          const SizedBox(height: 12),
          StitchButton(
            label: 'متابعة القراءة الآن',
            icon: Icons.arrow_back_rounded,
            gold: true,
            onPressed: () => _open(book.id, chapter),
          ),
        ],
      ),
    );
  }

  Widget _sections(List<BibleBook> books, List<BibleSection> sections) {
    final byId = {for (final b in books) b.id: b};
    final extra = unsectioned(books.map((b) => b.id), sections);
    final groups = [
      for (final s in sections)
        (
          s.title,
          [
            for (final id in s.bookIds)
              if (byId[id] != null) byId[id]!,
          ],
        ),
      if (extra.isNotEmpty) ('أسفار أخرى', [for (final id in extra) byId[id]!]),
    ].where((g) => g.$2.isNotEmpty);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
      children: [
        for (final (title, list) in groups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: Stitch.gold,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      fontFamily: BibleStyle.uiFont,
                    ),
                  ),
                ),
                Text(
                  '${toArabicDigits(list.length)} ${list.length > 10 || list.length < 3 ? 'سفر' : 'أسفار'}',
                  style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, c) {
              final cols = c.maxWidth > 520 ? 4 : 3;
              final w = (c.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final b in list) SizedBox(width: w, child: _bookTile(b)),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _bookTile(BibleBook b) {
    final total = b.chapters.length;
    final read = _read[b.id] ?? 0;
    final pct = total == 0 ? 0 : (read * 100 / total).round();
    final done = total > 0 && read >= total;
    return Material(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: Key('bible-book-${b.id}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openBook(b),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Column(
            children: [
              Text(
                b.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  fontFamily: BibleStyle.uiFont,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                done
                    ? 'تمت القراءة ✓'
                    : read > 0
                    ? '${toArabicDigits(pct)}٪ مقروء'
                    : b.isDeutero
                    ? 'قانوني ثانٍ'
                    : '${toArabicDigits(total)} ${b.id == 'PSA' ? 'مزمور' : 'إصحاح'}',
                style: TextStyle(
                  color: done || read > 0
                      ? Stitch.gold
                      : (b.isDeutero ? Stitch.aqua : Stitch.inkMuted),
                  fontSize: 11,
                  fontFamily: BibleStyle.uiFont,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  final int otCount;
  final int ntCount;
  _TabsHeader(this.otCount, this.ntCount);

  @override
  double get minExtent => 60;
  @override
  double get maxExtent => 60;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: const Color(0xF2003844),
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Container(
        decoration: BoxDecoration(
          color: Stitch.card,
          borderRadius: BorderRadius.circular(14),
        ),
        padding: const EdgeInsets.all(4),
        child: TabBar(
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: Stitch.gold.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Stitch.gold.withValues(alpha: 0.6)),
          ),
          labelColor: Stitch.gold,
          unselectedLabelColor: Stitch.inkMuted,
          labelStyle: const TextStyle(
            fontFamily: BibleStyle.uiFont,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
          tabs: [
            Tab(text: 'العهد القديم (${toArabicDigits(otCount)})'),
            Tab(text: 'العهد الجديد (${toArabicDigits(ntCount)})'),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabsHeader old) =>
      old.otCount != otCount || old.ntCount != ntCount;
}
