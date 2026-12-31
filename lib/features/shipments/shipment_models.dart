import 'package:latlong2/latlong.dart';

enum ShipmentStatus {
  scheduled('scheduled', 'Terjadwal'),
  ready('ready_to_depart', 'Siap berangkat'),
  transit('in_transit', 'Dalam perjalanan'),
  arrived('arrived', 'Tiba'),
  unloading('unloading', 'Sedang bongkar'),
  completed('completed', 'Selesai'),
  cancelled('cancelled', 'Dibatalkan');

  const ShipmentStatus(this.value, this.label);
  final String value;
  final String label;
  bool get active => this != completed && this != cancelled;
  static ShipmentStatus parse(String value) =>
      values.firstWhere((status) => status.value == value);
}

class ShipmentStop {
  const ShipmentStop(this.name, this.address, this.point);
  final String name;
  final String address;
  final LatLng point;

  static bool valid(num latitude, num longitude) =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  factory ShipmentStop.fromRow(Map<String, dynamic> row, String prefix) =>
      ShipmentStop(
        row['${prefix}_name'] as String,
        row['${prefix}_address'] as String,
        LatLng(
          (row['${prefix}_latitude'] as num).toDouble(),
          (row['${prefix}_longitude'] as num).toDouble(),
        ),
      );

  Map<String, Object> parameters(String prefix) => {
    'p_${prefix}_name': name,
    'p_${prefix}_address': address,
    'p_${prefix}_latitude': point.latitude,
    'p_${prefix}_longitude': point.longitude,
  };
}

class Shipment {
  Shipment.fromRow(Map<String, dynamic> row)
    : id = row['id'] as String,
      code = row['shipment_code'] as String,
      allocationId = row['allocation_id'] as String,
      fleetId = row['fleet_id'] as String,
      driverId = row['driver_id'] as String,
      vehicle = row['vehicle_name'] as String,
      plate = row['license_plate'] as String,
      driver = row['driver_name'] as String,
      origin = ShipmentStop.fromRow(row, 'origin'),
      destination = ShipmentStop.fromRow(row, 'destination'),
      scheduled = DateTime.parse(row['scheduled_departure_at'] as String),
      notes = row['notes'] as String,
      status = ShipmentStatus.parse(row['status'] as String),
      distanceKm = (row['estimated_distance_km'] as num?)?.toDouble(),
      durationSeconds = (row['estimated_duration_seconds'] as num?)?.toInt();

  final String id,
      code,
      allocationId,
      fleetId,
      driverId,
      vehicle,
      plate,
      driver,
      notes;
  final ShipmentStop origin, destination;
  final DateTime scheduled;
  final ShipmentStatus status;
  final double? distanceKm;
  final int? durationSeconds;
}

class ShipmentLocation {
  ShipmentLocation.fromRow(Map<String, dynamic> row)
    : shipmentId = row['shipment_id'] as String,
      point = LatLng(
        (row['latitude'] as num).toDouble(),
        (row['longitude'] as num).toDouble(),
      ),
      accuracy = (row['accuracy_m'] as num).toDouble(),
      heading = (row['heading_degrees'] as num?)?.toDouble(),
      recordedAt = DateTime.parse(row['recorded_at'] as String),
      receivedAt = DateTime.parse(row['received_at'] as String);

  final String shipmentId;
  final LatLng point;
  final double accuracy;
  final double? heading;
  final DateTime recordedAt, receivedAt;

  bool isStale(DateTime now) =>
      now.difference(recordedAt) >= const Duration(seconds: 75) ||
      now.difference(receivedAt) >= const Duration(seconds: 75);
}

class ShipmentAllocation {
  ShipmentAllocation.fromRow(Map<String, dynamic> row)
    : id = row['id'] as String,
      code = row['allocation_code'] as String,
      physicalStatus = row['physical_status'] as String,
      vehicle = (row['fleets'] as Map)['vehicle_name'] as String,
      plate = (row['fleets'] as Map)['license_plate'] as String,
      driverId = (row['fleets'] as Map)['assigned_driver_id'] as String;

  final String id, code, physicalStatus, vehicle, plate, driverId;
}

class ShipmentDetail {
  const ShipmentDetail(this.shipment, this.summary, this.events);
  final Shipment shipment;
  final Map<String, dynamic> summary;
  final List<Map<String, dynamic>> events;
}

typedef ShipmentQuery = ({
  String accountId,
  bool history,
  bool activeOnly,
  ShipmentStatus? status,
  String search,
  String? fleetId,
  DateTime? day,
  int page,
});

const shipmentPageSize = 25;

String physicalStatusLabel(String? value) => switch (value) {
  'waiting_loading' => 'Menunggu muat',
  'loading_in_progress' => 'Sedang muat',
  'loading_completed' => 'Muat terverifikasi',
  'ready_for_unloading' => 'Siap bongkar',
  'unloading_in_progress' => 'Sedang bongkar',
  'unloading_completed' => 'Bongkar terverifikasi',
  _ => 'Status fisik belum tersedia',
};
