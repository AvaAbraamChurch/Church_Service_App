import 'dart:collection';
import 'dart:math' as math;

/// ---------------------------------------------------------------------------
/// Offline visit route planning for servants ("افتقاد" / follow-up).
///
/// This file is PURE Dart — it deliberately has no Flutter or map-package
/// imports, so the algorithms can be unit-tested in isolation and reused
/// anywhere. The UI layer converts between [GeoCoord] and the map package's
/// LatLng at the boundary.
///
/// What it provides:
///   * [haversineMeters]      straight-line (great-circle) distance, offline.
///   * [buildDistanceMatrix]  complete weighted graph over a set of points.
///   * [dijkstra] / [aStar]   shortest PATH between two points on that graph.
///   * [planVisitOrder]       best ORDER to visit many homes (the servant's
///                            real problem — a Travelling-Salesman path).
///
/// Note on the algorithms: for a metric graph, the shortest path between two
/// homes is simply the direct edge, so [dijkstra]/[aStar] are exposed for the
/// point-to-point case and as a reusable primitive. The genuinely useful work
/// for planning a round of visits is [planVisitOrder], which solves an *open*
/// Travelling-Salesman path. For small rounds (<= [exactTspLimit] homes) it
/// runs an exact A* search over the visited-set state space with a
/// minimum-spanning-tree admissible heuristic, returning the provably optimal
/// order. For larger rounds it falls back to nearest-neighbour + 2-opt.
/// ---------------------------------------------------------------------------

/// A simple immutable geographic coordinate (decimal degrees).
class GeoCoord {
  final double lat;
  final double lng;

  const GeoCoord(this.lat, this.lng);

  @override
  bool operator ==(Object other) =>
      other is GeoCoord && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);

  @override
  String toString() => 'GeoCoord($lat, $lng)';
}

const double _earthRadiusMeters = 6371000.0;

double _deg2rad(double deg) => deg * (math.pi / 180.0);

/// Great-circle (haversine) distance between two coordinates, in metres.
/// Offline, no API needed. Accurate to well within the precision this app
/// cares about for ordering neighbourhood visits.
double haversineMeters(GeoCoord a, GeoCoord b) {
  final dLat = _deg2rad(b.lat - a.lat);
  final dLng = _deg2rad(b.lng - a.lng);
  final lat1 = _deg2rad(a.lat);
  final lat2 = _deg2rad(b.lat);

  final sinDLat = math.sin(dLat / 2);
  final sinDLng = math.sin(dLng / 2);
  final h = sinDLat * sinDLat + math.cos(lat1) * math.cos(lat2) * sinDLng * sinDLng;
  final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  return _earthRadiusMeters * c;
}

/// Builds a complete symmetric distance matrix (metres) over [points].
/// `matrix[i][j]` is the haversine distance between points i and j.
List<List<double>> buildDistanceMatrix(List<GeoCoord> points) {
  final n = points.length;
  final matrix = List.generate(n, (_) => List<double>.filled(n, 0.0));
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final d = haversineMeters(points[i], points[j]);
      matrix[i][j] = d;
      matrix[j][i] = d;
    }
  }
  return matrix;
}

/// A minimal binary min-heap keyed by double priority, carrying an int payload.
class _MinHeap {
  final List<double> _prio = <double>[];
  final List<int> _item = <int>[];

  bool get isEmpty => _item.isEmpty;

  void push(double prio, int item) {
    _prio.add(prio);
    _item.add(item);
    var i = _item.length - 1;
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_prio[parent] <= _prio[i]) break;
      _swap(i, parent);
      i = parent;
    }
  }

  /// Returns the item with the smallest priority and removes it.
  int pop() {
    final top = _item[0];
    final lastPrio = _prio.removeLast();
    final lastItem = _item.removeLast();
    if (_item.isNotEmpty) {
      _prio[0] = lastPrio;
      _item[0] = lastItem;
      var i = 0;
      final n = _item.length;
      while (true) {
        final l = 2 * i + 1;
        final r = 2 * i + 2;
        var smallest = i;
        if (l < n && _prio[l] < _prio[smallest]) smallest = l;
        if (r < n && _prio[r] < _prio[smallest]) smallest = r;
        if (smallest == i) break;
        _swap(i, smallest);
        i = smallest;
      }
    }
    return top;
  }

  void _swap(int a, int b) {
    final tp = _prio[a];
    _prio[a] = _prio[b];
    _prio[b] = tp;
    final ti = _item[a];
    _item[a] = _item[b];
    _item[b] = ti;
  }
}

