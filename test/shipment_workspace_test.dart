import 'dart:io';
import 'dart:ui' as ui;

import 'package:fleetload/app/theme/fleet_theme.dart';
import 'package:fleetload/core/widgets/ui.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/shipments/shipment_models.dart';
import 'package:fleetload/features/shipments/shipment_repository.dart';
import 'package:fleetload/features/shipments/shipment_workspace.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _fixture = <String, dynamic>{
  'id': 'fixture-active',
  'shipment_code': 'SIM-SH-001',
  'allocation_id': 'fixture-allocation',
  'fleet_id': 'fixture-fleet',
  'driver_id': 'fixture-driver',
  'vehicle_name': 'Box Truck Demo',
  'license_plate': 'D 2501 SH',
  'driver_name': 'Pengemudi Simulasi',
  'origin_name': 'Gudang Simulasi',
  'origin_address': 'Bandung',
  'origin_latitude': -6.9147,
  'origin_longitude': 107.6098,
  'destination_name': 'Depot Simulasi',
  'destination_address': 'Bandung',
  'destination_latitude': -6.9000,
  'destination_longitude': 107.6185,
  'scheduled_departure_at': '2026-12-31T04:00:00Z',
  'notes': 'Fixture navigasi Phase 2.5',
  'status': 'in_transit',
  'estimated_distance_km': 4.4,
  'estimated_duration_seconds': 349,
};
final _example = Shipment.fromRow(_fixture);
final _scheduled = Shipment.fromRow({
  ..._fixture,
  'id': 'fixture-scheduled',
  'driver_id': 'fixture-scheduled-driver',
  'driver_name': 'Pengemudi Simulasi 2',
  'fleet_id': 'fixture-scheduled-fleet',
  'license_plate': 'D 2502 SH',
  'shipment_code': 'SIM-SH-002',
  'destination_name': 'Gudang Barat Simulasi',
  'status': 'scheduled',
});
final _completed = Shipment.fromRow({
  ..._fixture,
  'id': 'fixture-completed',
  'shipment_code': 'SIM-SH-003',
  'destination_name': 'Depo Selatan Simulasi',
  'status': 'completed',
});

class _FixtureShipments implements ShipmentRepository {
  @override
  Stream<ShipmentUpdate> changes(String accountId) => const Stream.empty();

  @override
  Future<List<Shipment>> list(ShipmentQuery request) async => request.history
      ? [_completed]
      : request.activeOnly
      ? [_example]
      : [_example, _scheduled, _completed];

  @override
  Future<Map<ShipmentStatus, int>> statistics() async => {
    ShipmentStatus.transit: 1,
    ShipmentStatus.scheduled: 1,
    ShipmentStatus.completed: 1,
  };

  @override
  Future<Map<String, String>> drivers() async => const {
    'fixture-driver': 'Pengemudi Simulasi',
  };

  @override
  Future<List<ShipmentAllocation>> allocations() async => [
    ShipmentAllocation.fromRow({
      'id': 'fixture-ready-allocation',
      'allocation_code': 'SIM-AL-02',
      'physical_status': 'waiting_loading',
      'fleets': {
        'vehicle_name': 'Pickup Demo',
        'license_plate': 'D 2504 SH',
        'assigned_driver_id': 'fixture-driver',
      },
    }),
  ];

  @override
  Future<Map<String, ShipmentLocation>> locations(List<String> ids) async => {};

  @override
  Future<ShipmentDetail> detail(String id) async => ShipmentDetail(
    _example,
    {
      'allocation_code': 'SIM-AL-001',
      'physical_status': 'loading_completed',
      'loaded': 6,
      'unloaded': 0,
      'total': 6,
      'cargo': [
        {'name': 'Peti Simulasi', 'quantity': 6},
      ],
    },
    [
      {'event_type': 'in_transit', 'created_at': '2026-12-31T04:30:00Z'},
      {'event_type': 'ready_to_depart', 'created_at': '2026-12-31T04:20:00Z'},
    ],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('FLEETLOAD_CAPTURE_FIXTURES')) return;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      final directory = await Directory('build/phase25')
          .create(recursive: true);
      await File('${directory.path}/$name.png')
          .writeAsBytes(bytes.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Inter-SemiBold.ttf'));
    final manrope = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope-Bold.ttf'));
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([inter.load(), manrope.load(), icons.load()]);
  });
  const sizes = [
    (360.0, UserRole.warehouse, ShipmentWorkspaceMode.overview),
    (390.0, UserRole.driver, ShipmentWorkspaceMode.tasks),
    (430.0, UserRole.admin, ShipmentWorkspaceMode.overview),
    (768.0, UserRole.admin, ShipmentWorkspaceMode.overview),
    (1440.0, UserRole.admin, ShipmentWorkspaceMode.overview),
  ];
  for (final (width, role, mode) in sizes) {
    testWidgets('shipment workspace renders at ${width.toInt()} px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            shipmentRepositoryProvider.overrideWithValue(_FixtureShipments()),
          ],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              theme: fleetTheme(),
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                appBar: AppBar(
                  title: Text(role == UserRole.driver ? 'Tugas' : 'Distribusi'),
                ),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ContentWidth(
                    child: ShipmentWorkspace(
                      accountId: role == UserRole.driver
                          ? 'fixture-driver'
                          : 'fixture-staff',
                      role: role,
                      mode: mode,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('SIM-SH-001'), findsOneWidget);
      expect(find.text('Depot Simulasi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _capture(tester, key, 'fixture-${role.value}-${width.toInt()}');
      if (role == UserRole.admin && width == 1440) {
        await tester.tap(find.text('SIM-SH-001'));
        await tester.pumpAndSettle();
        expect(find.text('Linimasa pengiriman'), findsOneWidget);
        expect(find.text('6 × Peti Simulasi'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _capture(tester, key, 'fixture-detail-1440');
        await tester.scrollUntilVisible(
          find.text('Perjalanan dimulai'),
          160,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await _capture(tester, key, 'fixture-linimasa-1440');
        await tester.scrollUntilVisible(
          find.byTooltip('Tutup detail'),
          -160,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Tutup detail'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Jadwalkan pengiriman'));
        await tester.pumpAndSettle();
        expect(find.text('Alokasi terkonfirmasi'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _capture(tester, key, 'fixture-form-1440');
      }
    });
  }
}
