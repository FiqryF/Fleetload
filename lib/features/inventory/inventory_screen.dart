import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/asset_catalog.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/dispatch_art.dart';
import '../../core/widgets/operations_ui.dart';
import '../../core/widgets/ui.dart';
import '../auth/domain/profile.dart';
import '../dashboard/catalog_preview.dart';
import '../loading/domain/qr_matrix_encoder.dart';
import '../loading/presentation/qr_code_widget.dart';
import 'inventory_data.dart';
import 'inventory_form.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({
    super.key,
    required this.scope,
    this.showHeader = true,
  });
  final CatalogScope scope;
  final bool showHeader;

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

enum _RecordAction { edit, activate, deactivate, delete }

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  String _search = '';
  String _category = '';
  String _status = '';
  String _activity = '';
  int _visible = 25;
  bool _mutating = false;

  CatalogScope get scope => widget.scope;
  InventoryKind get kind => scope.kind;
  IconData get _icon =>
      kind.isFleet ? Icons.local_shipping_outlined : Icons.inventory_2_outlined;

  void _refresh() => ref.invalidate(catalogProvider(scope));

  void _notice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit([InventoryRecord? row]) async {
    if (_mutating ||
        !kind.canAdd(scope.role) ||
        (row != null && !row.canEdit(scope.role))) {
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => InventoryForm(scope: scope, record: row),
    );
    if (!mounted || saved != true) return;
    _refresh();
    _notice('Data ${kind.item} disimpan.');
  }

  Future<void> _detail(InventoryRecord row) async {
    if (_mutating) return;
    final action = await showDialog<_RecordAction>(
      context: context,
      builder: (_) => _RecordDetail(scope: scope, row: row),
    );
    if (!mounted || action == null) return;
    if (action == _RecordAction.edit) {
      await _edit(row);
    } else {
      await _confirm(row, action);
    }
  }

  Future<void> _confirm(InventoryRecord row, _RecordAction action) async {
    if (_mutating || scope.role != UserRole.admin) return;
    final (verb, detail) = switch (action) {
      _RecordAction.delete => (
        'Hapus',
        'Muatan berstatus menunggu ini akan dihapus dari inventaris.',
      ),
      _RecordAction.activate => (
        'Aktifkan',
        'Kendaraan akan kembali terlihat pada daftar operasional.',
      ),
      _RecordAction.deactivate => (
        'Nonaktifkan',
        'Kendaraan disembunyikan dari daftar operasional. Riwayat datanya tetap tersimpan.',
      ),
      _RecordAction.edit => throw StateError('Edit requires a form'),
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$verb ${row.code}?'),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _mutating = true);
    try {
      final repository = ref.read(inventoryRepositoryProvider);
      if (action == _RecordAction.delete) {
        await repository.deleteCargo(row.id);
      } else {
        await repository.update(kind, row.id, {
          'is_active': action == _RecordAction.activate,
        });
      }
      if (mounted) _notice('Perubahan disimpan.');
    } catch (error) {
      if (mounted) _notice(inventoryError(error));
    } finally {
      if (mounted) {
        _refresh();
        setState(() => _mutating = false);
      }
    }
  }

  Widget _filter(
    String label,
    String value,
    Map<String, String> choices,
    ValueChanged<String> change,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: '', child: Text('Semua')),
        for (final item in choices.entries)
          DropdownMenuItem(value: item.key, child: Text(item.value)),
      ],
      onChanged: (value) => setState(() {
        change(value ?? '');
        _visible = 25;
      }),
    );
  }

  Widget _toolbar() => FleetBentoTile(
    padding: const EdgeInsets.all(FleetSpace.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FleetSearchField(
          label: 'Cari ${kind.item}',
          onChanged: (value) => setState(() {
            _search = value;
            _visible = 25;
          }),
        ),
        const SizedBox(height: FleetSpace.md),
        LayoutBuilder(
          builder: (context, bounds) {
            final filters = [
              _filter(
                kind.isFleet ? 'Jenis kendaraan' : 'Kategori',
                _category,
                kind.categories,
                (value) => _category = value,
              ),
              _filter(
                'Status',
                _status,
                kind.statuses,
                (value) => _status = value,
              ),
              if (kind.isFleet && scope.role == UserRole.admin)
                _filter('Keaktifan', _activity, const {
                  'active': 'Aktif',
                  'inactive': 'Nonaktif',
                }, (value) => _activity = value),
            ];
            if (bounds.maxWidth >= 640 || filters.length == 2) {
              return Row(
                children: [
                  for (var i = 0; i < filters.length; i++) ...[
                    if (i > 0) const SizedBox(width: FleetSpace.sm),
                    Expanded(child: filters[i]),
                  ],
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                filters[0],
                const SizedBox(height: FleetSpace.md),
                Row(
                  children: [
                    Expanded(child: filters[1]),
                    const SizedBox(width: FleetSpace.sm),
                    Expanded(child: filters[2]),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    ),
  );

  Widget _results(List<InventoryRecord> all) {
    final filtered = all
        .where(
          (row) =>
              row.matches(_search) &&
              (_category.isEmpty || _category == row.category) &&
              (_status.isEmpty || _status == row.status) &&
              (_activity.isEmpty || row.active == (_activity == 'active')),
        )
        .toList();
    final active = all.where((row) => row.active);
    final metrics = kind.isFleet
        ? <FleetMetricItem>[
            FleetMetricItem(
              label: 'Armada aktif',
              value: active.length.toString(),
              icon: Icons.local_shipping_rounded,
              gradient: FleetMetricGradients.red,
            ),
            for (final status in fleetStatuses.entries)
              FleetMetricItem(
                label: status.value,
                value: active
                    .where((row) => row.status == status.key)
                    .length
                    .toString(),
                icon: switch (status.key) {
                  'available' => Icons.check_circle_outline_rounded,
                  'in_use' => Icons.near_me_rounded,
                  _ => Icons.build_circle_outlined,
                },
                gradient: switch (status.key) {
                  'available' => FleetMetricGradients.green,
                  'in_use' => FleetMetricGradients.charcoal,
                  _ => FleetMetricGradients.amber,
                },
              ),
          ]
        : <FleetMetricItem>[
            FleetMetricItem(
              label: 'Total muatan',
              value: all.length.toString(),
              icon: Icons.inventory_2_rounded,
              gradient: FleetMetricGradients.red,
            ),
            FleetMetricItem(
              label: 'Menunggu',
              value: all
                  .where((row) => row.status == 'pending')
                  .length
                  .toString(),
              icon: Icons.schedule_rounded,
              gradient: FleetMetricGradients.amber,
            ),
            FleetMetricItem(
              label: 'Dialokasikan',
              value: all
                  .where((row) => row.status == 'allocated')
                  .length
                  .toString(),
              icon: Icons.view_in_ar_rounded,
              gradient: FleetMetricGradients.charcoal,
            ),
            FleetMetricItem(
              label: 'Total berat',
              value:
                  '${quantityText(all.fold<num>(0, (sum, row) => sum + row.number('total_weight_kg')))} kg',
              icon: Icons.scale_rounded,
              gradient: FleetMetricGradients.green,
            ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FleetMetricSlab.rich(items: metrics),
        const SizedBox(height: FleetSpace.lg),
        _toolbar(),
        const SizedBox(height: FleetSpace.lg),
        Text(
          'Daftar ${kind.item} · ${filtered.length}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: FleetSpace.sm),
        if (filtered.isEmpty)
          EmptyPanel(
            icon: _icon,
            title: all.isEmpty ? 'Belum ada ${kind.item}' : 'Tidak ada hasil',
            description: all.isEmpty
                ? (scope.role == UserRole.driver
                      ? 'Kendaraan yang ditugaskan akan muncul di sini.'
                      : 'Daftar masih kosong.')
                : 'Coba kata kunci atau pilihan filter lain.',
          )
        else ...[
          for (final row in filtered.take(_visible)) ...[
            _InventoryListRow(row: row, onTap: () => _detail(row)),
            const SizedBox(height: FleetSpace.sm),
          ],
          if (filtered.length > _visible)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _visible += 25),
                child: const Text('Tampilkan lebih banyak'),
              ),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(catalogProvider(scope));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHeader) ...[
          CatalogHero(
            title: kind.isFleet
                ? (scope.role == UserRole.driver
                      ? 'Kendaraan saya'
                      : 'Katalog kendaraan')
                : 'Inventaris muatan',
            detail: kind.isFleet
                ? 'Spesifikasi kendaraan, dimensi ruang angkut, dan kapasitas payload.'
                : 'Barang masuk, dimensi unit, dan kesiapan label QR.',
            artwork: Image.asset(
              editorialPhotoAsset(
                kind.isFleet ? 'freight_highway' : 'warehouse_dock',
              ),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => kind.isFleet
                  ? const DispatchArt(alignment: Alignment(.75, .53))
                  : const LogisticsArtwork(alignment: Alignment(-.8, .62)),
            ),
            dark: kind.isFleet,
          ),
          const SizedBox(height: FleetSpace.md),
        ],
        if (kind.canAdd(scope.role))
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _mutating ? null : _edit,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(
                    'Tambah ${kind.item}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: FleetSpace.sm),
              OutlinedButton.icon(
                onPressed: _mutating || query.isLoading ? null : _refresh,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Muat ulang'),
              ),
            ],
          )
        else
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: _mutating || query.isLoading ? null : _refresh,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Muat ulang'),
            ),
          ),
        const SizedBox(height: FleetSpace.md),
        if (_mutating || query.isRefreshing) const LinearProgressIndicator(),
        query.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(FleetSpace.xl),
            child: Center(child: BusyIndicator()),
          ),
          error: (error, _) => InlineNotice(inventoryError(error)),
          data: _results,
        ),
      ],
    );
  }
}

