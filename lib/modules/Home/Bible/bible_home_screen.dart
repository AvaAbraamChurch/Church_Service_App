import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';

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
                    MaterialPageRoute(builder: (_) => const BibleSearchScreen()),
                  ),
                ),
              ],
            ),
            body: BibleDataBuilder(
              builder: (context, data) => _HomeBody(
                bible: data.bible,
                header: header ??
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

  @override
  void initState() {
    super.initState();
    _refreshLast();
  }

  Future<void> _refreshLast() async {
    final l = await BiblePrefs.lastRead();
    if (mounted) setState(() => _last = l);
  }

  Future<void> _open(String bookId, int chapter) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => BibleReaderScreen(bookId: bookId, chapter: chapter)),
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

  @override
  Widget build(BuildContext context) {
    final ot = widget.bible.books.where((b) => b.testament == Testament.old).toList();
    final nt = widget.bible.books.where((b) => b.testament == Testament.newT).toList();
    final last = _last;
    final lastBook = last == null ? null : widget.bible.book(last.bookId);

    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _searchBar(context),
                if (lastBook != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  _continueCard(lastBook, last!.chapter),
                ],
                if (widget.header != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  widget.header!,
                ],
                const SizedBox(height: AppSpacing.md),
              ],
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _TabsHeader(),
        ),
      ],
      body: Container(
        color: BibleStyle.page,
        child: TabBarView(
          children: [
            _bookList(ot),
            _bookList(nt),
          ],
        ),
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: AppRadius.card,
      elevation: 0,
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BibleSearchScreen()),
        ),
        child: const Padding(
          padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.lg, vertical: AppSpacing.md + 2),
          child: Row(
            children: [
              Icon(Icons.search, color: teal600),
              SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'ابحث بكلمة أو بشاهد… «يو ٣: ١٦»',
                  style: TextStyle(
                      fontFamily: BibleStyle.uiFont,
                      fontSize: 14,
                      color: AppColors.textOnLightMuted),
                ),
              ),
              Icon(Icons.tune, color: teal300, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _continueCard(BibleBook book, int chapter) {
    return Material(
      color: AppColors.accent,
      borderRadius: AppRadius.card,
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: () => _open(book.id, chapter),
        child: Padding(
          padding: AppSpacing.card,
          child: Row(
            children: [
              const Icon(Icons.bookmark_rounded, color: Colors.white, size: 28),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('تابع القراءة',
                        style: TextStyle(
                            fontFamily: BibleStyle.uiFont,
                            fontSize: 12,
                            color: Colors.white70)),
                    Text(
                      book.id == 'PSA'
                          ? 'المزمور ${toArabicDigits(chapter)}'
                          : '${book.name} ${toArabicDigits(chapter)}',
                      style: const TextStyle(
                          fontFamily: BibleStyle.uiFont,
                          fontSize: 16,
                          color: Colors.white),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_left, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bookList(List<BibleBook> books) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.sm, AppSpacing.lg, AppSpacing.huge),
      itemCount: books.length,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: Color(0x14000000)),
      itemBuilder: (context, i) {
        final b = books[i];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          leading: CircleAvatar(
            radius: 20,
            backgroundColor: b.isDeutero ? brown100 : teal50,
            child: Text(
              b.info.abbr.replaceAll(RegExp(r'[0-9]'), ''),
              style: TextStyle(
                fontFamily: BibleStyle.uiFont,
                fontSize: 12,
                color: b.isDeutero ? brown700 : teal700,
              ),
            ),
          ),
          title: Text(
            b.name,
            style: const TextStyle(
                fontFamily: BibleStyle.uiFont, fontSize: 15, color: teal900),
          ),
          subtitle: Text(
            '${toArabicDigits(b.chapters.length)} '
            '${b.id == 'PSA' ? 'مزمور' : 'أصحاح'}'
            '${b.isDeutero ? ' • قانوني ثانٍ' : ''}',
            style: const TextStyle(
                fontFamily: BibleStyle.uiFont,
                fontSize: 11,
                color: AppColors.textOnLightMuted),
          ),
          trailing: const Icon(Icons.chevron_left, color: teal300),
          onTap: () => _openBook(b),
        );
      },
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  @override
  double get minExtent => 48;
  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      decoration: const BoxDecoration(
        color: BibleStyle.page,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      child: const TabBar(
        labelColor: teal800,
        unselectedLabelColor: AppColors.textOnLightMuted,
        indicatorColor: AppColors.accentDark,
        labelStyle: TextStyle(fontFamily: BibleStyle.uiFont, fontSize: 14),
        tabs: [
          Tab(text: 'العهد القديم'),
          Tab(text: 'العهد الجديد'),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SliverPersistentHeaderDelegate oldDelegate) =>
      false;
}
