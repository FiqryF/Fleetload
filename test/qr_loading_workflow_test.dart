import 'dart:async';

import 'package:fleetload/app/theme/fleet_theme.dart';
import 'package:fleetload/features/allocation/domain/allocation_models.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';
import 'package:fleetload/features/inventory/inventory_screen.dart';
import 'package:fleetload/features/loading/data/loading_repository.dart';
import 'package:fleetload/features/loading/domain/loading_models.dart';
import 'package:fleetload/features/loading/presentation/qr_code_widget.dart';
import 'package:fleetload/features/loading/presentation/qr_loading_screen.dart';
import 'package:fleetload/features/loading/presentation/qr_scan_history_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/inventory_fixture.dart';
import 'support/loading_fixture.dart';

LoadAllocationResult _stackedConfirmedAllocation() {
  return LoadAllocationResult(
    allocationId: 'alloc-qr-1',
    allocationCode: 'AL-00001',
    fleetId: 'fleet-1',
    fleetSnapshot: const {
      'fleet_id': 'fleet-1',
      'vehicle_name': 'Box Truck Pasteur',
      'license_plate': 'D 1234 FL',
      'vehicle_type': 'box_truck',
      'assigned_driver_id': 'driver-a',
    },
    algorithmVersion: kAllocationAlgorithmVersion,
    selectedCargoIds: const ['c-base', 'c-top'],
    compartmentDimensionsCm: const CompartmentDimensions(
      widthCm: 190,
      heightCm: 195,
      lengthCm: 430,
    ),
    maxPayloadKg: 2500,
    allocatedUnits: const [
      PlacedCargoUnit(
        placementId: 'c-base#1',
        cargoId: 'c-base',
        cargoCode: 'QR-BASE',
        cargoUnitIndex: 1,
        cargoName: 'Peti Dasar',
        category: 'industrial',
        positionXCm: 0,
        positionYCm: 0,
        positionZCm: 0,
        placedWidthCm: 100,
        placedHeightCm: 50,
        placedLengthCm: 100,
        orientation: CargoOrientation.whl,
        weightKg: 40,
        weightCg: 4000,
        isFragile: false,
        isStackable: true,
        loadingOrder: 1,
      ),
      PlacedCargoUnit(
        placementId: 'c-top#1',
        cargoId: 'c-top',
        cargoCode: 'QR-TOP',
        cargoUnitIndex: 1,
        cargoName: 'Monitor Atas',
        category: 'fragile',
        positionXCm: 0,
        positionYCm: 50,
        positionZCm: 0,
        placedWidthCm: 80,
        placedHeightCm: 40,
        placedLengthCm: 80,
        orientation: CargoOrientation.whl,
        weightKg: 15,
        weightCg: 1500,
        isFragile: true,
        isStackable: false,
        loadingOrder: 2,
      ),
    ],
    unallocatedUnits: const [],
    totalSelectedQuantity: 2,
    totalAllocatedQuantity: 2,
    totalUnallocatedQuantity: 0,
    totalAllocatedWeightKg: 55,
    totalAllocatedVolumeM3: 0.756,
    volumeUtilizationPercent: 4.75,
    weightUtilizationPercent: 2.2,
    executionTimeMs: 4,
    validationResult: const AllocationValidationResult(issues: []),
    status: AllocationStatus.confirmed,
    createdAt: DateTime(2026, 12, 30, 8, 0),
    confirmedAt: DateTime(2026, 12, 30, 8, 5),
  );
}

class _LostScanResponseFixture extends QrLoadingFixture {
  _LostScanResponseFixture({required super.allocation})
    : super(role: UserRole.warehouse, actorId: 'warehouse-1');

  final requestKeys = <String?>[];
  QrScanOutcome? _accepted;

  @override
  Future<QrScanOutcome> verifyLoadingScan({
    required String allocationId,
    required String scannedCode,
    required QrVerificationMethod method,
    String notes = '',
    String? idempotencyKey,
  }) async {
    requestKeys.add(idempotencyKey);
    if (_accepted case final result? when requestKeys.first == idempotencyKey) {
      return result;
    }
    _accepted = await super.verifyLoadingScan(
      allocationId: allocationId,
      scannedCode: scannedCode,
      method: method,
      notes: notes,
      idempotencyKey: idempotencyKey,
    );
    throw TimeoutException('Response lost after the scan was accepted');
  }
}

