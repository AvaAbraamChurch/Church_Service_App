import 'dart:math';

import 'package:church/core/services/routing/route_planner.dart';
import 'package:flutter_test/flutter_test.dart';

/// Brute-force optimal open/closed tour length starting at points[0] and
/// visiting every home. Used as the ground truth the exact planner must match.
double _brute(List<List<double>> d, int homeCount, bool ret) {
  double best = double.infinity;
  void perm(List<int> cur, List<int> rem) {
    if (rem.isEmpty) {
      double t = d[0][cur[0] + 1];
      for (var i = 0; i < cur.length - 1; i++) {
        t += d[cur[i] + 1][cur[i + 1] + 1];
      }
      if (ret) t += d[cur.last + 1][0];
      if (t < best) best = t;
      return;
    }
    for (var i = 0; i < rem.length; i++) {
      final nr = [...rem]..removeAt(i);
      perm([...cur, rem[i]], nr);
    }
  }

  perm(<int>[], List<int>.generate(homeCount, (i) => i));
  return best;
}

void main() {
  group('haversineMeters', () {
    test('one degree of latitude is about 111 km', () {
      final d = haversineMeters(const GeoCoord(0, 0), const GeoCoord(1, 0));
      expect((d - 111195).abs() < 500, isTrue);
    });

    test('identical points are zero', () {
      expect(
        haversineMeters(const GeoCoord(30, 31), const GeoCoord(30, 31)),
        0.0,
      );
    });

    test('Cairo to Alexandria is roughly 180 km', () {
      final d = haversineMeters(
        const GeoCoord(30.0444, 31.2357),
        const GeoCoord(31.2001, 29.9187),
      );
      expect(d > 170000 && d < 200000, isTrue);
    });
  });

  group('Dijkstra and A*', () {
    test('agree with each other and pick the direct edge on a metric graph',
        () {
      final rnd = Random(42);
      for (var t = 0; t < 30; t++) {
        final n = 4 + rnd.nextInt(8);
        final pts = List.generate(
          n,
          (_) => GeoCoord(30 + rnd.nextDouble(), 31 + rnd.nextDouble()),
        );
        final m = buildDistanceMatrix(pts);
        final s = rnd.nextInt(n);
        var g = rnd.nextInt(n);
        if (g == s) g = (g + 1) % n;

        final dj = dijkstra(m, s, g);
        final as = aStar(pts, m, s, g);

        expect((dj.distanceMeters - as.distanceMeters).abs() < 1e-6, isTrue);
        expect((dj.distanceMeters - m[s][g]).abs() < 1e-6, isTrue);
        expect(dj.path.first, s);
        expect(dj.path.last, g);
      }
    });

    test('honours a sparse hand-built graph (no direct edge)', () {
      // 0 -- 1 -- 2, with a long direct 0->2 edge; shortest 0->2 goes via 1.
      final w = [
        [0.0, 10.0, 100.0],
        [10.0, 0.0, 10.0],
        [100.0, 10.0, 0.0],
      ];
      // Remove the direct 0<->2 edge.
      w[0][2] = -1;
      w[2][0] = -1;
      final r = dijkstra(w, 0, 2);
      expect(r.path, [0, 1, 2]);
      expect(r.distanceMeters, 20.0);
    });
  });

  group('planVisitOrder — exact optimality', () {
    test('open path matches brute force for small rounds', () {
      final rnd = Random(7);
      for (var t = 0; t < 40; t++) {
        final homeCount = 3 + rnd.nextInt(5); // 3..7 -> exact search
        final start = GeoCoord(30 + rnd.nextDouble(), 31 + rnd.nextDouble());
        final homes = List.generate(
          homeCount,
          (_) => GeoCoord(30 + rnd.nextDouble(), 31 + rnd.nextDouble()),
        );
        final res = planVisitOrder(start: start, homes: homes);
        final d = buildDistanceMatrix([start, ...homes]);
        final opt = _brute(d, homeCount, false);

        expect((res.distanceMeters - opt).abs() < 1e-3, isTrue,
            reason: 'n=$homeCount got ${res.distanceMeters} want $opt');
        expect(res.isOptimal, isTrue);
        expect(res.orderedHomeIndices.toSet().length, homeCount);
      }
    });

    test('closed loop matches brute force for small rounds', () {
      final rnd = Random(11);
      for (var t = 0; t < 30; t++) {
        final homeCount = 3 + rnd.nextInt(4);
        final start = GeoCoord(30 + rnd.nextDouble(), 31 + rnd.nextDouble());
        final homes = List.generate(
          homeCount,
          (_) => GeoCoord(30 + rnd.nextDouble(), 31 + rnd.nextDouble()),
        );
        final res =
            planVisitOrder(start: start, homes: homes, returnToStart: true);
        final d = buildDistanceMatrix([start, ...homes]);
        final opt = _brute(d, homeCount, true);
        expect((res.distanceMeters - opt).abs() < 1e-3, isTrue,
            reason: 'n=$homeCount got ${res.distanceMeters} want $opt');
      }
    });

    test('orders collinear homes nearest-first', () {
      final res = planVisitOrder(
        start: const GeoCoord(0, 0),
        homes: [
          const GeoCoord(0, 3),
          const GeoCoord(0, 1),
          const GeoCoord(0, 2),
        ],
      );
      expect(res.orderedHomeIndices, [1, 2, 0]);
    });
  });

  group('planVisitOrder — heuristic and edge cases', () {
    test('large rounds fall back to a valid heuristic tour', () {
      final rnd = Random(99);
      final homes = List.generate(
        25,
        (_) => GeoCoord(30 + rnd.nextDouble(), 31 + rnd.nextDouble()),
      );
      final res =
          planVisitOrder(start: const GeoCoord(30.5, 31.5), homes: homes);
      expect(res.orderedHomeIndices.toSet().length, 25);
      expect(res.isOptimal, isFalse);
    });

    test('empty and single-home rounds', () {
      expect(
        planVisitOrder(start: const GeoCoord(0, 0), homes: const [])
            .orderedHomeIndices,
        isEmpty,
      );
      final one = planVisitOrder(
        start: const GeoCoord(0, 0),
        homes: const [GeoCoord(0, 1)],
      );
      expect(one.orderedHomeIndices, [0]);
    });
  });

  group('formatDistanceArabic', () {
    test('metres under a km', () {
      expect(formatDistanceArabic(820), '820 م');
    });
    test('kilometres', () {
      expect(formatDistanceArabic(3400), '3.4 كم');
      expect(formatDistanceArabic(15200), '15 كم');
    });
  });
}