class InventoryMetrics extends StatelessWidget {
  const InventoryMetrics({super.key, required this.metrics});
  final List<(String, String)> metrics;

  @override
  Widget build(BuildContext context) => FleetMetricSlab(metrics: metrics);
}

FleetStatus _badge(InventoryRecord row) => FleetStatus(
  row.kind.isFleet && !row.active
      ? 'Nonaktif'
      : row.kind.statuses[row.status] ?? row.status,
  tone: row.kind.isFleet && !row.active
      ? StatusTone.neutral
      : switch (row.status) {
          'available' || 'delivered' => StatusTone.success,
          'maintenance' || 'pending' => StatusTone.warning,
          _ => StatusTone.neutral,
        },
);

class _InventoryListRow extends StatelessWidget {
  const _InventoryListRow({required this.row, required this.onTap});
  final InventoryRecord row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isFleet = row.kind.isFleet;
    final text = Theme.of(context).textTheme;
    final detail = isFleet
        ? '${row.text('license_plate')} · ${formatIdNumber(row.number('max_payload_kg'))} kg'
        : '${row.text('destination')} · ${formatIdNumber(row.number('quantity'), maxDecimals: 0)} unit';
    return FleetBentoTile(
      padding: const EdgeInsets.all(12),
      borderColor: const Color(0xFFE9E6DF),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CatalogThumbnail(
            assetPath: isFleet
                ? vehicleCatalogAsset(row.category)
                : cargoCatalogAsset(row.category),
            fallbackIcon: isFleet
                ? Icons.local_shipping_outlined
                : Icons.inventory_2_outlined,
            width: 72,
            height: 54,
          ),
          const SizedBox(width: FleetSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _badge(row),
                  ],
                ),
                const SizedBox(height: FleetSpace.xs),
                Text(
                  '${row.code} · ${row.kind.categories[row.category] ?? row.category} · $detail',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(
                    color: FleetColors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: FleetColors.muted,
          ),
        ],
      ),
    );
  }
}

