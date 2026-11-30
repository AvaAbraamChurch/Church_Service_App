import 'package:cloud_firestore/cloud_firestore.dart';

/// «القداس»: a short liturgy explanation a servant/priest writes for the
/// children to read. Stored in `liturgyNotes/{id}`.
class LiturgyNote {
  /// Sections in the order of the liturgy; stored in the `tag` field.
  static const sections = <String>[
    'رفع البخور',
    'تقدمة الحمل',
    'قداس الكلمة',
    'قداس المؤمنين',
    'التناول والتوزيع',
    'عام',
  ];

  final String id;
  final String title;
  final String body;
  final String section;
  final String createdBy;
  final String authorName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const LiturgyNote({
    required this.id,
    required this.title,
    required this.body,
    required this.section,
    required this.createdBy,
    this.authorName = '',
    this.createdAt,
    this.updatedAt,
  });

  factory LiturgyNote.fromMap(String id, Map<String, dynamic> d) {
    DateTime? ts(Object? v) => v is Timestamp ? v.toDate() : null;
    final tag = (d['tag'] ?? '').toString();
    return LiturgyNote(
      id: id,
      title: (d['title'] ?? '').toString(),
      body: (d['body'] ?? '').toString(),
      section: sections.contains(tag) ? tag : sections.last,
      createdBy: (d['createdBy'] ?? '').toString(),
      authorName: (d['authorName'] ?? '').toString(),
      createdAt: ts(d['createdAt']),
      updatedAt: ts(d['updatedAt']),
    );
  }

  /// About 150 Arabic words a minute for a child.
  int get readingMinutes {
    final words = body.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return (words.length / 150).ceil().clamp(1, 60);
  }
}

/// Notes grouped by section, sections in liturgy order, oldest first inside.
Map<String, List<LiturgyNote>> groupLiturgyNotes(List<LiturgyNote> notes) {
  final out = <String, List<LiturgyNote>>{};
  for (final s in LiturgyNote.sections) {
    final inS = notes.where((n) => n.section == s).toList()
      ..sort(
        (a, b) => (a.createdAt ?? DateTime(3000)).compareTo(
          b.createdAt ?? DateTime(3000),
        ),
      );
    if (inS.isNotEmpty) out[s] = inS;
  }
  return out;
}
