import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'shipment_models.dart';

const routeEndpoint = String.fromEnvironment(
  'FLEETLOAD_ROUTE_URL',
  defaultValue: 'https://routing.openstreetmap.de/routed-car/route/v1/driving',
);
const tileEndpoint = String.fromEnvironment(
  'FLEETLOAD_TILE_URL',
  defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
);
const mapUserAgent = 'FleetLoad/0.1 (id.ac.ulbi.fleetload)';

class RoadRoute {
  const RoadRoute(this.points, this.kilometers, this.durationSeconds);
  final List<LatLng> points;
  final double kilometers;
  final int durationSeconds;

  factory RoadRoute.parse(Map<String, dynamic> json) {
    final routes = json['routes'];
    if (json['code'] != 'Ok' || routes is! List || routes.isEmpty) {
      throw const FormatException('Rute jalan tidak tersedia.');
    }
    final route = routes.first as Map;
    final geometry = route['geometry'] as Map;
    final rawPoints = geometry['coordinates'] as List;
    final distance = route['distance'] as num;
    final duration = route['duration'] as num;
    if (geometry['type'] != 'LineString' ||
        rawPoints.length < 2 ||
        rawPoints.length > 30000 ||
        !distance.isFinite ||
        distance <= 0 ||
        !duration.isFinite ||
        duration <= 0) {
      throw const FormatException('Respons rute tidak valid.');
    }
    return RoadRoute(
      List.unmodifiable(
        rawPoints.map((raw) {
          final pair = raw as List;
          final longitude = pair[0] as num, latitude = pair[1] as num;
          if (!ShipmentStop.valid(latitude, longitude)) {
            throw const FormatException('Koordinat rute tidak valid.');
          }
          return LatLng(latitude.toDouble(), longitude.toDouble());
        }),
      ),
      distance / 1000,
      duration.round(),
    );
  }
}

class RoadRouteService {
  RoadRouteService(this.client, {this.endpoint = routeEndpoint});
  final http.Client client;
  final String endpoint;
  final _cache = <String, (DateTime, RoadRoute)>{};
  final _pending = <String, Future<RoadRoute>>{};
  DateTime? _nextRequest;

  Future<RoadRoute> route(LatLng origin, LatLng destination) {
    if (!ShipmentStop.valid(origin.latitude, origin.longitude) ||
        !ShipmentStop.valid(destination.latitude, destination.longitude) ||
        origin == destination) {
      return Future.error(
        const FormatException('Pilih dua koordinat yang berbeda.'),
      );
    }
    final key = [
      origin.longitude,
      origin.latitude,
      destination.longitude,
      destination.latitude,
    ].map((value) => value.toStringAsFixed(6)).join(',');
    final cached = _cache[key];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 10)) {
      return Future.value(cached.$2);
    }
    return _pending.putIfAbsent(
      key,
      () => _fetch(key, origin, destination).whenComplete(() {
        _pending.remove(key);
      }),
    );
  }

  Future<RoadRoute> _fetch(
    String key,
    LatLng origin,
    LatLng destination,
  ) async {
    final now = DateTime.now();
    final start = _nextRequest?.isAfter(now) == true ? _nextRequest! : now;
    _nextRequest = start.add(const Duration(milliseconds: 1100));
    if (start.isAfter(now)) await Future<void>.delayed(start.difference(now));
    String pair(LatLng point) =>
        '${point.longitude.toStringAsFixed(6)},${point.latitude.toStringAsFixed(6)}';
    final uri =
        Uri.parse(
          '${endpoint.replaceFirst(RegExp(r"/$"), "")}/${pair(origin)};${pair(destination)}',
        ).replace(
          queryParameters: {
            'overview': 'simplified',
            'geometries': 'geojson',
            'steps': 'false',
          },
        );
    final response = await client
        .get(uri, headers: {if (!kIsWeb) 'User-Agent': mapUserAgent})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw const FormatException('Layanan rute tidak tersedia.');
    }
    final route = RoadRoute.parse(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
    _cache.remove(key);
    _cache[key] = (DateTime.now(), route);
    if (_cache.length > 32) _cache.remove(_cache.keys.first);
    return route;
  }
}

final roadRouteProvider = Provider<RoadRouteService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return RoadRouteService(client);
});
