import 'dart:async';

import 'package:fleetload/app/theme/fleet_theme.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';
import 'package:fleetload/features/inventory/inventory_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/inventory_fixture.dart';

Future<InventoryFixture> openCatalog(
  WidgetTester tester,
  InventoryKind kind,
  UserRole role, {
  double width = 390,
  InventoryFixture? fixture,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 850);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repository = fixture ?? InventoryFixture(role);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [inventoryRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        theme: fleetTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: InventoryScreen(
              scope: (accountId: 'test', role: role, kind: kind),
            ),
          ),
        ),
      ),
    ),
  );
  return repository;
}

Future<void> tapButton(WidgetTester tester, String label) async {
  for (final element in find.byType(Scaffold).evaluate()) {
    ScaffoldMessenger.maybeOf(element)?.removeCurrentSnackBar();
  }
  await tester.pumpAndSettle();
  final button = find.text(label, skipOffstage: false).hitTestable();
  final target = button.evaluate().isEmpty ? find.text(label) : button;
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'admin creates and edits a fleet, assigns a driver, and toggles activity',
    (tester) async {
      final repository = await openCatalog(
        tester,
        InventoryKind.fleet,
        UserRole.admin,
      );
      await tester.pumpAndSettle();
      await tapButton(tester, 'Tambah kendaraan');
      await tapButton(tester, 'Simpan');
      expect(find.text('Wajib diisi'), findsWidgets);
      for (final (label, value) in [
        ('Kode kendaraan', 'QA-31'),
        ('Nama kendaraan', 'Armada uji baru'),
        ('Nomor polisi', 'ZZ 9131 QA'),
        ('Panjang (cm)', '250'),
        ('Lebar (cm)', '160'),
        ('Tinggi (cm)', '100'),
        ('Kapasitas (kg)', '900'),
      ]) {
        await fill(tester, label, value);
      }
      expect(find.text('Volume ruang angkut  4 m³'), findsOneWidget);
      await tapButton(tester, 'Belum ditugaskan');
      await tapButton(tester, 'Pengemudi Demo');
      await tapButton(tester, 'Simpan');
      expect(
        (await repository.list(InventoryKind.fleet)).last.driverId,
        'driver-test',
      );
      await tapButton(tester, 'Armada uji baru');
      await tapButton(tester, 'Edit');
      await fill(tester, 'Nama kendaraan', 'Armada uji edit');
      await tapButton(tester, 'Simpan');
      await tapButton(tester, 'Armada uji edit');
      await tapButton(tester, 'Nonaktifkan');
      await tapButton(tester, 'Nonaktifkan');
      expect((await repository.list(InventoryKind.fleet)).last.active, false);
      await tapButton(tester, 'Armada uji edit');
      await tapButton(tester, 'Aktifkan');
      await tapButton(tester, 'Aktifkan');
      expect((await repository.list(InventoryKind.fleet)).last.active, true);
      final search = find.widgetWithText(TextField, 'Cari kendaraan');
      await tester.ensureVisible(search);
      await tester.enterText(search, 'zz9131qa');
      await tester.pumpAndSettle();
      expect(find.text('Daftar kendaraan · 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'warehouse registers and edits cargo with live totals and no delete action',
    (tester) async {
      final repository = await openCatalog(
        tester,
        InventoryKind.cargo,
        UserRole.warehouse,
        width: 768,
      );
      await tester.pumpAndSettle();
      await tapButton(tester, 'Tambah muatan');
      for (final (label, value) in [
        ('Kode muatan', 'QA-C31'),
        ('Nama muatan', 'Muatan uji baru'),
        ('Tujuan', 'Bandung'),
        ('Panjang (cm)', '50'),
        ('Lebar (cm)', '40'),
        ('Tinggi (cm)', '20'),
        ('Berat per unit (kg)', '7,5'),
        ('Jumlah unit', '4'),
      ]) {
        await fill(tester, label, value);
      }
      expect(find.text('Total  30 kg  ·  0.16 m³'), findsOneWidget);
      await tapButton(tester, 'Simpan');
      await tapButton(tester, 'Muatan uji baru');
      expect(find.text('Hapus'), findsNothing);
      await tapButton(tester, 'Edit');
      await fill(tester, 'Jumlah unit', '5');
      await tapButton(tester, 'Simpan');
      expect(
        (await repository.list(InventoryKind.cargo)).last
            .number('total_weight_kg'),
        37.5,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('admin searches, filters, and removes pending cargo', (
    tester,
  ) async {
    final repository = await openCatalog(
      tester,
      InventoryKind.cargo,
      UserRole.admin,
      width: 1440,
    );
    await tester.pumpAndSettle();
    final category = find.widgetWithText(
      DropdownButtonFormField<String>,
      'Kategori',
    );
    await tester.ensureVisible(category);
    await tester.tap(category);
    await tester.pumpAndSettle();
    await tapButton(tester, 'Elektronik');
    expect(find.text('Daftar muatan · 2'), findsOneWidget);
    final search = find.widgetWithText(TextField, 'Cari muatan');
    await tester.ensureVisible(search);
    await tester.enterText(search, 'bandung monitor');
    await tester.pumpAndSettle();
    expect(find.text('Daftar muatan · 1'), findsOneWidget);
    await tapButton(tester, 'Monitor kerja');
    await tapButton(tester, 'Hapus');
    await tapButton(tester, 'Hapus');
    expect(find.text('Tidak ada hasil'), findsOneWidget);
    expect((await repository.list(InventoryKind.cargo)).length, 9);
    expect(tester.takeException(), isNull);
  });

  testWidgets('driver sees an assigned vehicle and no create or edit actions', (
    tester,
  ) async {
    await openCatalog(tester, InventoryKind.fleet, UserRole.driver, width: 360);
    await tester.pumpAndSettle();
    expect(find.text('Tambah kendaraan'), findsNothing);
    expect(find.text('Daftar kendaraan · 1'), findsOneWidget);
    await tapButton(tester, 'Box Truck Pasteur');
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Nonaktifkan'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('catalog exposes loading and retryable error states', (
    tester,
  ) async {
    final load = Completer<void>();
    final fixture = InventoryFixture(UserRole.admin)
      ..readGate = load.future
      ..failRead = true;
    await openCatalog(
      tester,
      InventoryKind.fleet,
      UserRole.admin,
      fixture: fixture,
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    load.complete();
    await tester.pumpAndSettle();
    expect(
      find.text('Gagal menghubungi server. Periksa koneksi dan coba lagi.'),
      findsOneWidget,
    );
    fixture.failRead = false;
    await tapButton(tester, 'Muat ulang');
    expect(find.text('Daftar kendaraan · 5'), findsOneWidget);
  });
}
