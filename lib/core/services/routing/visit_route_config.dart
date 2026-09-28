/// Configuration for visit ("الافتقاد") route planning.
///
/// EDIT [defaultLat] / [defaultLng] to your church's real coordinates. They
/// are used as:
///   * the default START point of a planned round of visits, and
///   * the initial map centre when a child has no pinned home yet.
///
/// Set to the church at 98 زين العابدين، أمبروز ومحرم بك، الإسكندرية.
/// Exact church coordinates (provided by the servant team). If the church
/// ever moves, tap "تغيير البداية" on the planner map, or edit these two numbers.
class VisitRouteConfig {
  VisitRouteConfig._();

  static const double defaultLat = 31.19170017893205;
  static const double defaultLng = 29.91693334134357;

  /// Display name for the start point in the planner UI.
  static const String startPointName = 'الكنيسة';

  /// Routing server used to draw the actual streets to WALK through and to
  /// report real walking distance/time (الافتقاد is done on foot). Default is
  /// the public FOSSGIS foot server (the same one openstreetmap.org uses for
  /// walking directions) — free, no API key, and it honours pedestrian paths
  /// and both directions of one-way streets, so it finds the short walk down
  /// زين العابدين instead of the long car loop. For production/heavy use,
  /// self-host OSRM (foot profile) and put its base URL here (no trailing
  /// slash). If unreachable, the planner falls back to straight lines.
  static const String osrmBaseUrl = 'https://routing.openstreetmap.de/routed-foot';

  /// OSRM profile in the request path. 'foot' for walking; use 'driving' only
  /// if you point [osrmBaseUrl] at a car-routing server.
  static const String osrmProfile = 'foot';
}