/// Result of a point-to-point shortest-path search.
class PathResult {
  /// Node indices from start to goal (inclusive). Empty if goal unreachable.
  final List<int> path;

  /// Total path distance in metres. `double.infinity` if unreachable.
  final double distanceMeters;

  const PathResult(this.path, this.distanceMeters);

  bool get isReachable => path.isNotEmpty && distanceMeters.isFinite;
}

/// Dijkstra shortest path over a weighted adjacency matrix.
///
/// [weights] must be square; `weights[i][j] < 0` (or infinite/NaN) means "no
/// edge". A complete haversine matrix from [buildDistanceMatrix] has an edge
/// between every pair, but Dijkstra also works on a sparse hand-built graph.
PathResult dijkstra(List<List<double>> weights, int start, int goal) {
  final n = weights.length;
  final dist = List<double>.filled(n, double.infinity);
  final prev = List<int>.filled(n, -1);
  final settled = List<bool>.filled(n, false);
  dist[start] = 0.0;

  final heap = _MinHeap()..push(0.0, start);
  while (!heap.isEmpty) {
    final u = heap.pop();
    if (settled[u]) continue;
    settled[u] = true;
    if (u == goal) break;
    for (var v = 0; v < n; v++) {
      if (v == u) continue;
      final w = weights[u][v];
      if (w.isNaN || w.isInfinite || w < 0) continue; // no edge
      final nd = dist[u] + w;
      if (nd < dist[v]) {
        dist[v] = nd;
        prev[v] = u;
        heap.push(nd, v);
      }
    }
  }
  return _reconstruct(prev, dist, start, goal);
}

/// A* shortest path over a weighted adjacency matrix, using straight-line
/// haversine distance to the goal as an admissible heuristic. Because the
/// heuristic never overestimates real edge distance, A* returns the same
/// optimal path as Dijkstra, usually expanding fewer nodes.
PathResult aStar(
  List<GeoCoord> coords,
  List<List<double>> weights,
  int start,
  int goal,
) {
  final n = weights.length;
  final gScore = List<double>.filled(n, double.infinity);
  final prev = List<int>.filled(n, -1);
  final closed = List<bool>.filled(n, false);
  gScore[start] = 0.0;

  double h(int node) => haversineMeters(coords[node], coords[goal]);

  final heap = _MinHeap()..push(h(start), start);
  while (!heap.isEmpty) {
    final u = heap.pop();
    if (closed[u]) continue;
    closed[u] = true;
    if (u == goal) break;
    for (var v = 0; v < n; v++) {
      if (v == u) continue;
      final w = weights[u][v];
      if (w.isNaN || w.isInfinite || w < 0) continue;
      final tentative = gScore[u] + w;
      if (tentative < gScore[v]) {
        gScore[v] = tentative;
        prev[v] = u;
        heap.push(tentative + h(v), v);
      }
    }
  }
  return _reconstruct(prev, gScore, start, goal);
}

PathResult _reconstruct(
  List<int> prev,
  List<double> dist,
  int start,
  int goal,
) {
  if (!dist[goal].isFinite) return const PathResult(<int>[], double.infinity);
  final path = <int>[];
  var cur = goal;
  while (cur != -1) {
    path.add(cur);
    if (cur == start) break;
    cur = prev[cur];
  }
  if (path.isEmpty || path.last != start) {
    return const PathResult(<int>[], double.infinity);
  }
  return PathResult(path.reversed.toList(), dist[goal]);
}

/// Result of planning a round of visits.
class TourResult {
  /// The order to visit [homes], as indices into the ORIGINAL homes list the
  /// caller passed to [planVisitOrder]. First element is the first home to
  /// visit after leaving the start point.
  final List<int> orderedHomeIndices;

  /// Total travelled distance in metres, including start -> first home, each
  /// leg, and (only if `returnToStart` was true) last home -> start.
  final double distanceMeters;

