import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/domain/profile.dart';

typedef ReportRow = Map<String, dynamic>;
typedef DashboardScope = ({String accountId, UserRole role});

ReportRow object(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

List<ReportRow> records(Object? value) =>
    value is List ? value.map(object).toList(growable: false) : const [];

num amount(ReportRow row, String key) => (row[key] as num?) ?? 0;

String number(Object? value) {
  if (value is! num) return '—';
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
}

DateTime jakarta(DateTime value) => value.toUtc().add(const Duration(hours: 7));
String dateKey(DateTime value) => value.toIso8601String().substring(0, 10);
String wib(Object? value, {bool dateOnly = false}) {
  final parsed = DateTime.tryParse(value?.toString() ?? '');
  if (parsed == null) return '—';
  final local = jakarta(parsed);
  return dateOnly
      ? dateKey(local)
      : '${dateKey(local)} ${local.toIso8601String().substring(11, 16)} WIB';
}

const operationalLabels = <String, String>{
  'available': 'Tersedia',
  'in_use': 'Dipakai',
  'maintenance': 'Perawatan',
  'inactive': 'Nonaktif',
  'pending': 'Menunggu',
  'allocated': 'Dialokasikan',
  'loaded': 'Dimuat',
  'unloaded': 'Dibongkar',
  'delivered': 'Terkirim',
  'draft': 'Draf',
  'confirmed': 'Terkonfirmasi',
  'fulfilled': 'Terpenuhi',
  'scheduled': 'Terjadwal',
  'ready_to_depart': 'Siap berangkat',
  'in_transit': 'Dalam perjalanan',
  'arrived': 'Tiba',
  'unloading': 'Pembongkaran',
  'completed': 'Selesai',
  'cancelled': 'Dibatalkan',
  'waiting_loading': 'Menunggu muat',
  'loading_in_progress': 'Sedang muat',
  'loading_completed': 'Muat selesai',
  'ready_for_unloading': 'Siap bongkar',
  'unloading_in_progress': 'Sedang bongkar',
  'unloading_completed': 'Bongkar selesai',
  'allocation_confirmed': 'Alokasi terkonfirmasi',
  'load_accepted': 'Scan muat diterima',
  'load_rejected': 'Scan muat ditolak',
  'unload_accepted': 'Scan bongkar diterima',
  'unload_rejected': 'Scan bongkar ditolak',
  'departed': 'Berangkat',
};

String statusLabel(Object? value) =>
    operationalLabels[value] ?? (value?.toString().replaceAll('_', ' ') ?? '—');

enum ReportType {
  fleet('Armada', ['available', 'in_use', 'maintenance', 'inactive']),
  cargo('Muatan', [
    'pending',
    'allocated',
    'loaded',
    'in_transit',
    'unloaded',
    'delivered',
  ]),
  allocation('Alokasi', ['draft', 'confirmed', 'fulfilled', 'cancelled']),
  shipment('Pengiriman', [
    'scheduled',
    'ready_to_depart',
    'in_transit',
    'arrived',
    'unloading',
    'completed',
    'cancelled',
  ]);

  const ReportType(this.label, this.statuses);
  final String label;
  final List<String> statuses;
  String get dateLabel =>
      this == shipment ? 'Jadwal berangkat' : 'Tanggal dibuat';
}

typedef ReportFilter = ({
  ReportType type,
  String? from,
  String? through,
  String? status,
  String search,
  String? vehicle,
  int offset,
});

class ReportingRepository {
  const ReportingRepository(this.client);
  final SupabaseClient client;

  Future<ReportRow> dashboard() async =>
      object(await client.rpc('operations_dashboard'));

  Future<ReportRow> report(ReportFilter filter, {int limit = 25}) async =>
      object(
        await client.rpc(
          'operational_report',
          params: {
            'p_kind': filter.type.name,
            'p_from': filter.from,
            'p_through': filter.through,
            'p_status': filter.status,
            'p_search': filter.search,
            'p_vehicle': filter.vehicle,
            'p_offset': filter.offset,
            'p_limit': limit,
          },
        ),
      );

  Future<List<ReportRow>> vehicles() async => records(
    await client
        .from('fleets')
        .select('id,fleet_code,vehicle_name')
        .order('fleet_code'),
  );
}

final reportingRepositoryProvider = Provider(
  (_) => ReportingRepository(Supabase.instance.client),
);

final dashboardProvider = FutureProvider.autoDispose
    .family<ReportRow, DashboardScope>(
      (ref, _) => ref.watch(reportingRepositoryProvider).dashboard(),
      retry: (_, _) => null,
    );

final reportProvider = FutureProvider.autoDispose
    .family<ReportRow, ({String accountId, ReportFilter filter})>(
      (ref, scope) =>
          ref.watch(reportingRepositoryProvider).report(scope.filter),
      retry: (_, _) => null,
    );

final reportVehiclesProvider = FutureProvider.autoDispose
    .family<List<ReportRow>, String>(
      (ref, _) => ref.watch(reportingRepositoryProvider).vehicles(),
      retry: (_, _) => null,
    );
