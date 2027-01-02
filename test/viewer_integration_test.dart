import 'dart:io';

import 'package:fleetload/app/theme/fleet_theme.dart';
import 'package:fleetload/core/widgets/asset_catalog.dart';
import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/allocation/domain/allocation_viewer_contract.dart';
import 'package:fleetload/features/allocation/domain/extreme_point_packer.dart';
import 'package:fleetload/features/allocation/data/allocation_repository.dart';
import 'package:fleetload/features/allocation/presentation/allocation_screen.dart';
import 'package:fleetload/features/allocation/presentation/driver_allocation_screen.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';
import 'package:fleetload/features/visualization/allocation_viewer_panel.dart';
import 'package:fleetload/features/visualization/viewer_bridge.dart';
import 'package:fleetload/features/visualization/viewer_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/allocation_fixture.dart';
import 'support/inventory_fixture.dart';

LoadAllocationResult buildSampleAllocation() {
  final vehicle = AllocationVehicle(
    fleetId: 'fleet-1',
    fleetCode: 'FLT-01',
    vehicleName: 'Box Truck Pasteur',
    vehicleType: 'box_truck',
    licensePlate: 'D 1234 FL',
    assignedDriverId: 'driver-test',
    rawLengthCm: 430,
    rawWidthCm: 190,
    rawHeightCm: 195,
    maxPayloadKg: 2500,
  );
  return const ExtremePointPacker().pack(
    vehicle: vehicle,
    cargos: [
      CargoCandidate(
        cargoId: 'c1',
        cargoCode: 'CGO-01',
        cargoName: 'Karton Tekstil',
        category: 'general',
        destination: 'Bandung',
        rawLengthCm: 80,
        rawWidthCm: 60,
        rawHeightCm: 50,
        weightKg: 25,
        selectedQuantity: 3,
        isFragile: false,
        isStackable: true,
        allowRotation: true,
      ),
      CargoCandidate(
        cargoId: 'c2',
        cargoCode: 'CGO-02',
        cargoName: 'Monitor Kerja',
        category: 'electronics',
        destination: 'Cimahi',
        rawLengthCm: 60,
        rawWidthCm: 40,
        rawHeightCm: 45,
        weightKg: 12,
        selectedQuantity: 2,
        isFragile: true,
        isStackable: false,
        allowRotation: true,
      ),
    ],
  );
}

void main() {
  test('catalog asset helpers resolve existing WebP files for all vehicles and categories', () {
    for (final vehicleType in kVehicleModelManifest.keys) {
      final path = vehicleCatalogAsset(vehicleType);
      expect(File(path).existsSync(), isTrue, reason: 'Missing $path');
    }
    for (final category in ['general', 'electronics', 'food_beverage', 'industrial', 'fragile', 'other']) {
      final path = cargoCatalogAsset(category);
      expect(File(path).existsSync(), isTrue, reason: 'Missing $path');
    }
    for (final env in ['warehouse', 'loading_dock', 'distribution_center', 'logistics_yard', 'truck_and_warehouse']) {
      final path = environmentAsset(env);
      expect(File(path).existsSync(), isTrue, reason: 'Missing $path');
    }
  });

  testWidgets('viewer panel sends allocation contract, camera, mode, playback, and selection commands', (tester) async {
    final alloc = buildSampleAllocation();
    final bus = ViewerCommandBus();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(bus.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: fleetTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: AllocationViewerPanel(
                accountId: 'test',
                allocation: alloc,
                busOverride: bus,
                readOnly: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(bus.sentHistory.any((c) => c['type'] == 'loadAllocation'), isTrue);
    expect(bus.sentHistory.any((c) => c['type'] == 'setVisibilityMode'), isTrue);

    await tester.tap(find.text('Atas'));
    await tester.pumpAndSettle();
    expect(bus.sentHistory.any((c) => c['type'] == 'setCamera' && c['preset'] == 'top'), isTrue);

    await tester.tap(find.text('Eksterior'));
    await tester.pumpAndSettle();
    expect(bus.sentHistory.any((c) => c['type'] == 'setVisibilityMode' && c['mode'] == 'exterior'), isTrue);

    await tester.tap(find.text('Bongkar'));
    await tester.pumpAndSettle();
    expect(bus.sentHistory.any((c) => c['type'] == 'playback' && c['action'] == 'playUnloading'), isTrue);

    await tester.tap(find.text('2x'));
    await tester.pumpAndSettle();
    expect(bus.sentHistory.any((c) => c['type'] == 'playback' && c['action'] == 'setSpeed' && c['speed'] == 2), isTrue);

    await tester.tap(find.byTooltip('Langkah berikutnya'));
    await tester.pumpAndSettle();
    expect(bus.sentHistory.any((c) => c['type'] == 'playback' && c['action'] == 'nextStep'), isTrue);

    // Ensure driver/read-only viewer has zero mutation buttons.
    expect(find.text('Konfirmasi alokasi'), findsNothing);
    expect(find.text('Hitung ulang'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [360.0, 390.0, 430.0, 768.0, 1440.0]) {
    testWidgets('viewer panel renders cleanly at ${width.toInt()}px width', (tester) async {
      final alloc = buildSampleAllocation();
      final bus = ViewerCommandBus();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(bus.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: fleetTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: AllocationViewerPanel(
                  accountId: 'test',
                  allocation: alloc,
                  selectedPlacementId: alloc.allocatedUnits.first.placementId,
                  busOverride: bus,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(alloc.allocatedUnits.first.cargoName), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('operational screens never render legacy viewer strings and show real controls', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final role in [UserRole.admin, UserRole.warehouse]) {
      final inv = InventoryFixture(role);
      final alloc = AllocationFixture(role, inventory: inv);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            inventoryRepositoryProvider.overrideWithValue(inv),
            allocationRepositoryProvider.overrideWithValue(alloc),
          ],
          child: MaterialApp(
            theme: fleetTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: AllocationScreen(accountId: 'test', role: role),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Gerakkan kotak'), findsNothing);
      expect(find.textContaining('Model dan kotak contoh'), findsNothing);
      expect(find.text('Pratinjau muatan 3D'), findsNothing);
      expect(find.text('Cutaway'), findsOneWidget);
      expect(find.text('Eksterior'), findsOneWidget);
      expect(find.text('Selanjutnya: Pilih muatan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    // Standalone catalog showcase uses Blender GLB models with zero fake cargo.
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
          theme: fleetTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: ViewerScreen(accountId: 'test'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gerakkan kotak'), findsNothing);
    expect(find.textContaining('Model dan kotak contoh'), findsNothing);
    expect(find.text('Katalog & Pratinjau 3D'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Driver screen remains read-only with zero mutation controls.
    final drvInv = InventoryFixture(UserRole.driver);
    final drvAlloc = AllocationFixture(UserRole.driver, inventory: drvInv);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          inventoryRepositoryProvider.overrideWithValue(drvInv),
          allocationRepositoryProvider.overrideWithValue(drvAlloc),
        ],
        child: MaterialApp(
          theme: fleetTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: DriverAllocationScreen(accountId: 'driver-test'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gerakkan kotak'), findsNothing);
    expect(find.text('Hitung alokasi 3D'), findsNothing);
    expect(find.text('Konfirmasi alokasi'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