class _RecordDetail extends ConsumerWidget {
  const _RecordDetail({required this.scope, required this.row});
  final CatalogScope scope;
  final InventoryRecord row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fleet = row.kind.isFleet;
    final prefix = fleet ? 'cargo_' : '';
    final measurements =
        '${['length', 'width', 'height'].map((part) => quantityText(row.number('$prefix${part}_cm'))).join(' × ')} cm';
    String unit(String column, String symbol, {int decimals = 2}) =>
        '${quantityText(row.number(column), decimals: decimals)} $symbol';
    String allowed(String key) => row.flag(key) ? 'Ya' : 'Tidak';
    final driverId = row.driverId;
    final String driver;
    if (driverId == null) {
      driver = 'Belum ditugaskan';
    } else {
      final directory = ref.watch(
        driverDirectoryProvider((accountId: scope.accountId, role: scope.role)),
      );
      driver = directory.when(
        data: (drivers) =>
            drivers.where((item) => item.id == driverId).firstOrNull?.name ??
            'Ditugaskan',
        error: (_, _) => 'Nama pengemudi belum dapat dimuat',
        loading: () => 'Memuat…',
      );
    }
    final highlights = fleet
        ? <(String, String)>[
            ('Jenis', row.kind.categories[row.category] ?? row.category),
            ('Kapasitas', '${formatIdNumber(row.number('max_payload_kg'))} kg'),
            ('Volume', '${formatIdNumber(row.number('volume_m3'), maxDecimals: 2)} m³'),
          ]
        : <(String, String)>[
            ('Kategori', row.kind.categories[row.category] ?? row.category),
            ('Jumlah', '${formatIdNumber(row.number('quantity'), maxDecimals: 0)} unit'),
            ('Total berat', '${formatIdNumber(row.number('total_weight_kg'))} kg'),
          ];

