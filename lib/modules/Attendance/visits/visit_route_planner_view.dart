import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/services/routing/road_route_service.dart';
import 'package:church/core/services/routing/route_planner.dart';
import 'package:church/core/services/routing/visit_route_config.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/modules/Attendance/visits/location_picker_view.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// Plans the best ORDER for a servant to visit a set of children's homes for
/// الافتقاد (follow-up), using the offline A*/TSP planner in
/// core/services/routing. Draws the resulting route on an OpenStreetMap map
/// and can hand off to the phone's Maps app for turn-by-turn navigation.
class VisitRoutePlannerView extends StatefulWidget {
  /// Candidate children the current servant may visit (already filtered by
  /// class/gender upstream). Only those with a pinned home can be routed.
  final List<UserModel> children;
  final UserModel? currentUser;

  const VisitRoutePlannerView({
    super.key,
    required this.children,
    required this.currentUser,
  });

  @override
  State<VisitRoutePlannerView> createState() => _VisitRoutePlannerViewState();
}

class _VisitRoutePlannerViewState extends State<VisitRoutePlannerView> {
  final MapController _mapController = MapController();

  // Local, mutable copy so a child's coordinates update in place after the
  // servant pins a home from this screen.
  late List<UserModel> _children;
  final Set<String> _selectedIds = <String>{};

  LatLng _start = const LatLng(
    VisitRouteConfig.defaultLat,
    VisitRouteConfig.defaultLng,
  );
  bool _returnToStart = false;
  bool _movingStart = false;

  bool _planned = false;
  TourResult? _result;
  List<UserModel> _orderedHomes = <UserModel>[];

  final RoadRouteService _roadService = RoadRouteService();
  RoadRoute? _road;
  bool _loadingRoad = false;
  bool _roadFailed = false;

  @override
  void initState() {
    super.initState();
    _children = List<UserModel>.from(widget.children);
    // Pre-select every child that already has a location.
    for (final c in _children) {
      if (c.hasLocation) _selectedIds.add(c.id);
    }
  }

  List<UserModel> get _withLocation =>
      _children.where((c) => c.hasLocation).toList();
  List<UserModel> get _withoutLocation =>
      _children.where((c) => !c.hasLocation).toList();

  List<UserModel> get _selectedHomes => _children
      .where((c) => _selectedIds.contains(c.id) && c.hasLocation)
      .toList();

