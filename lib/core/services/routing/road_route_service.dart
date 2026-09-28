import 'dart:convert';

import 'package:church/core/services/routing/visit_route_config.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A road-following route: the polyline to draw on the map plus the real
/// driving distance and time returned by the routing server.
class RoadRoute {
  /// Ordered points that trace the actual roads (dense — many points).
  final List<LatLng> geometry;

  /// Real driving distance along roads, in metres.
  final double distanceMeters;

  /// Estimated driving time, in seconds.
  final double durationSeconds;

  const RoadRoute({
    required this.geometry,
    required this.distanceMeters,
    required this.durationSeconds,
  });
}

/// Fetches real road geometry between an ordered list of stops using an OSRM
/// server (see [VisitRouteConfig.osrmBaseUrl]). No API key required.
///
/// This needs network. Callers should treat a null result as "couldn't reach
/// the routing server" and fall back to drawing straight lines.
class RoadRouteService {
  final String baseUrl;
  final String profile;
  final http.Client _client;

  RoadRouteService({String? baseUrl, String? profile, http.Client? client})
      : baseUrl = baseUrl ?? VisitRouteConfig.osrmBaseUrl,
        profile = profile ?? VisitRouteConfig.osrmProfile,
        _client = client ?? http.Client();

  /// Requests a driving route that visits [orderedStops] in the given order.
  /// Returns null on any network/parse error or if fewer than two stops.
  Future<RoadRoute?> fetchRoute(
    List<LatLng> orderedStops, {
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (orderedStops.length < 2) return null;

    // OSRM expects "lon,lat;lon,lat;..." (longitude first).
    final coords = orderedStops
        .map((p) => '${p.longitude},${p.latitude}')
        .join(';');
    final uri = Uri.parse(
      '$baseUrl/route/v1/$profile/$coords'
      '?overview=full&geometries=geojson&steps=false',
    );

    try {
      final res = await _client.get(uri).timeout(timeout);
      if (res.statusCode != 200) return null;

      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['code'] != 'Ok') return null;

      final routes = body['routes'] as List<dynamic>?;
      if (routes == null || routes.isEmpty) return null;

      final route = routes.first as Map<String, dynamic>;
      final geometry = route['geometry'] as Map<String, dynamic>?;
      final coordinates = geometry?['coordinates'] as List<dynamic>?;
      if (coordinates == null || coordinates.isEmpty) return null;

      final points = <LatLng>[];
      for (final c in coordinates) {
        // GeoJSON is [longitude, latitude].
        final lon = (c[0] as num).toDouble();
        final lat = (c[1] as num).toDouble();
        points.add(LatLng(lat, lon));
      }

      return RoadRoute(
        geometry: points,
        distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0.0,
        durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0.0,
      );
    } catch (_) {
      // Offline, timeout, server error, or unexpected payload — caller
      // falls back to straight lines.
      return null;
    }
  }

  void dispose() => _client.close();
}

/// Formats a driving duration for display (e.g. "8 د" / "1 س 12 د").
String formatDurationArabic(double seconds) {
  final totalMinutes = (seconds / 60).round();
  if (totalMinutes < 60) return '$totalMinutes د';
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  return m == 0 ? '$h س' : '$h س $m د';
}
