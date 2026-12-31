import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'road_routes.dart';
import 'shipment_models.dart';

enum ShipmentChange { shipments, location, refresh }

typedef ShipmentUpdate = ({ShipmentChange kind, int version});

class ShipmentRepository {
  ShipmentRepository(this.client);
  final SupabaseClient client;

  Future<List<Shipment>> list(ShipmentQuery request) async {
    var query = client.from('shipments').select();
    if (request.history) {
      query = query.inFilter('status', ['completed', 'cancelled']);
    }
    if (request.activeOnly) {
      query = query.inFilter(
        'status',
        ShipmentStatus.values
            .where((s) => s.active)
            .map((s) => s.value)
            .toList(),
      );
    }
    if (request.status != null) {
      query = query.eq('status', request.status!.value);
    }
    if (request.fleetId != null) query = query.eq('fleet_id', request.fleetId!);
    if (request.day case final day?) {
      final end = DateTime(day.year, day.month, day.day + 1);
      query = query
          .gte('scheduled_departure_at', day.toUtc().toIso8601String())
          .lt('scheduled_departure_at', end.toUtc().toIso8601String());
    }
    final search = request.search
        .replaceAll(RegExp(r'[,().%_\\"]'), ' ')
        .trim();
    if (search.isNotEmpty) {
      query = query.or(
        [
          'shipment_code',
          'vehicle_name',
          'license_plate',
          'driver_name',
          'destination_name',
        ].map((field) => '$field.ilike.%$search%').join(','),
      );
    }
    final start = request.page * shipmentPageSize;
    final rows = await query
        .order('scheduled_departure_at', ascending: false)
        .order('id')
        .range(start, start + shipmentPageSize);
    return rows.map(Shipment.fromRow).toList();
  }

  Future<Map<ShipmentStatus, int>> statistics() async {
    final rows = await client.rpc<List<dynamic>>('shipment_statistics');
    return {
      for (final row in rows)
        ShipmentStatus.parse(row['status'] as String): (row['total'] as num)
            .toInt(),
    };
  }

  Future<List<ShipmentAllocation>> allocations() async {
    final rows = await client
        .from('load_allocations')
        .select(
          'id,allocation_code,physical_status,fleets!inner(vehicle_name,license_plate,assigned_driver_id)',
        )
        .eq('status', 'confirmed')
        .eq('fleets.status', 'available')
        .eq('fleets.is_active', true)
        .not('fleets.assigned_driver_id', 'is', null)
        .inFilter('physical_status', [
          'waiting_loading',
          'loading_in_progress',
          'loading_completed',
        ])
        .order('confirmed_at', ascending: false)
        .limit(100);
    return rows.map(ShipmentAllocation.fromRow).toList();
  }

  Future<Map<String, String>> drivers() async {
    final rows = await client.rpc<List<dynamic>>('fleet_driver_directory');
    return {
      for (final row in rows) row['id'] as String: row['full_name'] as String,
    };
  }

  Future<Map<String, String>> fleets() async {
    final rows = await client
        .from('fleets')
        .select('id,license_plate')
        .order('license_plate')
        .limit(200);
    return {
      for (final row in rows)
        row['id'] as String: row['license_plate'] as String,
    };
  }

  Future<ShipmentDetail> detail(String id) async {
    final (row, summary, events) = await (
      client.from('shipments').select().eq('id', id).single(),
      client.rpc<Map<String, dynamic>>(
        'shipment_summary',
        params: {'p_id': id},
      ),
      client
          .from('shipment_events')
          .select('event_type,created_at')
          .eq('shipment_id', id)
          .order('id', ascending: false)
          .limit(40),
    ).wait;
    return ShipmentDetail(Shipment.fromRow(row), summary, events);
  }

  Future<Map<String, ShipmentLocation>> locations(List<String> ids) async {
    if (ids.isEmpty) return {};
    final rows = await client
        .from('shipment_latest_locations')
        .select()
        .inFilter('shipment_id', ids)
        .limit(ids.length);
    return {
      for (final row in rows)
        row['shipment_id'] as String: ShipmentLocation.fromRow(row),
    };
  }

  Future<Shipment> save({
    String? id,
    required String allocationId,
    required ShipmentStop origin,
    required ShipmentStop destination,
    required DateTime scheduled,
    required String notes,
    RoadRoute? estimate,
  }) async {
    final row = await client.rpc<Map<String, dynamic>>(
      'save_shipment',
      params: {
        'p_id': id,
        'p_allocation_id': allocationId,
        ...origin.parameters('origin'),
        ...destination.parameters('destination'),
        'p_departure': scheduled.toUtc().toIso8601String(),
        'p_notes': notes,
        'p_distance_km': estimate?.kilometers,
        'p_duration_seconds': estimate?.durationSeconds,
      },
    );
    return Shipment.fromRow(row);
  }

  Future<Shipment> transition(String id, String action) async {
    final row = await client.rpc<Map<String, dynamic>>(
      'transition_shipment',
      params: {'p_id': id, 'p_action': action},
    );
    return Shipment.fromRow(row);
  }

