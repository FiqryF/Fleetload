import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/ui.dart';
import '../allocation/data/allocation_repository.dart';
import '../allocation/domain/allocation_models.dart';
import '../auth/domain/profile.dart';
import '../visualization/allocation_viewer_panel.dart';
import 'driver_tracking.dart';
import 'road_routes.dart';
import 'shipment_form.dart';
import 'shipment_map.dart';
import 'shipment_models.dart';
import 'shipment_repository.dart';

enum ShipmentWorkspaceMode { overview, tasks, map, history }

class ShipmentWorkspace extends ConsumerStatefulWidget {
  const ShipmentWorkspace({
    super.key,
    required this.accountId,
    required this.role,
    required this.mode,
    this.fullBleed = false,
  });
  final String accountId;
  final UserRole role;
  final ShipmentWorkspaceMode mode;
  final bool fullBleed;

  @override
  ConsumerState<ShipmentWorkspace> createState() => _ShipmentWorkspaceState();
}

class _ShipmentWorkspaceState extends ConsumerState<ShipmentWorkspace> {
  final _searchController = TextEditingController();
  Timer? _searchTimer;
  String _search = '';
  String? _selectedId, _fleetId;
  ShipmentStatus? _status;
  DateTime? _day;
  int _page = 0;
  bool _map = false;
  bool _fetchingLocations = false;
  final _locations = <String, ShipmentLocation>{};

