import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme/fleet_theme.dart';
import 'road_routes.dart';
import 'shipment_models.dart';

const defaultMapCenter = LatLng(-6.9175, 107.6191);

class LocationAccess implements Exception {
  const LocationAccess(this.message);
  final String message;
}

Future<void> requestForegroundLocation() async {
  if (!kIsWeb && !await Geolocator.isLocationServiceEnabled()) {
    throw const LocationAccess('Aktifkan layanan lokasi pada perangkat.');
  }
  var permission = await Geolocator.checkPermission();
  if (kIsWeb && permission == LocationPermission.denied) {
    // The browser presents the permission prompt on the first location request.
    return;
  }
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const LocationAccess(
      'Akses lokasi ditolak. Periksa izin lokasi di perangkat atau browser.',
    );
  }
}

Future<LatLng> chooseCurrentPosition() async {
  await requestForegroundLocation();
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 12),
    ),
  );
  if (!ShipmentStop.valid(position.latitude, position.longitude) ||
      !position.accuracy.isFinite ||
      position.accuracy < 0 ||
      position.accuracy > 100) {
    throw const LocationAccess(
      'Akurasi GPS belum cukup. Coba di area terbuka.',
    );
  }
  return LatLng(position.latitude, position.longitude);
}

class ShipmentMap extends StatefulWidget {
  const ShipmentMap({
    super.key,
    this.origin,
    this.destination,
    this.center,
    this.route,
    this.pick,
    this.locations = const [],
    this.onVehicleTap,
    this.selectedId,
    this.caption,
    this.active = true,
  });
  final LatLng? origin, destination, center;
  final RoadRoute? route;
  final ValueChanged<LatLng>? pick;
  final ValueChanged<String>? onVehicleTap;
  final String? selectedId, caption;
  final List<ShipmentLocation> locations;
  final bool active;

  @override
  State<ShipmentMap> createState() => _ShipmentMapState();
}

class _ShipmentMapState extends State<ShipmentMap> {
  final _controller = MapController();
  var _tileAttempt = 0;
  var _tileError = false;
  var _reportError = false;
  var _ready = false;
  TileLayer? _tiles;

  List<LatLng> get _points => [
    ?widget.origin,
    ?widget.destination,
    if (widget.route case final value?) ...value.points,
    for (final p in widget.locations) p.point,
  ];

  CameraFit? get _fit {
    final points = _points;
    if (points.length < 2 || points.every((point) => point == points.first)) {
      return null;
    }
    return CameraFit.coordinates(
      coordinates: points,
      padding: const EdgeInsets.all(58),
      maxZoom: 15,
    );
  }

