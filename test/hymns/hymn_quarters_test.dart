import 'package:church/modules/Home/Hymns/hymn_quarters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quarter names', () {
    expect(quarterLabel(0), 'الربع الأول');
    expect(quarterLabel(1), 'الربع الثاني');
    expect(quarterLabel(9), 'الربع العاشر');
    expect(quarterLabel(10), 'الربع الحادي عشر');
    expect(quarterLabel(19), 'الربع العشرون');
    expect(quarterLabel(24), 'الربع 25');
  });

  test('existing lyrics split at blank lines and line up by quarter', () {
    final q = splitQuarters(
      coptic: 'A1\nA2\n\nB1',
      arabized: 'a1\n\n b1 \n\nc1',
      arabic: null,
    );
    expect(q.length, 3);
    expect(q[0].coptic, 'A1\nA2');
    expect(q[1].arabized, 'b1');
    expect(q[2].coptic, '');
    expect(q[2].arabized, 'c1');
    expect(q[0].arabic, '');
  });

  test('saving joins quarters with a blank line; empties become null', () {
    final out = joinQuarters([
      const HymnQuarter(coptic: 'A1\n\n\nA2', arabic: 'ع1'),
      const HymnQuarter(),
      const HymnQuarter(coptic: 'B1', arabic: 'ع2'),
    ]);
    // blank lines inside a quarter are squeezed so it stays one quarter
    expect(out.coptic, 'A1\nA2\n\nB1');
    expect(out.arabic, 'ع1\n\nع2');
    expect(out.arabized, isNull);
  });

  test('a script missing in one quarter keeps the others aligned', () {
    final out = joinQuarters([
      const HymnQuarter(coptic: 'A', arabic: 'ع1'),
      const HymnQuarter(coptic: 'B', arabic: ''),
      const HymnQuarter(coptic: 'C', arabic: 'ع3'),
    ]);
    expect(out.coptic, 'A\n\nB\n\nC');
    expect(out.arabic, 'ع1\n\nع3');
    expect(
      quarterMismatch([
        const HymnQuarter(coptic: 'A', arabic: 'ع1'),
        const HymnQuarter(coptic: 'B', arabic: ''),
      ]),
      [1],
    );
  });

  test('one big block of lines can be split one quarter per N lines', () {
    final q = splitEvery(
      const HymnQuarter(
        coptic: 'c1\nc2\nc3\nc4\nc5',
        arabic: 'a1\na2\na3\na4\na5',
      ),
      2,
    );
    expect(q.map((x) => x.coptic), ['c1\nc2', 'c3\nc4', 'c5']);
    expect(q.map((x) => x.arabic), ['a1\na2', 'a3\na4', 'a5']);
  });
}
