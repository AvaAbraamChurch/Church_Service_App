import '../family_scope.dart';
import '../user/user_model.dart';
import 'nogm_models.dart';

/// One line of the class ranking.
class NogmRankRow {
  final UserModel child;
  final int stars;
  final bool starReached;

  /// 1-based; children with the same stars share a rank (1, 2, 2, 4).
  final int rank;
  const NogmRankRow({
    required this.child,
    required this.stars,
    required this.starReached,
    required this.rank,
  });
}

/// Ranks [children] by star points (more first, then by name). A child with
/// no progress document counts as 0 stars.
List<NogmRankRow> rankChildren(
  List<UserModel> children,
  Map<String, NogmProgress> progressByUser,
) {
  final entries =
      [
        for (final c in children)
          (
            child: c,
            stars: progressByUser[c.id]?.starPoints ?? 0,
            reached: progressByUser[c.id]?.starReached ?? false,
          ),
      ]..sort((a, b) {
        final byStars = b.stars.compareTo(a.stars);
        return byStars != 0
            ? byStars
            : a.child.fullName.compareTo(b.child.fullName);
      });
  final rows = <NogmRankRow>[];
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    final rank = i > 0 && entries[i - 1].stars == e.stars
        ? rows[i - 1].rank
        : i + 1;
    rows.add(
      NogmRankRow(
        child: e.child,
        stars: e.stars,
        starReached: e.reached,
        rank: rank,
      ),
    );
  }
  return rows;
}

/// One family's own ranking.
class NogmFamilyBoard {
  final FamilyScope family;
  final List<NogmRankRow> rows;
  const NogmFamilyBoard(this.family, this.rows);
}

/// Splits [children] into their families (class + gender) and ranks each
/// family on its own. Families are ordered by class, boys before girls.
List<NogmFamilyBoard> familyBoards(
  List<UserModel> children,
  Map<String, NogmProgress> progressByUser,
) {
  final byFamily = <FamilyScope, List<UserModel>>{};
  for (final c in children) {
    byFamily.putIfAbsent(FamilyScope.ofUser(c), () => []).add(c);
  }
  final families = byFamily.keys.toList()
    ..sort((a, b) {
      final byClass = a.userClass.compareTo(b.userClass);
      if (byClass != 0) return byClass;
      // 'M' (بنين) before 'F' (بنات).
      return b.userGender.compareTo(a.userGender);
    });
  return [
    for (final f in families)
      NogmFamilyBoard(f, rankChildren(byFamily[f]!, progressByUser)),
  ];
}

/// The season's podium across every family: everyone ranked 1–3 overall
/// (ties at a place are all kept). Children with no stars are left out.
List<NogmRankRow> overallTop3(
  List<UserModel> children,
  Map<String, NogmProgress> progressByUser,
) =>
    rankChildren(children, progressByUser)
        .where((r) => r.rank <= 3 && r.stars > 0)
        .toList();

/// Whether [season] is over at [now]: past its end date, or — with no end
/// date — once the admin switched it off.
bool seasonEnded(NogmSeason season, DateTime now) => season.endsAt != null
    ? now.isAfter(season.endsAt!)
    : !season.isActive;