void main() {
  testWidgets('returning to Loading keeps the camera off', (tester) async {
    final fixture = QrLoadingFixture(
      allocation: _stackedConfirmedAllocation(),
      role: UserRole.warehouse,
      actorId: 'warehouse-1',
    );
    final tabActive = ValueNotifier(true);
    addTearDown(tabActive.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [qrLoadingRepositoryProvider.overrideWithValue(fixture)],
        child: MaterialApp(
          theme: fleetTheme(),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: tabActive,
              builder: (_, active, child) => TickerMode(
                enabled: active,
                child: child!,
              ),
              child: const SingleChildScrollView(
                child: QrLoadingScreen(
                  accountId: 'warehouse-1',
                  role: UserRole.warehouse,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kamera'));
    await tester.pump();
    expect(find.text('Tutup kamera'), findsOneWidget);

    tabActive.value = false;
    await tester.pump();
    tabActive.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Tutup kamera'), findsNothing);
    expect(find.text('Kamera'), findsOneWidget);
  });

  testWidgets('QR retry reuses the request after a lost response', (
    tester,
  ) async {
    final fixture = _LostScanResponseFixture(
      allocation: _stackedConfirmedAllocation(),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [qrLoadingRepositoryProvider.overrideWithValue(fixture)],
        child: MaterialApp(
          theme: fleetTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: QrLoadingScreen(
                accountId: 'warehouse-1',
                role: UserRole.warehouse,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final field = find.widgetWithText(
      TextField,
      'Masukkan atau pindai kode QR',
    );
    final submit = find.widgetWithText(FilledButton, 'Verifikasi muat');
    final code = demoUnitToken(1);
    await tester.enterText(field, code);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(fixture.requestKeys, hasLength(1));
    expect(fixture.requestKeys.single, isNotNull);
    expect(tester.widget<TextField>(field).controller!.text, code);
    expect(find.text('0 / 2'), findsNWidgets(2));

    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(fixture.requestKeys, hasLength(2));
    expect(fixture.requestKeys.last, fixture.requestKeys.first);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  testWidgets(
    'warehouse loading enforces support order, blocks duplicates, and logs scans',
    (tester) async {
      final alloc = _stackedConfirmedAllocation();
      final fixture = QrLoadingFixture(
        role: UserRole.warehouse,
        actorId: 'warehouse-1',
        allocation: alloc,
      );
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [qrLoadingRepositoryProvider.overrideWithValue(fixture)],
          child: MaterialApp(
            theme: fleetTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: QrLoadingScreen(
                  accountId: 'warehouse-1',
                  role: UserRole.warehouse,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AL-00001 · Box Truck Pasteur'), findsOneWidget);
      expect(find.text('0 / 2'), findsNWidgets(2));
      expect(find.text('Verifikasi Muat'), findsOneWidget);
      expect(find.text('Verifikasi Bongkar'), findsOneWidget);

      final topQr = demoUnitToken(2);
      final baseQr = demoUnitToken(1);

      // Try loading upper fragile box first -> rejected.
      await tester.enterText(
        find.widgetWithText(TextField, 'Masukkan atau pindai kode QR'),
        topQr,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verifikasi muat'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Muat unit penopang #1 terlebih dahulu'),
        findsOneWidget,
      );

      // Load base box -> accepted, progress becomes 1 / 2.
      await tester.enterText(
        find.widgetWithText(TextField, 'Masukkan atau pindai kode QR'),
        baseQr,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verifikasi muat'));
      await tester.pumpAndSettle();
      expect(find.text('Unit #1 berhasil dimuat.'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);

      // Duplicate scan -> rejected.
      await tester.enterText(
        find.widgetWithText(TextField, 'Masukkan atau pindai kode QR'),
        baseQr,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verifikasi muat'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('sudah diverifikasi muat sebelumnya'),
        findsOneWidget,
      );

      // Open QR label dialog for unit #1.
      await tester.tap(find.widgetWithText(TextButton, 'QR').first);
      await tester.pumpAndSettle();
      expect(find.byType(FleetQrCode), findsOneWidget);
      expect(find.text('Salin kode'), findsOneWidget);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('driver can read assigned progress without scan controls', (
    tester,
  ) async {
    final alloc = _stackedConfirmedAllocation();
    final fixture = QrLoadingFixture(
      role: UserRole.driver,
      actorId: 'driver-a',
      allocation: alloc,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [qrLoadingRepositoryProvider.overrideWithValue(fixture)],
        child: MaterialApp(
          theme: fleetTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(12),
              child: QrLoadingScreen(
                accountId: 'driver-a',
                role: UserRole.driver,
                unloadOnly: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Driver must never see Loading mode switch.
    expect(find.text('Verifikasi Muat'), findsNothing);
    expect(find.text('Sedang muat'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Verifikasi bongkar'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cargo detail dialog renders KF-02 QR label and scan history filters work',
    (tester) async {
      final inv = InventoryFixture(UserRole.warehouse);
      final alloc = _stackedConfirmedAllocation();
      final loadingFixture = QrLoadingFixture(
        role: UserRole.warehouse,
        actorId: 'warehouse-1',
        allocation: alloc,
      );
      await loadingFixture.verifyLoadingScan(
        allocationId: 'alloc-qr-1',
        scannedCode: 'INVALID',
        method: QrVerificationMethod.manualCode,
      );

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [inventoryRepositoryProvider.overrideWithValue(inv)],
          child: MaterialApp(
            theme: fleetTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: InventoryScreen(
                  scope: (
                    accountId: 'warehouse-1',
                    role: UserRole.warehouse,
                    kind: InventoryKind.cargo,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chevron_right_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('QR katalog muatan'), findsOneWidget);
      expect(find.byType(FleetQrCode), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            qrLoadingRepositoryProvider.overrideWithValue(loadingFixture),
          ],
          child: MaterialApp(
            theme: fleetTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: QrScanHistoryScreen(
                  accountId: 'warehouse-1',
                  role: UserRole.warehouse,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Log verifikasi (1)'), findsOneWidget);
      expect(find.text('Ditolak'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [360.0, 390.0, 430.0, 768.0, 1440.0]) {
    testWidgets(
      'QR loading screen renders cleanly at ${width.toInt()}px width',
      (tester) async {
        final fixture = QrLoadingFixture(
          role: UserRole.admin,
          actorId: 'admin-1',
          allocation: _stackedConfirmedAllocation(),
        );
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [qrLoadingRepositoryProvider.overrideWithValue(fixture)],
            child: MaterialApp(
              theme: fleetTheme(),
              home: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(12),
                  child: QrLoadingScreen(
                    accountId: 'admin-1',
                    role: UserRole.admin,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('AL-00001 · Box Truck Pasteur'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