  bool get _admin => widget.role == UserRole.admin;
  bool get _mapMode => _map || widget.mode == ShipmentWorkspaceMode.map;
  bool get _history => widget.mode == ShipmentWorkspaceMode.history;
  ShipmentQuery get _query => (
    accountId: widget.accountId,
    history: _history,
    activeOnly: _mapMode || widget.mode == ShipmentWorkspaceMode.tasks,
    status: _mapMode ? null : _status,
    search: _mapMode ? '' : _search,
    fleetId: _mapMode ? null : _fleetId,
    day: _mapMode ? null : _day,
    page: _page,
  );

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(shipmentListProvider(_query));
    if (_admin) ref.invalidate(shipmentStatsProvider(widget.accountId));
  }

  Future<void> _refreshLocations(List<Shipment> rows) async {
    if (_fetchingLocations || !_mapMode) return;
    _fetchingLocations = true;
    try {
      final locations = await ref
          .read(shipmentRepositoryProvider)
          .locations(
            rows.where((s) => s.status.active).map((s) => s.id).toList(),
          );
      if (mounted) {
        setState(() {
          _locations
            ..clear()
            ..addAll(locations);
        });
      }
    } catch (_) {
      // The last known position stays visible and will become stale.
      if (mounted) setState(() {});
    } finally {
      _fetchingLocations = false;
    }
  }

  Future<void> _open(Shipment shipment) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => ShipmentDetailSheet(
        accountId: widget.accountId,
        role: widget.role,
        id: shipment.id,
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _create() async {
    final saved = await showModalBottomSheet<Shipment>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => const ShipmentForm(),
    );
    if (mounted && saved != null) {
      _refresh();
      await _open(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) != false;
    final query = _query;
    final records = ref.watch(shipmentListProvider(query));
    if (active) {
      ref.listen(shipmentChangesProvider(widget.accountId), (_, next) {
        final change = next.asData?.value.kind;
        if (change == null) return;
        if (change != ShipmentChange.location) _refresh();
        if (_mapMode) unawaited(_refreshLocations(records.asData?.value ?? []));
      });
      ref.listen(shipmentListProvider(query), (_, next) {
        if (_mapMode) {
          if (next.asData case final data?) {
            unawaited(_refreshLocations(data.value));
          }
        }
      });
    }
    final rows = records.asData?.value;
    if (active &&
        _mapMode &&
        rows != null &&
        !_fetchingLocations &&
        rows.isNotEmpty &&
        rows.any((shipment) => !_locations.containsKey(shipment.id))) {
      // Realtime and polling own subsequent location refreshes.
      if (!_initialLocationPages.contains(query)) {
        _initialLocationPages.add(query);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && active) unawaited(_refreshLocations(rows));
        });
      }
    }
    if (widget.fullBleed && (_mapMode || widget.mode == ShipmentWorkspaceMode.tasks)) {
      return records.when(
        loading: () => const Center(child: BusyIndicator()),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(FleetSpace.lg),
          child: _ShipmentNotice(text: shipmentError(error), onRetry: _refresh),
        ),
        data: (data) => _fullBleedTracking(
          data.take(shipmentPageSize).toList(),
          active,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_admin && widget.mode == ShipmentWorkspaceMode.overview) ...[
          _AdminOverview(
            accountId: widget.accountId,
            map: _map,
            onSwitch: () => setState(() {
              _map = !_map;
              _page = 0;
              _selectedId = null;
            }),
            onCreate: _create,
          ),
          const SizedBox(height: 20),
          if (!_mapMode) _filters(context),
        ],
        if (_history)
          Padding(
            padding: const EdgeInsets.only(bottom: FleetSpace.md),
            child: FleetQuickAccessTile(
              icon: Icons.qr_code_2_outlined,
              label: 'Riwayat verifikasi QR',
              subtitle: 'Log pemindaian muat & bongkar',
              onTap: () => context.push(rolePath(widget.role, 'riwayat-qr')),
            ),
          ),
        records.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: BusyIndicator()),
          ),
          error: (error, _) =>
              _ShipmentNotice(text: shipmentError(error), onRetry: _refresh),
          data: (data) {
            final visible = data.take(shipmentPageSize).toList();
            if (_mapMode) return _tracking(visible, active);
            if (visible.isEmpty) {
              return EmptyPanel(
                icon: Icons.local_shipping_outlined,
                title: _history
                    ? 'Belum ada riwayat pengiriman'
                    : 'Belum ada pengiriman',
                description:
                    (_search.isNotEmpty ||
                        _status != null ||
                        _fleetId != null ||
                        _day != null)
                    ? 'Ubah filter untuk melihat hasil lain.'
                    : _admin
                    ? 'Jadwalkan pengiriman dari alokasi terkonfirmasi.'
                    : 'Pengiriman akan tampil setelah dijadwalkan.',
              );
            }
            return Column(
              children: [
                for (final shipment in visible)
                  _ShipmentRow(
                    shipment: shipment,
                    onTap: () => _open(shipment),
                  ),
                if (_page > 0 || data.length > shipmentPageSize)
                  _paging(data.length > shipmentPageSize),
              ],
            );
          },
        ),
      ],
    );
  }

  final _initialLocationPages = <ShipmentQuery>{};

  Widget _filters(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Cari kode, kendaraan, pengemudi, atau tujuan',
          ),
          onChanged: (search) {
            _searchTimer?.cancel();
            _searchTimer = Timer(const Duration(milliseconds: 350), () {
              if (mounted) {
                setState(() {
                  _search = search.trim();
                  _page = 0;
                });
              }
            });
          },
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              PopupMenuButton<ShipmentStatus>(
                tooltip: 'Filter status',
                onSelected: (status) => setState(() {
                  _status = status;
                  _page = 0;
                }),
                itemBuilder: (_) => [
                  for (final status in ShipmentStatus.values)
                    PopupMenuItem(value: status, child: Text(status.label)),
                ],
                child: Chip(
                  label: Text(_status?.label ?? 'Semua status'),
                  avatar: const Icon(Icons.tune, size: 16),
                ),
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(
                  _day == null
                      ? 'Tanggal'
                      : shipmentDate(_day!).split(' · ').first,
                ),
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _day ?? now,
                    firstDate: DateTime(now.year - 2),
                    lastDate: DateTime(now.year + 4),
                  );
                  if (mounted && picked != null) {
                    setState(() {
                      _day = picked;
                      _page = 0;
                    });
                  }
                },
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: const Icon(Icons.local_shipping_outlined, size: 16),
                label: Text(_fleetId == null ? 'Armada' : 'Armada dipilih'),
                onPressed: () async {
                  final load = ref.read(shipmentRepositoryProvider).fleets();
                  final fleet = await showDialog<String>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const Text('Filter armada'),
                      content: SizedBox(
                        width: 360,
                        child: FutureBuilder(
                          future: load,
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return Text(shipmentError(snapshot.error!));
                            }
                            if (!snapshot.hasData) {
                              return const LinearProgressIndicator();
                            }
                            return ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 400),
                              child: ListView(
                                shrinkWrap: true,
                                children: [
                                  ListTile(
                                    title: const Text('Semua armada'),
                                    onTap: () => Navigator.pop(context, ''),
                                  ),
                                  for (final entry in snapshot.data!.entries)
                                    ListTile(
                                      title: Text(entry.value),
                                      onTap: () =>
                                          Navigator.pop(context, entry.key),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  );
                  if (mounted && fleet != null) {
                    setState(() {
                      _fleetId = fleet.isEmpty ? null : fleet;
                      _page = 0;
                    });
                  }
                },
              ),
              if (_status != null || _day != null || _fleetId != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() {
                    _status = null;
                    _day = null;
                    _fleetId = null;
                    _page = 0;
                  }),
                  child: const Text('Reset filter'),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );

  Widget _fullBleedTracking(List<Shipment> rows, bool active) {
    final selected =
        rows.where((s) => s.id == _selectedId).firstOrNull ?? rows.firstOrNull;
    final locations = rows
        .map((s) => _locations[s.id])
        .whereType<ShipmentLocation>()
        .toList();
    final selectedLocation = _locations[selected?.id];
    final mapCaption = selected == null
        ? 'Belum ada pengiriman aktif'
        : selectedLocation == null
        ? 'Lokasi kendaraan belum tersedia'
        : selectedLocation.isStale(DateTime.now())
        ? 'Posisi terakhir, tidak terkini'
        : 'Posisi GPS terkini';

    return Stack(
      children: [
        Positioned.fill(
          child: selected == null
              ? ShipmentMap(active: active, caption: mapCaption)
              : _RoutePanel(
                  key: ValueKey(selected.id),
                  shipment: selected,
                  locations: locations,
                  height: double.infinity,
                  active: active,
                  caption: mapCaption,
                  onVehicleTap: (id) => setState(() => _selectedId = id),
                ),
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 68,
          child: Align(
            alignment: Alignment.centerLeft,
            child: ClipRRect(
              borderRadius: FleetRadius.pill,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.88),
                    borderRadius: FleetRadius.pill,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: selected != null
                                ? FleetColors.green
                                : FleetColors.muted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${rows.length} pengiriman aktif',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(
                                  color: FleetColors.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: 0.34,
          minChildSize: 0.2,
          maxChildSize: 0.84,
          snap: true,
          snapSizes: const [0.2, 0.44, 0.84],
          builder: (context, scrollController) => DecoratedBox(
            decoration: const BoxDecoration(
              color: FleetColors.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: FleetShadows.sheet,
            ),
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: const BoxDecoration(
                      color: Color(0xFFD5D1C9),
                      borderRadius: FleetRadius.pill,
                    ),
                  ),
                ),
                Text(
                  widget.mode == ShipmentWorkspaceMode.tasks
                      ? 'Tugas pengiriman aktif'
                      : 'Armada dalam distribusi',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: FleetSpace.sm),
                if (rows.isEmpty)
                  const EmptyPanel(
                    icon: Icons.local_shipping_outlined,
                    title: 'Belum ada pengiriman aktif',
                    description: 'Pengiriman yang ditugaskan akan tampil di sini.',
                  )
                else ...[
                  for (final shipment in rows) ...[
                    _ShipmentRow(
                      shipment: shipment,
                      selected: shipment.id == selected?.id,
                      location: _locations[shipment.id],
                      onTap: () => setState(() => _selectedId = shipment.id),
                    ),
                    const SizedBox(height: FleetSpace.xs),
                  ],
                  if (selected != null) ...[
                    const SizedBox(height: FleetSpace.sm),
                    FilledButton.icon(
                      onPressed: () => _open(selected),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text('Detail ${selected.code}'),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tracking(List<Shipment> rows, bool active) {
    final selected =
        rows.where((s) => s.id == _selectedId).firstOrNull ?? rows.firstOrNull;
    final locations = rows
        .map((s) => _locations[s.id])
        .whereType<ShipmentLocation>()
        .toList();
    final selectedLocation = _locations[selected?.id];
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 820;
        final route = selected == null
            ? SizedBox(
                height: wide ? 540 : 400,
                child: ShipmentMap(
                  active: active,
                  caption: 'Belum ada pengiriman aktif',
                ),
              )
            : _RoutePanel(
                key: ValueKey(selected.id),
                shipment: selected,
                locations: locations,
                height: wide ? 540 : 400,
                active: active,
                caption: selectedLocation == null
                    ? 'Lokasi kendaraan belum tersedia'
                    : selectedLocation.isStale(DateTime.now())
                    ? 'Posisi terakhir · tidak terkini'
                    : 'Posisi GPS terkini',
                onVehicleTap: (id) => setState(() => _selectedId = id),
              );
        final side = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Armada dalam distribusi',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            for (final shipment in rows)
              _ShipmentRow(
                shipment: shipment,
                selected: shipment.id == selected?.id,
                location: _locations[shipment.id],
                onTap: () => setState(() => _selectedId = shipment.id),
              ),
            if (selected != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: () => _open(selected),
                icon: const Icon(Icons.open_in_new),
                label: Text('Detail ${selected.code}'),
              ),
            ],
            if (_page > 0 || rows.length >= shipmentPageSize)
              _paging(rows.length >= shipmentPageSize),
          ],
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 7, child: route),
              const SizedBox(width: 20),
              Expanded(
                flex: 4,
                child: SizedBox(
                  height: 540,
                  child: SingleChildScrollView(child: side),
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [route, const SizedBox(height: 18), side],
        );
      },
    );
  }

  Widget _paging(bool next) => Row(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      IconButton(
        tooltip: 'Halaman sebelumnya',
        onPressed: _page == 0 ? null : () => setState(() => _page--),
        icon: const Icon(Icons.chevron_left),
      ),
      Text('Halaman ${_page + 1}'),
      IconButton(
        tooltip: 'Halaman berikutnya',
        onPressed: next ? () => setState(() => _page++) : null,
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}

class _AdminOverview extends ConsumerWidget {
  const _AdminOverview({
    required this.accountId,
    required this.map,
    required this.onSwitch,
    required this.onCreate,
  });
  final String accountId;
  final bool map;
  final VoidCallback onSwitch, onCreate;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(shipmentStatsProvider(accountId)).asData?.value;
    final statusItems = <FleetMetricItem>[
      FleetMetricItem(
        label: 'Aktif',
        value: stats?.entries
                .where((entry) => entry.key.active)
                .fold<int>(0, (total, e) => total + e.value)
                .toString() ??
            '-',
        icon: Icons.local_shipping_outlined,
      ),
      FleetMetricItem(
        label: 'Terjadwal',
        value: (stats?[ShipmentStatus.scheduled] ?? (stats == null ? null : 0))
                ?.toString() ??
            '-',
        icon: Icons.schedule_rounded,
      ),
      FleetMetricItem(
        label: 'Dalam perjalanan',
        value: (stats?[ShipmentStatus.transit] ?? (stats == null ? null : 0))
                ?.toString() ??
            '-',
        icon: Icons.route_rounded,
      ),
      FleetMetricItem(
        label: 'Tiba',
        value: (stats?[ShipmentStatus.arrived] ?? (stats == null ? null : 0))
                ?.toString() ??
            '-',
        icon: Icons.flag_outlined,
      ),
      FleetMetricItem(
        label: 'Selesai',
        value: (stats?[ShipmentStatus.completed] ?? (stats == null ? null : 0))
                ?.toString() ??
            '-',
        icon: Icons.check_circle_outline_rounded,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              flex: 6,
              child: FilledButton.icon(
                onPressed: onCreate,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text(
                  'Jadwalkan pengiriman',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 4,
              child: OutlinedButton.icon(
                onPressed: onSwitch,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                ),
                icon: Icon(map ? Icons.list : Icons.map_outlined, size: 18),
                label: Text(
                  map ? 'Daftar' : 'Peta armada',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        if (!map) ...[
          const SizedBox(height: 14),
          FleetMetricSlab.rich(dark: true, items: statusItems),
        ],
      ],
    );
  }
}

StatusTone _shipmentTone(ShipmentStatus status) => switch (status) {
  ShipmentStatus.completed => StatusTone.success,
  ShipmentStatus.ready ||
  ShipmentStatus.transit ||
  ShipmentStatus.arrived ||
  ShipmentStatus.unloading => StatusTone.warning,
  ShipmentStatus.cancelled => StatusTone.error,
  ShipmentStatus.scheduled => StatusTone.neutral,
};

class _ShipmentRow extends StatelessWidget {
  const _ShipmentRow({
    required this.shipment,
    required this.onTap,
    this.location,
    this.selected = false,
  });
  final Shipment shipment;
  final ShipmentLocation? location;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hasLiveGps = location != null && !location!.isStale(DateTime.now());
    final metaText = location == null
        ? formatIdDate(shipment.scheduled)
        : '${hasLiveGps ? 'GPS aktif' : 'Posisi terakhir'} · ${formatIdDate(location!.recordedAt)}';

    return Padding(
      padding: const EdgeInsets.only(bottom: FleetSpace.sm),
      child: FleetBentoTile(
        color: selected ? const Color(0xFFFDF8F7) : FleetColors.surface,
        borderColor: selected ? FleetColors.red : const Color(0xFFE9E6DF),
        borderWidth: selected ? 1.5 : 1,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    shipment.code,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(
                      color: FleetColors.redDark,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: FleetSpace.sm),
                FleetStatus(
                  shipment.status.label,
                  tone: _shipmentTone(shipment.status),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              shipment.destination.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.titleMedium?.copyWith(
                color: FleetColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.local_shipping_outlined,
                  size: 15,
                  color: FleetColors.red,
                ),
                const SizedBox(width: 5),
                Text(
                  shipment.plate,
                  style: text.bodySmall?.copyWith(
                    color: FleetColors.inkSoft,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 12),
                const Icon(
                  Icons.person_outline,
                  size: 15,
                  color: FleetColors.muted,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    shipment.driver,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(
                      color: FleetColors.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xFFF7F6F2),
                borderRadius: FleetRadius.control,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      location == null
                          ? Icons.calendar_today_outlined
                          : Icons.location_on_outlined,
                      size: 14,
                      color: hasLiveGps ? FleetColors.green : FleetColors.muted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        metaText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.labelSmall?.copyWith(
                          color: hasLiveGps
                              ? FleetColors.green
                              : FleetColors.muted,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: FleetSpace.sm),
                    Text(
                      'Lihat detail',
                      style: text.labelSmall?.copyWith(
                        color: FleetColors.redDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: FleetColors.redDark,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ShipmentDetailSheet extends ConsumerStatefulWidget {
  const ShipmentDetailSheet({
    super.key,
    required this.accountId,
    required this.role,
    required this.id,
  });
  final String accountId, id;
  final UserRole role;
  @override
  ConsumerState<ShipmentDetailSheet> createState() =>
      _ShipmentDetailSheetState();
}

class _ShipmentDetailSheetState extends ConsumerState<ShipmentDetailSheet> {
  bool _busy = false, _showMap = false;
  ShipmentLocation? _location;
  String? _error;
  ({String accountId, String shipmentId}) get _scope =>
      (accountId: widget.accountId, shipmentId: widget.id);

  Future<void> _locationRefresh() async {
    try {
      final value = (await ref.read(shipmentRepositoryProvider).locations([
        widget.id,
      ]))[widget.id];
      if (mounted) setState(() => _location = value);
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_locationRefresh());
    });
  }

  Future<void> _transition(String action) async {
    if (action == 'cancel') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Batalkan pengiriman?'),
          content: const Text(
            'Armada akan tersedia kembali. Alokasi dan reservasi muatan tetap tercatat.',
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Kembali'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: FilledButton.styleFrom(
                      backgroundColor: FleetColors.red,
                    ),
                    child: const Text(
                      'Batalkan pengiriman',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(shipmentRepositoryProvider).transition(widget.id, action);
      if (mounted) ref.invalidate(shipmentDetailProvider(_scope));
    } catch (error) {
      if (mounted) setState(() => _error = shipmentError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(Shipment shipment) async {
    final saved = await showModalBottomSheet<Shipment>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => ShipmentForm(shipment: shipment),
    );
    if (mounted && saved != null) {
      ref.invalidate(shipmentDetailProvider(_scope));
    }
  }

  Future<void> _viewer(String allocationId) async {
    final fetch = ref
        .read(allocationRepositoryProvider)
        .getDetail(allocationId);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .95,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: FutureBuilder<LoadAllocationResult>(
            future: fetch,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Visualisasi alokasi tidak dapat dimuat.');
              }
              if (!snapshot.hasData) return const BusyIndicator();
              return AllocationViewerPanel(
                accountId: widget.accountId,
                allocation: snapshot.data,
                showVehicleSwitcher: false,
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(shipmentChangesProvider(widget.accountId), (_, next) {
      final change = next.asData?.value.kind;
      if (change == null) return;
      if (change != ShipmentChange.location) {
        ref.invalidate(shipmentDetailProvider(_scope));
      }
      unawaited(_locationRefresh());
    });
    return FractionallySizedBox(
      heightFactor: .94,
      child: ref
          .watch(shipmentDetailProvider(_scope))
          .when(
            loading: () => const Center(child: BusyIndicator()),
            error: (error, _) => Center(
              child: _ShipmentNotice(
                text: shipmentError(error),
                onRetry: () => ref.invalidate(shipmentDetailProvider(_scope)),
              ),
            ),
            data: (detail) {
              final shipment = detail.shipment, summary = detail.summary;
              final physical = summary['physical_status'] as String?;
              final location = _location;
              final driver =
                  widget.role == UserRole.driver &&
                  shipment.driverId == widget.accountId;
              final admin = widget.role == UserRole.admin;
              final warehouse = widget.role == UserRole.warehouse;
              final text = Theme.of(context).textTheme;
              final totalUnits = (summary['total'] as num?)?.toDouble() ?? 0;
              final loadedUnits = (summary['loaded'] as num?)?.toDouble() ?? 0;
              final unloadedUnits =
                  (summary['unloaded'] as num?)?.toDouble() ?? 0;
              final progressVal = totalUnits <= 0
                  ? 0.0
                  : (shipment.status == ShipmentStatus.completed ||
                            unloadedUnits > 0
                        ? unloadedUnits / totalUnits
                        : loadedUnits / totalUnits);
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          shipment.code,
                          style: text.headlineSmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      FleetStatus(
                        shipment.status.label,
                        tone: _shipmentTone(shipment.status),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Tutup detail',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.sm),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: FleetColors.ink,
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.local_shipping_rounded,
                            color: FleetColors.warm,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${shipment.vehicle} · ${shipment.plate}',
                              style: text.labelLarge?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            shipment.driver,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelMedium?.copyWith(
                              color: FleetColors.warm,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: FleetSpace.md),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: FleetColors.background,
                      borderRadius: FleetRadius.panel,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(FleetSpace.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _RouteStopRow(
                            isOrigin: true,
                            title: shipment.origin.name,
                            subtitle: shipment.origin.address,
                          ),
                          _RouteStopRow(
                            isOrigin: false,
                            title: shipment.destination.name,
                            subtitle: shipment.destination.address,
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(height: 1, color: Color(0xFFE5E2DC)),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _SheetMeta(
                                  icon: Icons.calendar_today_outlined,
                                  label: 'Jadwal berangkat',
                                  value: shipmentDate(shipment.scheduled),
                                ),
                              ),
                              const SizedBox(width: FleetSpace.md),
                              Expanded(
                                child: _SheetMeta(
                                  icon: Icons.route_outlined,
                                  label: 'Estimasi perjalanan',
                                  value: shipmentEstimate(
                                    shipment.distanceKm,
                                    shipment.durationSeconds,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          _SheetMeta(
                            icon: Icons.location_on_outlined,
                            label: 'Posisi kendaraan',
                            value: location == null
                                ? 'Lokasi belum tersedia'
                                : '${location.isStale(DateTime.now()) || !shipment.status.active ? "Posisi terakhir" : "GPS terkini"} · ${shipmentDate(location.recordedAt)} · ±${location.accuracy.round()} m',
                          ),
                          if (driver &&
                              shipment.status == ShipmentStatus.transit &&
                              location != null &&
                              !location.isStale(DateTime.now())) ...[
                            const SizedBox(height: 6),
                            Text(
                              '${(const Distance().as(LengthUnit.Kilometer, location.point, shipment.destination.point)).toStringAsFixed(1)} km garis lurus ke tujuan',
                              style: text.labelMedium?.copyWith(
                                color: FleetColors.redDark,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () =>
                                setState(() => _showMap = !_showMap),
                            icon: const Icon(Icons.map_outlined, size: 18),
                            label: Text(
                              _showMap ? 'Tutup peta' : 'Lihat peta dan rute',
                            ),
                          ),
                          if (_showMap) ...[
                            const SizedBox(height: FleetSpace.md),
                            _RoutePanel(
                              shipment: shipment,
                              locations: [?location],
                              height: 300,
                              active: true,
                              caption: shipment.status.label,
                            ),
                          ],
                          if (shipment.notes.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _SheetMeta(
                              icon: Icons.notes,
                              label: 'Catatan',
                              value: shipment.notes,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: FleetSpace.md),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: FleetColors.background,
                      borderRadius: FleetRadius.panel,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(FleetSpace.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            spacing: FleetSpace.sm,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Muatan · ${summary['allocation_code']}',
                                style: text.titleMedium,
                              ),
                              FleetStatus(
                                physicalStatusLabel(physical),
                                tone: physical == 'unloading_completed'
                                    ? StatusTone.success
                                    : StatusTone.neutral,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          FleetProgressTrack(
                            value: progressVal,
                            label:
                                '${summary['loaded']} / ${summary['total']} termuat · ${summary['unloaded']} / ${summary['total']} terbongkar',
                            color: physical == 'unloading_completed'
                                ? FleetColors.green
                                : FleetColors.red,
                            height: 7,
                          ),
                          const SizedBox(height: 12),
                          for (final cargo
                              in (summary['cargo'] as List? ?? const []))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 16,
                                    color: FleetColors.redDark,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${cargo['quantity']} × ${cargo['name']}',
                                      style: text.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _viewer(shipment.allocationId),
                            icon: const Icon(
                              Icons.view_in_ar_outlined,
                              size: 18,
                            ),
                            label: const Text('Lihat alokasi 3D'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (warehouse && shipment.status.active) ...[
                    const SizedBox(height: FleetSpace.md),
                    FilledButton.icon(
                      onPressed: () {
                        final router = GoRouter.of(context);
                        Navigator.pop(context);
                        router.go(
                          Uri(
                            path: rolePath(widget.role, 'loading'),
                            queryParameters: {
                              'alokasi': shipment.allocationId,
                            },
                          ).toString(),
                        );
                      },
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Buka verifikasi QR'),
                    ),
                  ],
                  if (admin &&
                      (shipment.status == ShipmentStatus.scheduled ||
                          shipment.status == ShipmentStatus.ready)) ...[
                    const SizedBox(height: FleetSpace.md),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _busy ? null : () => _edit(shipment),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 12,
                              ),
                            ),
                            child: const Text(
                              'Edit jadwal dan tujuan',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        if (shipment.status == ShipmentStatus.scheduled &&
                            physical == 'waiting_loading') ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _busy
                                  ? null
                                  : () => _transition('cancel'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: FleetColors.redDark,
                                side: const BorderSide(
                                  color: Color(0x55A52D26),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 12,
                                ),
                              ),
                              child: const Text(
                                'Batalkan pengiriman',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                  if (driver && shipment.status == ShipmentStatus.ready) ...[
                    const SizedBox(height: FleetSpace.md),
                    FilledButton(
                      onPressed: _busy ? null : () => _transition('depart'),
                      child: const Text('Mulai perjalanan'),
                    ),
                  ],
                  if (driver && shipment.status == ShipmentStatus.transit) ...[
                    const SizedBox(height: FleetSpace.md),
                    DriverTracking(
                      key: ValueKey(shipment.id),
                      shipment: shipment,
                      accountId: widget.accountId,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy ? null : () => _transition('arrive'),
                      child: const Text('Laporkan tiba'),
                    ),
                  ],
                  if (_error case final error?) ...[
                    const SizedBox(height: FleetSpace.sm),
                    InlineNotice(error),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: FleetSpace.sm),
                    const LinearProgressIndicator(),
                  ],
                  const SizedBox(height: FleetSpace.lg),
                  Text('Linimasa pengiriman', style: text.titleMedium),
                  const SizedBox(height: FleetSpace.md),
                  for (var i = 0; i < detail.events.length; i++)
                    _TimelineStep(
                      title: _eventLabel(
                        detail.events[i]['event_type'] as String,
                      ),
                      timestamp: shipmentDate(
                        DateTime.parse(
                          detail.events[i]['created_at'] as String,
                        ),
                      ),
                      isFirst: i == 0,
                      isLast: i == detail.events.length - 1,
                    ),
                ],
              );
            },
          ),
    );
  }

  String _eventLabel(String key) => switch (key) {
    'updated' => 'Rencana pengiriman diperbarui',
    'ready_to_depart' => 'Muat terverifikasi · siap berangkat',
    'in_transit' => 'Perjalanan dimulai',
    'arrived' => 'Pengemudi melaporkan tiba',
    'unloading' => 'Verifikasi bongkar dimulai',
    'completed' => 'Bongkar terverifikasi · pengiriman selesai',
    _ => ShipmentStatus.parse(key).label,
  };
}

class _RouteStopRow extends StatelessWidget {
  const _RouteStopRow({
    required this.isOrigin,
    required this.title,
    required this.subtitle,
  });

  final bool isOrigin;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 3),
                Icon(
                  isOrigin ? Icons.trip_origin : Icons.flag_rounded,
                  size: 16,
                  color: isOrigin ? FleetColors.ink : FleetColors.red,
                ),
                if (isOrigin)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: const Color(0xFFD5D1C9),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isOrigin ? 12 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.titleSmall?.copyWith(color: FleetColors.ink),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: text.bodySmall?.copyWith(color: FleetColors.muted),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetMeta extends StatelessWidget {
  const _SheetMeta({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: FleetColors.muted),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: text.labelSmall?.copyWith(color: FleetColors.muted),
              ),
              Text(
                value,
                style: text.bodySmall?.copyWith(
                  color: FleetColors.ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.title,
    required this.timestamp,
    required this.isFirst,
    required this.isLast,
  });

  final String title;
  final String timestamp;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 5),
                Container(
                  width: isFirst ? 12 : 9,
                  height: isFirst ? 12 : 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFirst
                        ? FleetColors.red
                        : const Color(0xFFBDB9B0),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: const Color(0xFFE5E2DC),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.bodyMedium?.copyWith(
                      fontWeight: isFirst ? FontWeight.w700 : FontWeight.w600,
                      color: isFirst ? FleetColors.ink : FleetColors.inkSoft,
                    ),
                  ),
                  Text(
                    timestamp,
                    style: text.labelSmall?.copyWith(
                      color: FleetColors.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePanel extends ConsumerStatefulWidget {
  const _RoutePanel({
    super.key,
    required this.shipment,
    required this.locations,
    required this.height,
    required this.active,
    required this.caption,
    this.onVehicleTap,
  });
  final Shipment shipment;
  final List<ShipmentLocation> locations;
  final double height;
  final bool active;
  final String caption;
  final ValueChanged<String>? onVehicleTap;
  @override
  ConsumerState<_RoutePanel> createState() => _RoutePanelState();
}

class _RoutePanelState extends ConsumerState<_RoutePanel> {
  RoadRoute? _route;
  bool _loading = false, _failed = false;

  @override
  void didUpdateWidget(_RoutePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shipment.origin.point != widget.shipment.origin.point ||
        oldWidget.shipment.destination.point !=
            widget.shipment.destination.point) {
      _route = null;
      _failed = false;
      _loading = false;
    }
  }

  Future<void> _showRoute() async {
    final origin = widget.shipment.origin.point,
        destination = widget.shipment.destination.point;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final route = await ref
          .read(roadRouteProvider)
          .route(origin, destination);
      if (mounted &&
          origin == widget.shipment.origin.point &&
          destination == widget.shipment.destination.point) {
        setState(() => _route = route);
      }
    } catch (_) {
      if (mounted &&
          origin == widget.shipment.origin.point &&
          destination == widget.shipment.destination.point) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted &&
          origin == widget.shipment.origin.point &&
          destination == widget.shipment.destination.point) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: widget.height,
        child: ShipmentMap(
          active: widget.active,
          origin: widget.shipment.origin.point,
          destination: widget.shipment.destination.point,
          route: _route,
          locations: widget.locations,
          caption: widget.caption,
          selectedId: widget.shipment.id,
          onVehicleTap: widget.onVehicleTap,
        ),
      ),
      if (_loading) const LinearProgressIndicator(),
      Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        children: [
          if (_route == null)
            TextButton.icon(
              onPressed: _loading ? null : _showRoute,
              icon: const Icon(Icons.route),
              label: Text(_failed ? 'Coba rute lagi' : 'Tampilkan rute jalan'),
            ),
          if (_failed) const Text('Rute jalan tidak tersedia.'),
          if (_route case final route?)
            Text(shipmentEstimate(route.kilometers, route.durationSeconds)),
        ],
      ),
      if (_route != null)
        const Text(
          'Perkiraan profil mobil. Batas akses truk perlu diperiksa terpisah.',
        ),
    ],
  );
}

class _ShipmentNotice extends StatelessWidget {
  const _ShipmentNotice({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(text),
      TextButton(onPressed: onRetry, child: const Text('Muat ulang')),
    ],
  );
}