  /// True when the order is proven optimal (exact A* search was used);
  /// false when a heuristic (nearest-neighbour + 2-opt) produced it.
  final bool isOptimal;

  const TourResult(this.orderedHomeIndices, this.distanceMeters, this.isOptimal);
}

/// Rounds up to which the exact optimal search is used. 2^12 * 12 states is
/// comfortably fast; beyond this the heuristic keeps the UI responsive.
const int exactTspLimit = 12;

/// Plans the best ORDER for a servant to visit a set of [homes], starting from
/// [start] (e.g. the church, or the servant's chosen starting pin).
///
/// This is an *open* Travelling-Salesman path by default (the servant does not
/// need to come back to the start). Set [returnToStart] to close it into a
/// loop back to [start].
///
/// Returns a [TourResult] whose `orderedHomeIndices` index into [homes].
TourResult planVisitOrder({
  required GeoCoord start,
  required List<GeoCoord> homes,
  bool returnToStart = false,
}) {
  if (homes.isEmpty) {
    return const TourResult(<int>[], 0.0, true);
  }
  if (homes.length == 1) {
    final d = haversineMeters(start, homes[0]) +
        (returnToStart ? haversineMeters(homes[0], start) : 0.0);
    return TourResult(<int>[0], d, true);
  }

  // points[0] = start; points[i+1] = homes[i].
  final points = <GeoCoord>[start, ...homes];
  final dist = buildDistanceMatrix(points);

  if (homes.length <= exactTspLimit) {
    return _exactTsp(dist, homes.length, returnToStart);
  }
  return _heuristicTsp(dist, homes.length, returnToStart);
}

/// Exact open/closed TSP via A* over (currentPoint, visitedHomesMask) states.
/// Heuristic = MST over the current node plus all still-unvisited homes, a
/// well-known admissible lower bound on the remaining path length.
TourResult _exactTsp(List<List<double>> dist, int homeCount, bool returnToStart) {
  final fullMask = (1 << homeCount) - 1;

  // A state is encoded as: current * (fullMask + 1) + mask.
  // current: 0 = start, otherwise homeIndex + 1.
  int encode(int current, int mask) => current * (fullMask + 1) + mask;

  final gScore = HashMap<int, double>();
  final cameFrom = HashMap<int, int>(); // state -> previous state
  final startState = encode(0, 0);
  gScore[startState] = 0.0;

  final heap = _MinHeap()
    ..push(_mstHeuristic(dist, 0, 0, homeCount, fullMask, returnToStart), startState);

  int? goalState;
  while (!heap.isEmpty) {
    final state = heap.pop();
    final current = state ~/ (fullMask + 1);
    final mask = state % (fullMask + 1);
    final g = gScore[state]!;

    if (mask == fullMask) {
      goalState = state;
      break;
    }

    for (var j = 0; j < homeCount; j++) {
      final bit = 1 << j;
      if (mask & bit != 0) continue; // already visited home j
      final nextPoint = j + 1;
      final tentative = g + dist[current][nextPoint];
      final nextState = encode(nextPoint, mask | bit);
      final known = gScore[nextState];
      if (known == null || tentative < known) {
        gScore[nextState] = tentative;
        cameFrom[nextState] = state;
        final h =
            _mstHeuristic(dist, nextPoint, mask | bit, homeCount, fullMask, returnToStart);
        heap.push(tentative + h, nextState);
      }
    }
  }

  // Reconstruct the visiting order from the goal state.
  final order = <int>[];
  var s = goalState!;
  var total = gScore[goalState]!;
  while (s != startState) {
    final current = s ~/ (fullMask + 1);
    order.add(current - 1); // back to home index
    s = cameFrom[s]!;
  }
  final ordered = order.reversed.toList();

  if (returnToStart && ordered.isNotEmpty) {
    total += dist[ordered.last + 1][0];
  }
  return TourResult(ordered, total, true);
}

