import 'package:fleetload/features/shipments/driver_tracking.dart';
import 'package:fleetload/features/shipments/road_routes.dart';
import 'package:fleetload/features/shipments/shipment_map.dart';
import 'package:fleetload/features/shipments/shipment_models.dart';
import 'package:fleetload/features/shipments/shipment_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const origin = LatLng(-6.9, 107.6);
const destination = LatLng(-6.91, 107.62);
const routeResponse = '''
{"code":"Ok","routes":[{"distance":4200,"duration":401,
"geometry":{"type":"LineString","coordinates":[[107.6,-6.9],[107.61,-6.902],[107.62,-6.91]]}}]}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'road geometry is parsed as longitude and latitude and cached per route',
    () async {
      var requests = 0;
      final client = MockClient((request) async {
        requests++;
        expect(
          request.url.path,
          contains('107.600000,-6.900000;107.620000,-6.910000'),
        );
        expect(request.url.queryParameters['geometries'], 'geojson');
        expect(request.headers['user-agent'], mapUserAgent);
        return http.Response(routeResponse, 200);
      });
      final service = RoadRouteService(client);
      final results = await Future.wait([
        service.route(origin, destination),
        service.route(origin, destination),
      ]);
      expect(results.first.points, [
        origin,
        const LatLng(-6.902, 107.61),
        destination,
      ]);
      expect(results.first.kilometers, 4.2);
      expect(results.first.durationSeconds, 401);
      expect(await service.route(origin, destination), same(results.first));
      expect(requests, 1);
    },
  );

  test('routing failure has no substitute road and invalid points do not call service', () async {
    var requests = 0;
    final service = RoadRouteService(
      MockClient((_) async {
        requests++;
        return http.Response('Unavailable', 503);
      }),
    );
    await expectLater(service.route(origin, origin), throwsFormatException);
    await expectLater(
      service.route(const LatLng(91, 0), destination),
      throwsFormatException,
    );
    await expectLater(
      service.route(origin, destination),
      throwsFormatException,
    );
    expect(requests, 1);
    expect(
      () => RoadRoute.parse({'code': 'NoRoute', 'routes': []}),
      throwsFormatException,
    );
  });

  test(
    'GPS throttling rejects stale, inaccurate, stationary and rapid fixes',
    () {
      final time = DateTime.utc(2026, 12, 31, 12);
      Position fix(DateTime when, {double lat = -6.9, double accuracy = 10}) =>
          Position(
            latitude: lat,
            longitude: 107.6,
            timestamp: when,
            accuracy: accuracy,
            altitude: 0,
            altitudeAccuracy: 0,
            heading: 0,
            headingAccuracy: 0,
            speed: 0,
            speedAccuracy: 0,
          );
      final previous = fix(time);
      final later = time.add(const Duration(seconds: 30));
      expect(shouldSendFix(previous, null, time, null), isTrue);
      expect(
        shouldSendFix(fix(later, accuracy: 120), null, later, null),
        isFalse,
      );
      expect(
        shouldSendFix(
          previous,
          null,
          time.add(const Duration(minutes: 1)),
          null,
        ),
        isFalse,
      );
      expect(
        shouldSendFix(
          fix(time.add(const Duration(seconds: 5)), lat: -6.902),
          previous,
          time.add(const Duration(seconds: 5)),
          time,
        ),
        isFalse,
      );
      expect(shouldSendFix(fix(later), previous, later, time), isFalse);
      expect(
        shouldSendFix(fix(later, lat: -6.902), previous, later, time),
        isTrue,
      );
      final heartbeat = time.add(const Duration(seconds: 65));
      expect(
        shouldSendFix(fix(heartbeat, lat: -6.90005), previous, heartbeat, time),
        isTrue,
      );
      expect(shouldSendFix(fix(heartbeat), previous, heartbeat, time), isFalse);
    },
  );

  test('server samples become stale even when received recently', () {
    final now = DateTime.utc(2026, 12, 31, 12);
    final sample = ShipmentLocation.fromRow({
      'shipment_id': 'test',
      'latitude': -6.9,
      'longitude': 107.6,
      'accuracy_m': 15,
      'recorded_at': now
          .subtract(const Duration(seconds: 70))
          .toIso8601String(),
      'received_at': now.toIso8601String(),
      'heading_degrees': null,
    });
    expect(sample.isStale(now), isFalse);
    expect(sample.isStale(now.add(const Duration(seconds: 6))), isTrue);
    expect(sample.heading, isNull);
  });

  test(
    'foreground permission reports disabled services and denied requests',
    () async {
      const channel = MethodChannel('flutter.baseflow.com/geolocator');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var enabled = false;
      var requested = false;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => switch (call.method) {
          'isLocationServiceEnabled' => enabled,
          'checkPermission' => 0,
          'requestPermission' => (() {
            requested = true;
            return 1;
          })(),
          _ => throw MissingPluginException(call.method),
        },
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await expectLater(
        requestForegroundLocation(),
        throwsA(isA<LocationAccess>()),
      );
      expect(requested, isFalse);
      enabled = true;
      await expectLater(
        requestForegroundLocation(),
        throwsA(isA<LocationAccess>()),
      );
      expect(requested, isTrue);
    },
  );

  test('disposing an account listener removes its realtime channel', () async {
    final client = SupabaseClient('http://127.0.0.1:9', 'fixture-token');
    addTearDown(client.dispose);
    final subscription = ShipmentRepository(client)
        .changes('account-1')
        .listen((_) {});
    expect(client.getChannels().length, 1);
    await subscription.cancel();
    expect(client.getChannels(), isEmpty);
  });
}
