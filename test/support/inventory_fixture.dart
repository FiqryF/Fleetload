import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';

class InventoryFixture implements InventoryRepository {
  InventoryFixture(this.role);
  final UserRole role;
  final _fleet = <Map<String, Object?>>[
    for (var i = 1; i <= 5; i++)
      {
        'id': 'fleet-$i',
        'fleet_code': 'FLT-0$i',
        'vehicle_name': const [
          'Box Truck Pasteur',
          'Pickup Cikutra',
          'Truk Cibiru',
          'Truk Rancaekek',
          'Container Gedebage',
        ][i - 1],
        'vehicle_type': vehicleTypes.keys.elementAt(i - 1),
        'license_plate': 'ZZ 900$i QA',
        'cargo_length_cm': 400,
        'cargo_width_cm': 200,
        'cargo_height_cm': 200,
        'max_payload_kg': i * 1200,
        'volume_m3': 16,
        'assigned_driver_id': i == 1 ? 'driver-test' : null,
        'status': i == 3 ? 'maintenance' : 'available',
        'is_active': i != 4,
      },
  ];
  final _cargo = <Map<String, Object?>>[
    for (var i = 1; i <= 10; i++)
      {
        'id': 'cargo-$i',
        'cargo_code': 'CGO-0$i',
        'cargo_name': const [
          'Monitor kerja',
          'Karton tekstil',
          'Minuman kemasan',
          'Komponen pompa',
          'Paket keramik',
          'Rak lipat',
          'Alat tulis',
          'Pemindai dokumen',
          'Kopi kemasan',
          'Panel mesin',
        ][i - 1],
        'category': cargoCategories.keys.elementAt(i % cargoCategories.length),
        'destination': i.isEven ? 'Cimahi' : 'Bandung',
        'length_cm': 50,
        'width_cm': 40,
        'height_cm': 20,
        'weight_kg': 10,
        'quantity': i,
        'unit_volume_m3': .04,
        'total_volume_m3': i * .04,
        'total_weight_kg': i * 10,
        'is_fragile': i.isOdd,
        'is_stackable': i.isEven,
        'allow_rotation': i.isEven,
        'status': i == 3 ? 'allocated' : 'pending',
      },
  ];
  int _sequence = 20;
  bool failRead = false;
  Future<void>? readGate;

  List<Map<String, Object?>> _rows(InventoryKind kind) =>
      kind.isFleet ? _fleet : _cargo;

  @override
  Future<List<InventoryRecord>> list(InventoryKind kind) async {
    await readGate;
    if (failRead) throw StateError('Fixture read failed');
    return [
      for (final row in _rows(kind))
        if (role == UserRole.admin ||
            (role == UserRole.warehouse &&
                (!kind.isFleet || row['is_active'] == true)) ||
            (role == UserRole.driver &&
                kind.isFleet &&
                row['assigned_driver_id'] == 'driver-test'))
          InventoryRecord(kind, row),
    ];
  }

  @override
  Future<List<DriverOption>> drivers() async => const [
    DriverOption('driver-test', 'Pengemudi Demo', true),
  ];

  @override
  Future<void> insert(InventoryKind kind, Map<String, Object?> fields) async {
    _rows(kind).add({
      'id': 'record-${++_sequence}',
      'status': 'pending',
      'is_active': true,
      ...fields,
    });
    _recalculate(kind, _rows(kind).last);
  }

  @override
  Future<void> update(
    InventoryKind kind,
    String id,
    Map<String, Object?> fields,
  ) async {
    final row = _rows(kind).firstWhere((row) => row['id'] == id)
      ..addAll(fields);
    _recalculate(kind, row);
  }

  void _recalculate(InventoryKind kind, Map<String, Object?> row) {
    final prefix = kind.isFleet ? 'cargo_' : '';
    final volume = volumeM3(
      row['${prefix}length_cm'] as num,
      row['${prefix}width_cm'] as num,
      row['${prefix}height_cm'] as num,
    );
    if (kind.isFleet) {
      row['volume_m3'] = volume;
    } else {
      final quantity = row['quantity'] as num;
      row['unit_volume_m3'] = volume;
      row['total_volume_m3'] = volume * quantity;
      row['total_weight_kg'] = (row['weight_kg'] as num) * quantity;
    }
  }

  @override
  Future<void> deleteCargo(String id) async =>
      _cargo.removeWhere((row) => row['id'] == id);
}