  Future<void> _pinHome(UserModel child) async {
    final result = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(builder: (_) => LocationPickerView(child: child)),
    );
    if (result == null) return;
    setState(() {
      final idx = _children.indexWhere((c) => c.id == child.id);
      if (idx != -1) {
        _children[idx] = _children[idx].copyWith(
          latitude: result.latitude,
          longitude: result.longitude,
        );
        _selectedIds.add(child.id);
      }
    });
  }

  void _plan() {
    final homes = _selectedHomes;
    if (homes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اختر منزلاً واحداً على الأقل لتخطيط المسار'),
        ),
      );
      return;
    }
    final coords = homes
        .map((c) => GeoCoord(c.latitude!, c.longitude!))
        .toList();
    final res = planVisitOrder(
      start: GeoCoord(_start.latitude, _start.longitude),
      homes: coords,
      returnToStart: _returnToStart,
    );
    setState(() {
      _result = res;
      _orderedHomes = res.orderedHomeIndices.map((i) => homes[i]).toList();
      _planned = true;
      _road = null;
      _roadFailed = false;
    });
    _fitToRoute();
    _fetchRoad();
  }

  @override
  void dispose() {
    _roadService.dispose();
    super.dispose();
  }

  /// Fetches the real road geometry (and driving distance/time) for the
  /// currently planned order and redraws. Silent, best-effort: on failure the
  /// map keeps the straight-line route.
  Future<void> _fetchRoad() async {
    final stops = _routePoints();
    if (stops.length < 2) return;
    setState(() {
      _loadingRoad = true;
      _roadFailed = false;
    });
    final road = await _roadService.fetchRoute(stops);
    if (!mounted) return;
    setState(() {
      _road = road;
      _loadingRoad = false;
      _roadFailed = road == null;
    });
    _fitToRoute();
  }

  void _fitToRoute() {
    final pts = _road?.geometry ?? _routePoints();
    if (pts.length < 2) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(pts),
          padding: const EdgeInsets.all(48),
        ),
      );
    });
  }

  List<LatLng> _routePoints() {
    final pts = <LatLng>[_start];
    for (final h in _orderedHomes) {
      pts.add(LatLng(h.latitude!, h.longitude!));
    }
    if (_returnToStart && _orderedHomes.isNotEmpty) pts.add(_start);
    return pts;
  }

  Future<void> _openInMaps() async {
    if (_orderedHomes.isEmpty) return;
    final homePts = _orderedHomes
        .map((h) => '${h.latitude},${h.longitude}')
        .toList();

    final origin = '${_start.latitude},${_start.longitude}';
    final String destination;
    final List<String> waypoints;
    if (_returnToStart) {
      destination = origin;
      waypoints = homePts;
    } else {
      destination = homePts.last;
      waypoints = homePts.sublist(0, homePts.length - 1);
    }

    final buffer = StringBuffer(
      'https://www.google.com/maps/dir/?api=1'
      '&origin=$origin&destination=$destination&travelmode=walking',
    );
    if (waypoints.isNotEmpty) {
      buffer.write('&waypoints=${waypoints.join('|')}');
    }
    final uri = Uri.parse(buffer.toString());
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذّر فتح تطبيق الخرائط')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: StitchPageHeader(
        title: 'خطة الافتقاد',
        subtitle: 'رتّب زيارات البيوت في أقصر طريق',
        icon: Icons.route_rounded,
        actions: [
          if (_planned)
            IconButton(
              tooltip: 'تعديل الاختيار',
              icon: const Icon(Icons.edit_location_alt, color: Colors.white),
              onPressed: () => setState(() => _planned = false),
            ),
        ],
      ),
      body: _planned ? _buildResults() : _buildSelection(),
      floatingActionButton: _planned ? null : _buildPlanFab(),
    );
  }

  Widget _buildPlanFab() {
    final count = _selectedHomes.length;
    return FloatingActionButton.extended(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      onPressed: count == 0 ? null : _plan,
      backgroundColor: count == 0 ? Colors.white24 : Stitch.gold,
      icon: Icon(
        Icons.route,
        color: count == 0 ? Colors.white70 : Stitch.ground,
      ),
      label: Text(
        'خطط المسار ($count)',
        style: TextStyle(
          color: count == 0 ? Colors.white70 : Stitch.ground,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Selection phase
  // ---------------------------------------------------------------------------
  Widget _buildSelection() {
    final withLoc = _withLocation;
    final withoutLoc = _withoutLocation;
    return Column(
      children: [
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.church, color: Stitch.aqua),
                  const SizedBox(width: 8),
                  Text(
                    'نقطة البداية: ${VisitRouteConfig.startPointName}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'يمكنك تغيير نقطة البداية بالضغط على الخريطة بعد التخطيط.',
                style: TextStyle(
                  color: Stitch.inkMuted,
                  fontSize: 12,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'العودة إلى نقطة البداية في النهاية',
                  style: TextStyle(color: Colors.white, fontSize: 14),
                ),
                value: _returnToStart,
                activeColor: Stitch.gold,
                onChanged: (v) => setState(() => _returnToStart = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: (withLoc.isEmpty && withoutLoc.isEmpty)
              ? const Center(
                  child: Text(
                    'لا يوجد أطفال في خدمتك لعرضهم',
                    style: TextStyle(color: AppColors.textOnDark),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    if (withLoc.isNotEmpty)
                      _sectionLabel('منازل محددة (${withLoc.length})'),
                    ...withLoc.map(_selectableTile),
                    if (withoutLoc.isNotEmpty)
                      _sectionLabel(
                        'بحاجة إلى تحديد الموقع (${withoutLoc.length})',
                      ),
                    ...withoutLoc.map(_needsLocationTile),
                    const SizedBox(height: 90),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Text(
      text,
      style: const TextStyle(
        color: AppColors.textOnDark,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _selectableTile(UserModel child) {
    final selected = _selectedIds.contains(child.id);
    return Card(
      color: Stitch.card,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: CheckboxListTile(
        value: selected,
        activeColor: Stitch.gold,
        title: Text(
          child.fullName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          child.address?.isNotEmpty == true ? child.address! : 'موقع محدد ✓',
          style: const TextStyle(
            color: Stitch.inkMuted,
            fontSize: 12,
          ),
        ),
        secondary: IconButton(
          tooltip: 'تعديل الموقع',
          icon: const Icon(Icons.edit_location_alt, color: Stitch.aqua),
          onPressed: () => _pinHome(child),
        ),
        onChanged: (v) => setState(() {
          if (v == true) {
            _selectedIds.add(child.id);
          } else {
            _selectedIds.remove(child.id);
          }
        }),
      ),
    );
  }

  Widget _needsLocationTile(UserModel child) {
    return Card(
      color: Stitch.card,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: const Icon(Icons.location_off, color: Color(0xFFFFB74D)),
        title: Text(
          child.fullName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: const Text(
          'لم يتم تحديد موقع المنزل بعد',
          style: TextStyle(color: Stitch.inkMuted, fontSize: 12),
        ),
        trailing: TextButton.icon(
          icon: const Icon(Icons.add_location_alt, color: Stitch.aqua),
          label: const Text(
            'تحديد',
            style: TextStyle(color: Stitch.aqua),
          ),
          onPressed: () => _pinHome(child),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Results phase
  // ---------------------------------------------------------------------------
  Widget _buildResults() {
    final res = _result!;
    return Column(
      children: [
        Expanded(child: _buildMap()),
        Container(
          color: Stitch.card,
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    res.isOptimal ? Icons.verified : Icons.route,
                    color: res.isOptimal ? AppColors.success : AppColors.info,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      res.isOptimal ? 'أفضل ترتيب (مثالي)' : 'ترتيب تقريبي',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  _distanceLabel(res),
                ],
              ),
              _roadStatusLine(),
              if (_movingStart)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'اضغط على الخريطة لتحديد نقطة البداية الجديدة',
                    style: TextStyle(color: Color(0xFF81D4FA), fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 150,
          child: Container(
            color: Stitch.card,
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: _orderedHomes.length,
              itemBuilder: (context, i) => _orderTile(i),
            ),
          ),
        ),
        _buildResultActions(),
      ],
    );
  }

  Widget _distanceLabel(TourResult res) {
    if (_road != null) {
      return Text(
        '${formatDistanceArabic(_road!.distanceMeters)} · '
        '${formatDurationArabic(_road!.durationSeconds)}',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return Text(
      'المسافة: ${formatDistanceArabic(res.distanceMeters)}',
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _roadStatusLine() {
    if (_loadingRoad) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text(
              'جارٍ حساب مسار المشي...',
              style: TextStyle(color: Color(0xFF81D4FA), fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (_road != null) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Icon(Icons.alt_route, size: 14, color: Color(0xFF81C784)),
            SizedBox(width: 6),
            Text(
              'مسار المشي عبر الطرق الفعلية',
              style: TextStyle(color: Color(0xFF81C784), fontSize: 12),
            ),
          ],
        ),
      );
    }
    if (_roadFailed) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            const Icon(Icons.wifi_off, size: 14, color: Color(0xFFFFB74D)),
            const SizedBox(width: 6),
            const Expanded(
              child: Text(
                'تعذّر حساب مسار المشي — يظهر خط مستقيم',
                style: TextStyle(color: Color(0xFFFFB74D), fontSize: 12),
              ),
            ),
            TextButton(
              onPressed: _fetchRoad,
              child: const Text(
                'إعادة المحاولة',
                style: TextStyle(color: Stitch.aqua, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _orderTile(int i) {
    final home = _orderedHomes[i];
    final legStart = i == 0
        ? GeoCoord(_start.latitude, _start.longitude)
        : GeoCoord(
            _orderedHomes[i - 1].latitude!,
            _orderedHomes[i - 1].longitude!,
          );
    final leg = haversineMeters(
      legStart,
      GeoCoord(home.latitude!, home.longitude!),
    );
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 14,
        backgroundColor: Stitch.gold,
        child: Text(
          '${i + 1}',
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
      ),
      title: Text(
        home.fullName,
        style: const TextStyle(color: Colors.white, fontSize: 14),
      ),
      trailing: Text(
        formatDistanceArabic(leg),
        style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
      ),
    );
  }

  Widget _buildMap() {
    final route = _routePoints();
    final markers = <Marker>[
      Marker(
        point: _start,
        width: 40,
        height: 40,
        alignment: Alignment.topCenter,
        child: const Icon(Icons.church, color: AppColors.primaryDark, size: 34),
      ),
      for (var i = 0; i < _orderedHomes.length; i++)
        Marker(
          point: LatLng(
            _orderedHomes[i].latitude!,
            _orderedHomes[i].longitude!,
          ),
          width: 34,
          height: 34,
          child: _numberedPin(i + 1),
        ),
    ];

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: route.first,
        initialZoom: 13,
        onTap: (_, point) {
          if (!_movingStart) return;
          setState(() {
            _start = point;
            _movingStart = false;
          });
          _plan();
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.avaabraamchurch.nenshiri_emporo.app',
        ),
        PolylineLayer(
          polylines: [
            Polyline(
              points: _road?.geometry ?? route,
              strokeWidth: 4,
              color: AppColors.primary,
            ),
          ],
        ),
        MarkerLayer(markers: markers),
        RichAttributionWidget(
          attributions: const [
            TextSourceAttribution('OpenStreetMap contributors'),
          ],
        ),
      ],
    );
  }

  Widget _numberedPin(int n) => Container(
    decoration: const BoxDecoration(
      color: AppColors.danger,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Text(
      '$n',
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: 14,
      ),
    ),
  );

  Widget _buildResultActions() {
    return Container(
      color: Stitch.card,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.my_location, color: Stitch.aqua),
              label: const Text(
                'تغيير البداية',
                style: TextStyle(color: Stitch.aqua),
              ),
              onPressed: () => setState(() => _movingStart = true),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: readableFilled(AppColors.primary),
                foregroundColor: onColorFor(readableFilled(AppColors.primary)),
              ),
              icon: const Icon(Icons.navigation),
              label: const Text('فتح في الخرائط'),
              onPressed: _openInMaps,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
    margin: const EdgeInsets.all(12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: child,
  );
}