  Future<ShipmentLocation> submit(String shipmentId, Position fix) async {
    final row = await client.rpc<Map<String, dynamic>>(
      'submit_shipment_location',
      params: {
        'p_id': shipmentId,
        'p_latitude': fix.latitude,
        'p_longitude': fix.longitude,
        'p_accuracy': fix.accuracy,
        'p_speed': fix.speed >= 0 && fix.speed <= 100 ? fix.speed : null,
        'p_heading':
            fix.speed > 1 &&
                fix.headingAccuracy > 0 &&
                fix.headingAccuracy <= 45 &&
                fix.heading >= 0 &&
                fix.heading < 360
            ? fix.heading
            : null,
        'p_recorded_at': fix.timestamp.toUtc().toIso8601String(),
      },
    );
    return ShipmentLocation.fromRow(row);
  }

  Stream<ShipmentUpdate> changes(String accountId) {
    RealtimeChannel? channel;
    Timer? timer, debounce;
    var subscribed = false;
    var pendingShipments = false;
    var version = 0;
    late final StreamController<ShipmentUpdate> stream;
    void emit(ShipmentChange kind) {
      if (!stream.isClosed) stream.add((kind: kind, version: ++version));
    }

    void queue(ShipmentChange change) {
      if (stream.isClosed) return;
      pendingShipments |= change == ShipmentChange.shipments;
      debounce ??= Timer(const Duration(milliseconds: 600), () {
        debounce = null;
        emit(
          pendingShipments ? ShipmentChange.refresh : ShipmentChange.location,
        );
        pendingShipments = false;
      });
    }

    stream = StreamController(
      onListen: () {
        channel = client
            .channel(
              'fleetload-shipments:$accountId:${DateTime.now().microsecondsSinceEpoch}',
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'shipments',
              callback: (_) => queue(ShipmentChange.shipments),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'shipment_latest_locations',
              callback: (_) => queue(ShipmentChange.location),
            )
            .subscribe((status, _) {
              subscribed = status == RealtimeSubscribeStatus.subscribed;
              if (subscribed) queue(ShipmentChange.shipments);
            });
        var ticks = 0;
        timer = Timer.periodic(const Duration(seconds: 30), (_) {
          if (!subscribed || ++ticks % 3 == 0) {
            emit(ShipmentChange.refresh);
          } else {
            emit(ShipmentChange.location);
          }
        });
      },
      onCancel: () async {
        debounce?.cancel();
        timer?.cancel();
        if (channel case final current?) await client.removeChannel(current);
      },
    );
    return stream.stream;
  }
}

final shipmentRepositoryProvider = Provider<ShipmentRepository>(
  (ref) => ShipmentRepository(Supabase.instance.client),
);
final shipmentChangesProvider = StreamProvider.autoDispose
    .family<ShipmentUpdate, String>(
      (ref, id) => ref.watch(shipmentRepositoryProvider).changes(id),
    );
final shipmentListProvider = FutureProvider.autoDispose
    .family<List<Shipment>, ShipmentQuery>(
      (ref, query) => ref.watch(shipmentRepositoryProvider).list(query),
      retry: (_, _) => null,
    );
final shipmentDetailProvider = FutureProvider.autoDispose
    .family<ShipmentDetail, ({String accountId, String shipmentId})>(
      (ref, scope) =>
          ref.watch(shipmentRepositoryProvider).detail(scope.shipmentId),
      retry: (_, _) => null,
    );
final shipmentStatsProvider = FutureProvider.autoDispose
    .family<Map<ShipmentStatus, int>, String>(
      (ref, _) => ref.watch(shipmentRepositoryProvider).statistics(),
      retry: (_, _) => null,
    );
final activeAllocationShipmentProvider = FutureProvider.autoDispose
    .family<Shipment?, ({String accountId, String allocationId})>((
      ref,
      scope,
    ) async {
      final row = await ref
          .watch(shipmentRepositoryProvider)
          .client
          .from('shipments')
          .select()
          .eq('allocation_id', scope.allocationId)
          .inFilter(
            'status',
            ShipmentStatus.values
                .where((s) => s.active)
                .map((s) => s.value)
                .toList(),
          )
          .maybeSingle();
      return row == null ? null : Shipment.fromRow(row);
    }, retry: (_, _) => null);

String shipmentError(Object error) {
  if (error is PostgrestException) {
    return switch (error.code) {
      'PGRST202' || 'PGRST205' || '42P01' => 'Modul pengiriman belum tersedia di server. Terapkan migrasi Phase 2.5.',
      '42501' => 'Akun ini tidak memiliki izin untuk tindakan tersebut.',
      '23505' =>
        'Alokasi, armada, atau pengemudi sudah memiliki pengiriman aktif.',
      '23514' || '22023' => error.message,
      _ => 'Server tidak dapat menyelesaikan permintaan pengiriman.',
    };
  }
  return 'Terjadi gangguan saat menghubungi server. Coba lagi.';
}