  @override
  void didUpdateWidget(ShipmentMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      _ready = false;
      _tiles = null;
    }
    if (widget.pick == null &&
        _ready &&
        (widget.origin != oldWidget.origin ||
            widget.destination != oldWidget.destination ||
            widget.route != oldWidget.route)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _ready) _fitMap();
      });
    }
  }

  void _fitMap() {
    if (_fit case final fit?) {
      _controller.fitCamera(fit);
    } else {
      _controller.move(
        _points.firstOrNull ?? widget.center ?? defaultMapCenter,
        13,
      );
    }
  }

  Future<void> _recenter() async {
    try {
      final point = await chooseCurrentPosition();
      if (mounted && _ready) _controller.move(point, 15);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Lokasi belum tersedia. Periksa izin dan layanan GPS.',
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: FleetRadius.panel,
    child: !widget.active
        ? const ColoredBox(color: FleetColors.alternate)
        : Stack(
            fit: StackFit.expand,
            children: [
              FlutterMap(
                mapController: _controller,
                options: MapOptions(
                  initialCenter:
                      _points.firstOrNull ?? widget.center ?? defaultMapCenter,
                  initialZoom: _points.isEmpty ? 11 : 13,
                  initialCameraFit: _fit,
                  minZoom: 2,
                  maxZoom: 19,
                  backgroundColor: FleetColors.alternate,
                  onMapReady: () => _ready = true,
                  onTap: (_, point) => widget.pick?.call(point),
                ),
                children: [
                  _tiles ??= TileLayer(
                    key: ValueKey(_tileAttempt),
                    urlTemplate: tileEndpoint,
                    userAgentPackageName: 'id.ac.ulbi.fleetload',
                    tileProvider: NetworkTileProvider(
                      headers: {if (!kIsWeb) 'User-Agent': mapUserAgent},
                    ),
                    maxNativeZoom: 19,
                    panBuffer: 0,
                    errorTileCallback: (_, _, _) {
                      if (_tileError || _reportError) return;
                      _reportError = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          setState(() {
                            _tileError = true;
                            _reportError = false;
                          });
                        }
                      });
                    },
                  ),
                  if (widget.route case final route?)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: route.points,
                          strokeWidth: 5,
                          color: FleetColors.red,
                          borderColor: Colors.white,
                          borderStrokeWidth: 2,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (widget.origin case final point?)
                        Marker(
                          point: point,
                          width: 38,
                          height: 38,
                          child: const _Pin(
                            Icons.trip_origin,
                            'Asal',
                            FleetColors.ink,
                          ),
                        ),
                      if (widget.destination case final point?)
                        Marker(
                          point: point,
                          width: 38,
                          height: 38,
                          child: const _Pin(
                            Icons.flag_outlined,
                            'Tujuan',
                            FleetColors.red,
                          ),
                        ),
                      for (final location in widget.locations)
                        Marker(
                          point: location.point,
                          width: 48,
                          height: 48,
                          child: Tooltip(
                            message: location.isStale(DateTime.now())
                                ? 'Posisi terakhir'
                                : 'Posisi GPS',
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: widget.onVehicleTap == null
                                  ? null
                                  : () => widget.onVehicleTap!(
                                      location.shipmentId,
                                    ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: location.isStale(DateTime.now())
                                      ? FleetColors.muted
                                      : FleetColors.red,
                                  border: Border.all(
                                    color: Colors.white,
                                    width:
                                        widget.selectedId == location.shipmentId
                                        ? 4
                                        : 2,
                                  ),
                                ),
                                child: Center(
                                  child: Transform.rotate(
                                    angle: location.heading == null
                                        ? 0
                                        : location.heading! * math.pi / 180,
                                    child: Icon(
                                      location.heading == null
                                          ? Icons.local_shipping
                                          : Icons.navigation,
                                      color: Colors.white,
                                      size: 23,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              Positioned(
                right: 10,
                top: 10,
                child: Material(
                  color: FleetColors.surface,
                  borderRadius: FleetRadius.control,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Sesuaikan peta',
                        onPressed: () {
                          if (_ready) _fitMap();
                        },
                        icon: const Icon(Icons.fit_screen),
                      ),
                      IconButton(
                        tooltip: 'Pusatkan lokasi saya',
                        onPressed: _recenter,
                        icon: const Icon(Icons.my_location),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.caption case final caption?)
                Positioned(
                  top: 10,
                  left: 10,
                  right: 66,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _MapLabel(caption),
                  ),
                ),
              if (_tileError)
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 40,
                  child: Material(
                    color: FleetColors.surface,
                    borderRadius: FleetRadius.control,
                    child: ListTile(
                      dense: true,
                      title: const Text('Sebagian peta belum dimuat'),
                      trailing: TextButton(
                        onPressed: () => setState(() {
                          _tileError = false;
                          _tileAttempt++;
                          _tiles = null;
                        }),
                        child: const Text('Muat ulang'),
                      ),
                    ),
                  ),
                ),
              Positioned(
                bottom: 4,
                right: 4,
                child: Material(
                  color: FleetColors.surface,
                  borderRadius: FleetRadius.control,
                  child: Wrap(
                    children: [
                      TextButton(
                        onPressed: () => launchUrl(
                          Uri.https('www.openstreetmap.org', '/copyright'),
                        ),
                        child: const Text(
                          '© OpenStreetMap',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      if (widget.route != null)
                        TextButton(
                          onPressed: () => launchUrl(
                            Uri.https('www.openstreetmap.org', '/fixthemap'),
                          ),
                          child: const Text(
                            'Perbaiki peta',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
  );
}

class _Pin extends StatelessWidget {
  const _Pin(this.icon, this.label, this.color);
  final IconData icon;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Icon(icon, color: Colors.white, size: 20),
    ),
  );
}

class _MapLabel extends StatelessWidget {
  const _MapLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: FleetColors.ink,
      borderRadius: FleetRadius.control,
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
