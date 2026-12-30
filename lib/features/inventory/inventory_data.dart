import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/domain/profile.dart';

const vehicleTypes = {
  'pickup': 'Pickup',
  'box_truck': 'Box Truck',
  'light_duty': 'Light Duty Truck',
  'medium_duty': 'Medium Duty Truck',
  'heavy_duty': 'Heavy Duty Truck',
  'container': 'Container Truck',
};
const fleetStatuses = {
  'available': 'Tersedia',
  'in_use': 'Sedang dipakai',
  'maintenance': 'Perawatan',
};
const cargoCategories = {
  'general': 'Barang umum',
  'electronics': 'Elektronik',
  'food_beverage': 'Makanan dan minuman',
  'industrial': 'Barang industri',
  'fragile': 'Barang pecah belah',
  'other': 'Lainnya',
};
const cargoStatuses = {
  'pending': 'Menunggu',
  'allocated': 'Dialokasikan',
  'loaded': 'Dimuat',
  'in_transit': 'Dalam perjalanan',
  'unloaded': 'Dibongkar',
  'delivered': 'Terkirim',
};

enum InventoryKind {
  fleet(
    'fleets',
    'Armada',
    'kendaraan',
    'fleet_code',
    'vehicle_name',
    'vehicle_type',
  ),
  cargo('cargos', 'Muatan', 'muatan', 'cargo_code', 'cargo_name', 'category');

  const InventoryKind(
    this.table,
    this.title,
    this.item,
    this.codeColumn,
    this.nameColumn,
    this.categoryColumn,
  );
  final String table;
  final String title;
  final String item;
  final String codeColumn;
  final String nameColumn;
  final String categoryColumn;
  bool get isFleet => this == fleet;
  Map<String, String> get categories =>
      isFleet ? vehicleTypes : cargoCategories;
  Map<String, String> get statuses => isFleet ? fleetStatuses : cargoStatuses;
  bool canAdd(UserRole role) =>
      role == UserRole.admin || (!isFleet && role == UserRole.warehouse);
}

typedef CatalogScope = ({String accountId, UserRole role, InventoryKind kind});
typedef DriverScope = ({String accountId, UserRole role});

class InventoryRecord {
  InventoryRecord(this.kind, Map<String, dynamic> values)
    : values = Map.unmodifiable(values);
  final InventoryKind kind;
  final Map<String, dynamic> values;
  String get id => text('id');
  String get code => text(kind.codeColumn);
  String get name => text(kind.nameColumn);
  String get category => text(kind.categoryColumn);
  String get status => text('status');
  bool get active => kind.isFleet && flag('is_active');
  String? get driverId => values['assigned_driver_id'] as String?;
  String text(String key) => values[key] as String? ?? '';
  num number(String key) => values[key] as num;
  bool flag(String key) => values[key] as bool? ?? false;
  bool canEdit(UserRole role) =>
      kind.canAdd(role) && (kind.isFleet || status == 'pending');
  bool matches(String query) {
    final haystack = [
      code,
      name,
      text('destination'),
      text('license_plate'),
      kind.categories[category] ?? category,
    ].join(' ').toLowerCase();
    final words = query.trim().toLowerCase().split(RegExp(r'\s+'));
    final plate = text('license_plate').replaceAll(' ', '').toLowerCase();
    return words.every(haystack.contains) ||
        (kind.isFleet && plate.contains(words.join()));
  }
}

class DriverOption {
  const DriverOption(this.id, this.name, this.active);
  final String id;
  final String name;
  final bool active;
}

abstract interface class InventoryRepository {
  Future<List<InventoryRecord>> list(InventoryKind kind);
  Future<List<DriverOption>> drivers();
  Future<void> insert(InventoryKind kind, Map<String, Object?> fields);
  Future<void> update(
    InventoryKind kind,
    String id,
    Map<String, Object?> fields,
  );
  Future<void> deleteCargo(String id);
}

class SupabaseInventoryRepository implements InventoryRepository {
  SupabaseInventoryRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<InventoryRecord>> list(InventoryKind kind) async {
    const pageSize = 250;
    final records = <InventoryRecord>[];
    String? cursor;
    while (true) {
      final selection = client.from(kind.table).select();
      final page =
          await (cursor == null ? selection : selection.gt('id', cursor))
              .order('id', ascending: true)
              .limit(pageSize);
      final batch = page.map((row) => InventoryRecord(kind, row)).toList();
      records.addAll(batch);
      if (batch.length < pageSize) break;
      cursor = batch.last.id;
    }
    return records..sort((a, b) => a.code.compareTo(b.code));
  }

  @override
  Future<List<DriverOption>> drivers() async {
    final rows = await client.rpc<List<dynamic>>('fleet_driver_directory');
    return [
      for (final row in rows)
        DriverOption(
          row['id'] as String,
          row['full_name'] as String,
          row['is_active'] as bool,
        ),
    ];
  }

  @override
  Future<void> insert(InventoryKind kind, Map<String, Object?> fields) async {
    await client.from(kind.table).insert(fields);
  }

  @override
  Future<void> update(
    InventoryKind kind,
    String id,
    Map<String, Object?> fields,
  ) async {
    final row = await client
        .from(kind.table)
        .update(fields)
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (row == null) throw const InventoryConflict();
  }

  @override
  Future<void> deleteCargo(String id) async {
    final row = await client
        .from('cargos')
        .delete()
        .eq('id', id)
        .select('id')
        .maybeSingle();
    if (row == null) throw const InventoryConflict();
  }
}

final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (_) => SupabaseInventoryRepository(Supabase.instance.client),
);
final catalogProvider = FutureProvider.autoDispose
    .family<List<InventoryRecord>, CatalogScope>(
      (ref, scope) => ref.watch(inventoryRepositoryProvider).list(scope.kind),
    );
final driverDirectoryProvider = FutureProvider.autoDispose
    .family<List<DriverOption>, DriverScope>(
      (ref, _) => ref.watch(inventoryRepositoryProvider).drivers(),
    );

class InventoryConflict implements Exception {
  const InventoryConflict();
}

String inventoryError(Object error) {
  if (error is InventoryConflict) {
    return 'Data sudah berubah atau akses dibatasi. Muat ulang daftar.';
  }
  if (error is PostgrestException) {
    return switch (error.code) {
      '23505' =>
        error.message.contains('plate')
            ? 'Nomor polisi sudah digunakan.'
            : 'Kode sudah digunakan.',
      '23514' || '23503' || '22003' =>
        'Nilai atau perubahan status tidak valid. Periksa data dan penugasan.',
      '42501' => 'Akun ini tidak memiliki izin untuk tindakan tersebut.',
      _ => 'Data belum dapat diproses. Coba lagi.',
    };
  }
  return 'Gagal menghubungi server. Periksa koneksi dan coba lagi.';
}

String quantityText(num value, {int decimals = 2}) {
  final fixed = value.toStringAsFixed(decimals);
  return decimals == 0 ? fixed : fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

num volumeM3(num length, num width, num height) =>
    length * width * height / 1000000;
