import 'package:church/core/models/bible/bible_models.dart';
import 'package:church/core/repositories/bible_repository.dart';
import 'package:church/core/styles/app_dimens.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/utils/bible/arabic_text.dart';
import 'package:flutter/material.dart';

/// Visual tokens for scripture reading. The reading page is a calm, light
/// surface (long-form Arabic with tashkeel needs contrast and air), framed by
/// the app's teal chrome.
class BibleStyle {
  static const Color page = Color(0xFFFBFAF5); // warm off-white page
  static const Color text = Color(0xFF1F2A2E);
  static const Color verseNumber = brown500;
  static const Color highlight = Color(0x66D3A34E); // gold @ 40%
  static const Color selected = Color(0x2600B3B8); // teal @ 15%
  static const Color target = Color(0x33D3A34E);
  static const String uiFont = 'Alexandria';

  static PreferredSizeWidget appBar(
    String title, {
    List<Widget>? actions,
    Widget? titleWidget,
    PreferredSizeWidget? bottom,
  }) =>
      AppBar(
        title: titleWidget ??
            Text(title, style: const TextStyle(fontFamily: uiFont)),
        backgroundColor: teal700,
        foregroundColor: Colors.white,
        actions: actions,
        bottom: bottom,
      );

  BibleStyle._();
}

/// Loads the Bible once and shows a friendly loading / error state.
class BibleDataBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, BibleData data) builder;
  const BibleDataBuilder({super.key, required this.builder});

  @override
  State<BibleDataBuilder> createState() => _BibleDataBuilderState();
}

class _BibleDataBuilderState extends State<BibleDataBuilder> {
  late Future<BibleData> _future = BibleRepository.instance.load();

  @override
  Widget build(BuildContext context) {
    final ready = BibleRepository.instance.loaded;
    if (ready != null) return widget.builder(context, ready);
    return FutureBuilder<BibleData>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasData) return widget.builder(context, snap.data!);
        if (snap.hasError) {
          return BibleMessage(
            icon: Icons.error_outline,
            text: 'تعذر تحميل نص الكتاب المقدس',
            action: TextButton(
              onPressed: () => setState(() {
                _future = BibleRepository.instance.load();
              }),
              child: const Text('إعادة المحاولة',
                  style: TextStyle(fontFamily: BibleStyle.uiFont)),
            ),
          );
        }
        return const BibleMessage(
          icon: Icons.menu_book_rounded,
          text: 'جارِ تحميل الكتاب المقدس…',
          loading: true,
        );
      },
    );
  }
}

class BibleMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? subtext;
  final bool loading;
  final Widget? action;
  final bool onDark;

  const BibleMessage({
    super.key,
    required this.icon,
    required this.text,
    this.subtext,
    this.loading = false,
    this.action,
    this.onDark = true,
  });

  @override
  Widget build(BuildContext context) {
    final fg = onDark ? AppColors.textOnDark : AppColors.textOnLight;
    final muted = onDark ? AppColors.textOnDarkMuted : AppColors.textOnLightMuted;
    return Center(
      child: Padding(
        padding: AppSpacing.screen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: muted),
            const SizedBox(height: AppSpacing.lg),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontFamily: BibleStyle.uiFont, fontSize: 16, color: fg)),
            if (subtext != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(subtext!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontFamily: BibleStyle.uiFont, fontSize: 13, color: muted)),
            ],
            if (loading) ...[
              const SizedBox(height: AppSpacing.xl),
              CircularProgressIndicator(color: onDark ? Colors.white : teal500),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpacing.md),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Builds a verse as rich text: a small gold verse number followed by the
/// text, with optional highlighted ranges (search matches).
InlineSpan verseSpan({
  required int number,
  required String text,
  required double fontSize,
  List<(int, int)> highlights = const [],
  Color textColor = BibleStyle.text,
  bool showNumber = true,
}) {
  final base = TextStyle(fontSize: fontSize, height: 1.9, color: textColor);
  final children = <InlineSpan>[];
  if (showNumber) {
    children.add(TextSpan(
      text: '${toArabicDigits(number)} ',
      style: base.copyWith(
        fontSize: fontSize * 0.68,
        fontWeight: FontWeight.w700,
        color: BibleStyle.verseNumber,
      ),
    ));
  }
  var pos = 0;
  for (final (s, e) in highlights) {
    if (s < pos || e > text.length || s >= e) continue;
    if (s > pos) children.add(TextSpan(text: text.substring(pos, s)));
    children.add(TextSpan(
      text: text.substring(s, e),
      style: const TextStyle(
        backgroundColor: BibleStyle.highlight,
        fontWeight: FontWeight.w600,
      ),
    ));
    pos = e;
  }
  if (pos < text.length) children.add(TextSpan(text: text.substring(pos)));
  return TextSpan(style: base, children: children);
}

/// Bottom sheet grid of chapter numbers for [book]. Returns the chosen
/// chapter number (not index).
Future<int?> showChapterPicker(
  BuildContext context,
  BibleBook book, {
  int? current,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surfaceLight,
    shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheet),
    builder: (ctx) {
      final maxH = MediaQuery.of(ctx).size.height * 0.75;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: AppSpacing.md),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  '${book.info.fullName} — اختر الأصحاح',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: BibleStyle.uiFont,
                    fontSize: 16,
                    color: AppColors.textOnLight,
                  ),
                ),
              ),
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.xxl),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 64,
                    mainAxisSpacing: AppSpacing.sm,
                    crossAxisSpacing: AppSpacing.sm,
                  ),
                  itemCount: book.chapters.length,
                  itemBuilder: (_, i) {
                    final n = book.chapters[i].number;
                    final isCurrent = n == current;
                    return Material(
                      color: isCurrent ? teal500 : Colors.white,
                      borderRadius: AppRadius.button,
                      child: InkWell(
                        borderRadius: AppRadius.button,
                        onTap: () => Navigator.pop(ctx, n),
                        child: Center(
                          child: Text(
                            toArabicDigits(n),
                            style: TextStyle(
                              fontFamily: BibleStyle.uiFont,
                              fontSize: 16,
                              color: isCurrent ? Colors.white : teal900,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// "يوحنا ٣: ١٦" for a single verse.
String verseLabel(String bookId, int chapter, int verse) =>
    BiblePassage(bookId: bookId, chapter: chapter, verseStart: verse).label();
