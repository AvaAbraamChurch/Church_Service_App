import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/services/routing/visit_route_config.dart';
import 'package:church/core/styles/colors.dart';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Full-screen map for pinning a child's home location, used by the visit
/// route planner (الافتقاد). Tap anywhere on the map to drop/move the pin,
/// then save. The saved latitude/longitude are written straight to the
/// child's user document and returned to the caller.
class LocationPickerView extends StatefulWidget {
  final UserModel child;

  const LocationPickerView({super.key, required this.child});

  @override
  State<LocationPickerView> createState() => _LocationPickerViewState();
}

class _LocationPickerViewState extends State<LocationPickerView> {
  final MapController _mapController = MapController();
  final UsersRepository _usersRepository = UsersRepository();

  LatLng? _picked;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.child.hasLocation) {
      _picked = LatLng(widget.child.latitude!, widget.child.longitude!);
    }
  }

  LatLng get _initialCenter =>
      _picked ??
      const LatLng(VisitRouteConfig.defaultLat, VisitRouteConfig.defaultLng);

  Future<void> _save() async {
    if (_picked == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اضغط على الخريطة لتحديد موقع المنزل أولاً'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _usersRepository.updateUser(widget.child.id, {
        'latitude': _picked!.latitude,
        'longitude': _picked!.longitude,
      });
      if (!mounted) return;
      Navigator.of(context).pop(_picked);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('تعذّر حفظ الموقع: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      appBar: StitchPageHeader(
        title: 'موقع المنزل',
        subtitle: widget.child.fullName,
        icon: Icons.home_rounded,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            color: Stitch.card,
            child: Text(
              _picked == null
                  ? 'اضغط على الخريطة لتحديد موقع المنزل'
                  : 'الموقع: ${_picked!.latitude.toStringAsFixed(5)}, '
                        '${_picked!.longitude.toStringAsFixed(5)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _initialCenter,
                initialZoom: 15,
                onTap: (_, point) => setState(() => _picked = point),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName:
                      'com.avaabraamchurch.nenshiri_emporo.app',
                ),
                if (_picked != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _picked!,
                        width: 46,
                        height: 46,
                        alignment: Alignment.topCenter,
                        child: const Icon(
                          Icons.location_on,
                          color: AppColors.danger,
                          size: 46,
                        ),
                      ),
                    ],
                  ),
                RichAttributionWidget(
                  attributions: const [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        onPressed: _saving ? null : _save,
        backgroundColor: AppColors.primary,
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.save, color: Colors.white),
        label: const Text('حفظ الموقع', style: TextStyle(color: Colors.white)),
      ),
    );
  }
}