/// MST (Prim) over {current point} ∪ {unvisited homes}, as an admissible
/// heuristic for the remaining open path. Returns 0 when nothing remains.
double _mstHeuristic(
  List<List<double>> dist,
  int currentPoint,
  int mask,
  int homeCount,
  int fullMask,
  bool returnToStart,
) {
  // Collect point indices still to connect: the current node + unvisited homes.
  final nodes = <int>[currentPoint];
  for (var j = 0; j < homeCount; j++) {
    if (mask & (1 << j) == 0) nodes.add(j + 1);
  }
  // For a closed tour the servant must also return to the start, so the start
  // point belongs in the set the heuristic spans. This keeps the estimate an
  // admissible lower bound that, at a full-visited state, equals exactly the
  // remaining return edge — which is what makes the A* result optimal.
  if (returnToStart && currentPoint != 0) nodes.add(0);
  if (nodes.length <= 1) return 0.0;

  final inTree = List<bool>.filled(nodes.length, false);
  final minEdge = List<double>.filled(nodes.length, double.infinity);
  minEdge[0] = 0.0;
  var total = 0.0;
  for (var it = 0; it < nodes.length; it++) {
    var u = -1;
    var best = double.infinity;
    for (var i = 0; i < nodes.length; i++) {
      if (!inTree[i] && minEdge[i] < best) {
        best = minEdge[i];
        u = i;
      }
    }
    if (u == -1) break;
    inTree[u] = true;
    total += best;
    for (var v = 0; v < nodes.length; v++) {
      if (inTree[v]) continue;
      final w = dist[nodes[u]][nodes[v]];
      if (w < minEdge[v]) minEdge[v] = w;
    }
  }
  return total;
}

/// Nearest-neighbour construction improved by 2-opt. Used for large rounds
/// where exact search would be slow. Not guaranteed optimal, but in practice
/// within a few percent of it for neighbourhood-scale visit lists.
TourResult _heuristicTsp(
  List<List<double>> dist,
  int homeCount,
  bool returnToStart,
) {
  // Nearest neighbour from the start point (point index 0).
  final visited = List<bool>.filled(homeCount, false);
  final order = <int>[];
  var currentPoint = 0;
  for (var step = 0; step < homeCount; step++) {
    var best = -1;
    var bestD = double.infinity;
    for (var j = 0; j < homeCount; j++) {
      if (visited[j]) continue;
      final d = dist[currentPoint][j + 1];
      if (d < bestD) {
        bestD = d;
        best = j;
      }
    }
    visited[best] = true;
    order.add(best);
    currentPoint = best + 1;
  }

  _twoOpt(order, dist, returnToStart);

  return TourResult(order, _tourLength(order, dist, returnToStart), false);
}

/// In-place 2-opt improvement of a home-index [order].
void _twoOpt(List<int> order, List<List<double>> dist, bool returnToStart) {
  final n = order.length;
  if (n < 3) return;
  var improved = true;
  var guard = 0;
  while (improved && guard < 60) {
    improved = false;
    guard++;
    for (var i = 0; i < n - 1; i++) {
      for (var k = i + 1; k < n; k++) {
        final before = _tourLength(order, dist, returnToStart);
        // Reverse segment [i..k].
        _reverse(order, i, k);
        final after = _tourLength(order, dist, returnToStart);
        if (after + 1e-6 < before) {
          improved = true;
        } else {
          _reverse(order, i, k); // revert
        }
      }
    }
  }
}

void _reverse(List<int> list, int i, int k) {
  while (i < k) {
    final t = list[i];
    list[i] = list[k];
    list[k] = t;
    i++;
    k--;
  }
}

/// Total length of visiting [order] (home indices) from start point 0, plus
/// the return leg when [returnToStart].
double _tourLength(List<int> order, List<List<double>> dist, bool returnToStart) {
  if (order.isEmpty) return 0.0;
  var total = dist[0][order.first + 1]; // start -> first home
  for (var i = 0; i < order.length - 1; i++) {
    total += dist[order[i] + 1][order[i + 1] + 1];
  }
  if (returnToStart) {
    total += dist[order.last + 1][0];
  }
  return total;
}

/// Formats a metre distance for display (e.g. "820 م" / "3.4 كم").
String formatDistanceArabic(double meters) {
  if (meters < 1000) {
    return '${meters.round()} م';
  }
  final km = meters / 1000.0;
  return '${km.toStringAsFixed(km >= 10 ? 0 : 1)} كم';
}