    final specs = fleet
        ? <(String, String)>[
            ('Nomor polisi', row.text('license_plate')),
            ('Ruang angkut', measurements),
            ('Volume penuh', unit('volume_m3', 'm³', decimals: 6)),
            ('Pengemudi', driver),
          ]
        : <(String, String)>[
            ('Dimensi/unit', measurements),
            ('Berat/unit', unit('weight_kg', 'kg')),
            ('Volume/unit', unit('unit_volume_m3', 'm³', decimals: 4)),
            ('Total volume', unit('total_volume_m3', 'm³', decimals: 4)),
            ('Tujuan', row.text('destination')),
            ('Mudah pecah', allowed('is_fragile')),
            ('Bisa ditumpuk', allowed('is_stackable')),
            ('Boleh diputar', allowed('allow_rotation')),
          ];

    final hasSecondaryAction =
        (scope.role == UserRole.admin && fleet && row.status != 'in_use') ||
        (scope.role == UserRole.admin && !fleet && row.status == 'pending');
    final canEdit = row.canEdit(scope.role);
    final text = Theme.of(context).textTheme;

    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 520),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      scrollable: true,
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.name, style: text.titleLarge),
                const SizedBox(height: 4),
                Text(
                  row.code,
                  style: text.labelMedium?.copyWith(
                    color: FleetColors.redDark,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: FleetSpace.xs),
          _badge(row),
          const SizedBox(width: 2),
          IconButton(
            tooltip: 'Tutup',
            onPressed: () => Navigator.pop(context),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: FleetRadius.panel,
              child: ColoredBox(
                color: FleetColors.background,
                child: Image.asset(
                  fleet
                      ? vehicleCatalogAsset(row.category)
                      : cargoCatalogAsset(row.category),
                  width: double.infinity,
                  height: 164,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: FleetSpace.md),
            DecoratedBox(
              decoration: const BoxDecoration(
                color: FleetColors.background,
                borderRadius: FleetRadius.control,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 12,
                ),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      for (var i = 0; i < highlights.length; i++) ...[
                        if (i > 0)
                          const VerticalDivider(
                            width: 16,
                            color: Color(0xFFE0DDD6),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                highlights[i].$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall?.copyWith(
                                  color: FleetColors.muted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                highlights[i].$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelLarge?.copyWith(
                                  color: FleetColors.ink,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: FleetSpace.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFFAF9F6),
                borderRadius: FleetRadius.control,
                border: Border.all(color: const Color(0xFFECE9E3)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < specs.length; i += 2) ...[
                      if (i > 0) const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _SpecField(
                              label: specs[i].$1,
                              value: specs[i].$2,
                            ),
                          ),
                          const SizedBox(width: FleetSpace.md),
                          Expanded(
                            child: i + 1 < specs.length
                                ? _SpecField(
                                    label: specs[i + 1].$1,
                                    value: specs[i + 1].$2,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ],
                    if (!fleet && row.text('description').isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: Color(0xFFEAE7E1)),
                      ),
                      _SpecField(
                        label: 'Deskripsi',
                        value: row.text('description'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (!fleet) ...[
              const SizedBox(height: FleetSpace.md),
              _CargoQrSection(cargoCode: row.code),
            ],
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: (hasSecondaryAction || canEdit)
              ? Row(
                  children: [
                    if (scope.role == UserRole.admin &&
                        fleet &&
                        row.status != 'in_use')
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(
                            context,
                            row.active
                                ? _RecordAction.deactivate
                                : _RecordAction.activate,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FleetColors.redDark,
                            side: const BorderSide(color: Color(0x66A52D26)),
                          ),
                          child: Text(
                            row.active ? 'Nonaktifkan' : 'Aktifkan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    if (scope.role == UserRole.admin &&
                        !fleet &&
                        row.status == 'pending')
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              Navigator.pop(context, _RecordAction.delete),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: FleetColors.redDark,
                            side: const BorderSide(color: Color(0x66A52D26)),
                          ),
                          child: const Text(
                            'Hapus',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    if (hasSecondaryAction && canEdit)
                      const SizedBox(width: FleetSpace.sm),
                    if (canEdit)
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, _RecordAction.edit),
                          child: const Text('Edit'),
                        ),
                      ),
                  ],
                )
              : OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Tutup'),
                ),
        ),
      ],
    );
  }
}

class _SpecField extends StatelessWidget {
  const _SpecField({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: text.labelSmall?.copyWith(color: FleetColors.muted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: text.bodySmall?.copyWith(
            color: FleetColors.ink,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _CargoQrSection extends StatelessWidget {
  const _CargoQrSection({required this.cargoCode});
  final String cargoCode;

  @override
  Widget build(BuildContext context) {
    final payload = cargoQrPayload(cargoCode);
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: FleetColors.background,
        borderRadius: FleetRadius.panel,
      ),
      child: Padding(
        padding: const EdgeInsets.all(FleetSpace.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            FleetQrCode(data: payload, size: 104),
            const SizedBox(width: FleetSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('QR katalog muatan', style: text.titleSmall),
                  const SizedBox(height: FleetSpace.xs),
                  SelectableText(
                    payload,
                    style: text.labelMedium?.copyWith(
                      color: FleetColors.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: FleetSpace.xs),
                  Text(
                    'Kode katalog. Buka alokasi terkonfirmasi untuk mencetak label setiap unit.',
                    style: text.bodySmall?.copyWith(color: FleetColors.muted),
                  ),
                  const SizedBox(height: FleetSpace.xs),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: payload));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Kode QR muatan disalin.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Salin kode'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
