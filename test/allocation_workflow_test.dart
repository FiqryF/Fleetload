import 'package:fleetload/app/theme/fleet_theme.dart';
import 'package:fleetload/features/allocation/data/allocation_repository.dart';
import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/allocation/domain/extreme_point_packer.dart';
import 'package:fleetload/features/allocation/presentation/allocation_screen.dart';
import 'package:fleetload/features/allocation/presentation/driver_allocation_screen.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/allocation_fixture.dart';
import 'support/inventory_fixture.dart';

Future<(InventoryFixture, AllocationFixture)> mountAllocation(
  WidgetTester tester,
  UserRole role, {
  double width = 390,
  AllocationFixture? allocFixture,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final inv = InventoryFixture(role);
  final alloc = allocFixture ?? AllocationFixture(role, inventory: inv);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        inventoryRepositoryProvider.overrideWithValue(inv),
        allocationRepositoryProvider.overrideWithValue(alloc),
        allocationRunnerProvider.overrideWithValue(
          ({required vehicle, required cargos}) async =>
              const ExtremePointPacker().pack(vehicle: vehicle, cargos: cargos),
        ),
      ],
      child: MaterialApp(
        theme: fleetTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: role == UserRole.driver
                ? const DriverAllocationScreen(accountId: 'driver-test')
                : AllocationScreen(accountId: 'test', role: role),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (inv, alloc);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'admin selects fleet and partial cargo, computes, saves draft, confirms, views history, and cancels',
    (tester) async {
      final (_, alloc) = await mountAllocation(tester, UserRole.admin, width: 1200);
      await tapText(tester, 'Box Truck Pasteur');
      await tapText(tester, 'Selanjutnya: Pilih muatan');

      // Add 2 units of Monitor kerja (cargo-1, qty 1 available? cargo-2 has qty 2).
      await tester.ensureVisible(find.byTooltip('Tambah Karton tekstil'));
      await tester.tap(find.byTooltip('Tambah Karton tekstil'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tambah Karton tekstil'));
      await tester.pumpAndSettle();

      await tapText(tester, 'Hitung alokasi 3D');
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('Langkah 2 / 2'), findsOneWidget);
      expect(find.text('Cutaway'), findsOneWidget);
      expect(find.text('Eksterior'), findsOneWidget);

      await tapText(tester, 'Simpan draft');
      expect(find.textContaining('Draft alokasi AL-00001 tersimpan'), findsOneWidget);

      await tapText(tester, 'Konfirmasi alokasi');
      await tapText(tester, 'Konfirmasi');
      expect(find.textContaining('berhasil dikonfirmasi'), findsOneWidget);
      expect((await alloc.activeReservations())['cargo-2'], 2);

      // History view shows confirmed record.
      await tapText(tester, 'Riwayat Alokasi');
      expect(find.text('AL-00001'), findsOneWidget);
      expect(find.text('Box Truck Pasteur'), findsOneWidget);
      await tapText(tester, 'AL-00001');

      // Cancel releases reservation.
      await tapText(tester, 'Batalkan alokasi');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Batalkan alokasi'));
      await tester.tap(find.widgetWithText(FilledButton, 'Batalkan alokasi'));
      await tester.pumpAndSettle();
      expect(await alloc.activeReservations(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('warehouse workflow renders cleanly on mobile width', (tester) async {
    await mountAllocation(tester, UserRole.warehouse, width: 390);
    await tapText(tester, 'Box Truck Pasteur');
    await tapText(tester, 'Selanjutnya: Pilih muatan');
    await tester.ensureVisible(find.byTooltip('Tambah Monitor kerja'));
    await tester.tap(find.byTooltip('Tambah Monitor kerja'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Hitung alokasi 3D');
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('Langkah 1 / 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('driver sees empty state initially and read-only loading order when confirmed', (
    tester,
  ) async {
    final inv = InventoryFixture(UserRole.admin);
    final alloc = AllocationFixture(UserRole.driver, inventory: inv);
    await mountAllocation(tester, UserRole.driver, allocFixture: alloc);
    expect(find.text('Belum ada muatan yang ditugaskan'), findsOneWidget);
    expect(find.text('Konfirmasi alokasi'), findsNothing);
    expect(find.text('Hitung alokasi 3D'), findsNothing);

    // Confirm an allocation for driver-test's fleet via admin fixture sharing state.
    final adminAlloc = AllocationFixture(UserRole.admin, inventory: inv);
    final vehicle = AllocationVehicle(
      fleetId: 'fleet-1',
      fleetCode: 'FLT-01',
      vehicleName: 'Box Truck Pasteur',
      vehicleType: 'box_truck',
      licensePlate: 'ZZ 9001 QA',
      assignedDriverId: 'driver-test',
      rawLengthCm: 400,
      rawWidthCm: 200,
      rawHeightCm: 200,
      maxPayloadKg: 1200,
    );
    final res = const ExtremePointPacker().pack(
      vehicle: vehicle,
      cargos: [
        CargoCandidate(
          cargoId: 'cargo-2',
          cargoCode: 'CGO-02',
          cargoName: 'Karton tekstil',
          category: 'general',
          destination: 'Cimahi',
          rawLengthCm: 50,
          rawWidthCm: 40,
          rawHeightCm: 20,
          weightKg: 10,
          selectedQuantity: 2,
          isFragile: false,
          isStackable: true,
          allowRotation: true,
        ),
      ],
    );
    await adminAlloc.confirmAllocation(res);
    // Re-mount driver screen against a fresh ProviderScope containing the confirmed record.
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          inventoryRepositoryProvider.overrideWithValue(inv),
          allocationRepositoryProvider.overrideWithValue(adminAlloc),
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
    expect(find.text('Box Truck Pasteur'), findsOneWidget);
    expect(find.text('Urutan muat (hanya baca)'), findsOneWidget);
    expect(find.text('Konfirmasi alokasi'), findsNothing);
    expect(find.text('Batalkan alokasi'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
