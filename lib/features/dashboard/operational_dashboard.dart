import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/ui.dart';
import '../auth/domain/profile.dart';
import '../reporting/reporting_data.dart';

class OperationalDashboard extends ConsumerWidget {
  const OperationalDashboard({
    super.key,
    required this.accountId,
    required this.role,
  });
  final String? accountId;
  final UserRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (accountId == null) return const SizedBox.shrink();
    final provider = dashboardProvider((accountId: accountId!, role: role));
    final state = ref.watch(provider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: FleetSpace.md),
            child: LinearProgressIndicator(
              semanticsLabel: 'Memuat ringkasan operasi',
            ),
          ),
        if (state.hasError)
          FleetBentoTile(
            color: FleetColors.redWash,
            padding: const EdgeInsets.all(FleetSpace.md),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: FleetColors.redDark),
                const SizedBox(width: FleetSpace.md),
                const Expanded(
                  child: Text(
                    'Ringkasan operasi belum tersedia.',
                    style: TextStyle(color: FleetColors.redDark),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        if (state.value != null)
          _DashboardContent(
            role: role,
            data: state.requireValue,
            refresh: () => ref.invalidate(provider),
          ),
      ],
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.role,
    required this.data,
    required this.refresh,
  });
  final UserRole role;
  final ReportRow data;
  final VoidCallback refresh;

  void go(BuildContext context, String segment, {String? allocation}) {
    final path = rolePath(role, segment);
    context.push(
      Uri(
        path: path,
        queryParameters: allocation == null ? null : {'alokasi': allocation},
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fleet = object(data['fleet']);
    final cargo = object(data['cargo']);
    final allocations = object(data['allocations']);
    final shipments = object(data['shipments']);
    final qr = object(data['qr']);
    final trend = records(data['trend']);
    final activeShipments = shipments.entries
        .where((e) => e.key != 'completed' && e.key != 'cancelled')
        .fold<num>(0, (sum, e) => sum + (e.value as num));
    final tasks = records(data['tasks']);
    final trips = records(data['trips']);
    final current = trips
        .where((trip) => !['completed', 'cancelled'].contains(trip['status']))
        .firstOrNull;
    final totalFleet = fleet.values.fold<num>(0, (sum, v) => sum + (v as num));

    final metrics = switch (role) {
      UserRole.admin => <FleetMetricItem>[
        FleetMetricItem(
          label: 'Armada aktif',
          value: number(totalFleet - amount(fleet, 'inactive')),
          icon: Icons.local_shipping_rounded,
          gradient: FleetMetricGradients.red,
        ),
        FleetMetricItem(
          label: 'Armada tersedia',
          value: number(amount(fleet, 'available')),
          icon: Icons.check_circle_outline_rounded,
          gradient: FleetMetricGradients.green,
        ),
        FleetMetricItem(
          label: 'Pengiriman aktif',
          value: number(activeShipments),
          icon: Icons.route_rounded,
          gradient: FleetMetricGradients.charcoal,
        ),
        FleetMetricItem(
          label: 'Unit menunggu',
          value: number(amount(cargo, 'pending')),
          icon: Icons.inventory_2_rounded,
          gradient: FleetMetricGradients.amber,
        ),
      ],
      UserRole.warehouse => <FleetMetricItem>[
        FleetMetricItem(
          label: 'Unit menunggu alokasi',
          value: number(amount(cargo, 'pending')),
          icon: Icons.schedule_rounded,
          gradient: FleetMetricGradients.amber,
        ),
        FleetMetricItem(
          label: 'Armada tersedia',
          value: number(amount(fleet, 'available')),
          icon: Icons.local_shipping_rounded,
          gradient: FleetMetricGradients.green,
        ),
        FleetMetricItem(
          label: 'Alokasi terkonfirmasi',
          value: number(amount(allocations, 'confirmed')),
          icon: Icons.verified_rounded,
          gradient: FleetMetricGradients.charcoal,
        ),
        FleetMetricItem(
          label: 'Unit belum dimuat',
          value: number(amount(qr, 'pending')),
          icon: Icons.inventory_2_rounded,
          gradient: FleetMetricGradients.red,
        ),
        FleetMetricItem(
          label: 'Unit sudah dimuat',
          value: number(amount(qr, 'loaded')),
          icon: Icons.upload_rounded,
          gradient: FleetMetricGradients.green,
        ),
        FleetMetricItem(
          label: 'Unit menunggu bongkar',
          value: number(amount(qr, 'pending_unloading')),
          icon: Icons.hourglass_bottom_rounded,
          gradient: FleetMetricGradients.amber,
        ),
        FleetMetricItem(
          label: 'Unit sudah dibongkar',
          value: number(amount(qr, 'unloaded')),
          icon: Icons.download_done_rounded,
          gradient: FleetMetricGradients.charcoal,
        ),
      ],
      UserRole.driver => <FleetMetricItem>[
        FleetMetricItem(
          label: 'Perjalanan aktif',
          value: number(activeShipments),
          icon: Icons.route_rounded,
          gradient: FleetMetricGradients.red,
        ),
        FleetMetricItem(
          label: 'Perjalanan selesai',
          value: number(amount(shipments, 'completed')),
          icon: Icons.task_alt_rounded,
          gradient: FleetMetricGradients.green,
        ),
      ],
    };

    final text = Theme.of(context).textTheme;
    final sections = <Widget>[
      if (role == UserRole.admin) ...[
        _CapacityBento(allocations: allocations, qr: qr),
        _TrendBento(
          trend: trend,
          shipments: shipments,
          activeShipments: activeShipments,
        ),
        _DashboardTile(
          title: 'Status armada',
          child: fleet.isEmpty
              ? const Text(
                  'Belum ada armada.',
                  style: TextStyle(color: FleetColors.muted),
                )
              : Column(
                  children: [
                    for (final entry in fleet.entries) ...[
                      FleetProgressTrack(
                        label: statusLabel(entry.key),
                        valueText: number(entry.value as num),
                        value: totalFleet <= 0
                            ? 0
                            : (entry.value as num) / totalFleet,
                        color: entry.key == 'available'
                            ? FleetColors.green
                            : entry.key == 'maintenance'
                            ? FleetColors.amber
                            : FleetColors.red,
                      ),
                      const SizedBox(height: FleetSpace.sm),
                    ],
                  ],
                ),
        ),
        _DashboardTile(
          title: 'Verifikasi QR',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FleetProgressTrack(
                label: 'Sudah dimuat',
                valueText:
                    '${number(amount(qr, 'loaded'))} / ${number(amount(qr, 'expected'))}',
                value: amount(qr, 'expected') <= 0
                    ? 0
                    : amount(qr, 'loaded') / amount(qr, 'expected'),
                color: FleetColors.red,
              ),
              const SizedBox(height: FleetSpace.md),
              FleetProgressTrack(
                label: 'Sudah dibongkar',
                valueText:
                    '${number(amount(qr, 'unloaded'))} / ${number(amount(qr, 'expected'))}',
                value: amount(qr, 'expected') <= 0
                    ? 0
                    : amount(qr, 'unloaded') / amount(qr, 'expected'),
                color: FleetColors.green,
              ),
              const SizedBox(height: FleetSpace.md),
              Wrap(
                spacing: FleetSpace.sm,
                runSpacing: FleetSpace.xs,
                children: [
                  FleetStatus('Scan muat ${number(amount(qr, 'load_scans'))}'),
                  FleetStatus(
                    'Scan bongkar ${number(amount(qr, 'unload_scans'))}',
                  ),
                  FleetStatus(
                    'Ditolak ${number(amount(qr, 'rejected'))}',
                    tone: amount(qr, 'rejected') > 0
                        ? StatusTone.error
                        : StatusTone.neutral,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      if (role == UserRole.warehouse)
        _DashboardTile(
          title: 'Antrean kerja',
          child: tasks.isEmpty
              ? const Text(
                  'Belum ada operasi muat atau bongkar yang siap dikerjakan.',
                  style: TextStyle(color: FleetColors.muted),
                )
              : Column(
                  children: [
                    for (var i = 0; i < tasks.length; i++) ...[
                      if (i > 0) const Divider(height: FleetSpace.md),
                      _InteractiveRow(
                        icon: Icons.qr_code_scanner_outlined,
                        title:
                            '${tasks[i]['code']} · ${tasks[i]['vehicle']}',
                        subtitle:
                            '${statusLabel(tasks[i]['physical_status'])} · Muat ${tasks[i]['loaded']}/${tasks[i]['expected']} · Bongkar ${tasks[i]['unloaded']}/${tasks[i]['expected']}',
                        onTap: () => go(
                          context,
                          'loading',
                          allocation: tasks[i]['id'] as String,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      if (role == UserRole.driver) ...[
        _DashboardTile(
          title: 'Penugasan aktif',
          child: current == null
              ? const Text(
                  'Belum ada perjalanan yang ditugaskan.',
                  style: TextStyle(color: FleetColors.muted),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${current['code']} · ${current['vehicle']}',
                            style: text.titleMedium,
                          ),
                        ),
                        FleetStatus(
                          statusLabel(current['status']),
                          tone: StatusTone.warning,
                        ),
                      ],
                    ),
                    const SizedBox(height: FleetSpace.xs),
                    Text('Tujuan: ${current['destination']}'),
                    Text(
                      'Berangkat: ${wib(current['scheduled_departure_at'])}',
                      style: text.bodySmall?.copyWith(color: FleetColors.muted),
                    ),
                    const SizedBox(height: FleetSpace.sm),
                    FleetProgressTrack(
                      label: statusLabel(current['physical_status']),
                      valueText:
                          '${current['loaded']}/${current['expected']} unit',
                      value: (amount(current, 'expected') <= 0
                          ? 0
                          : amount(current, 'loaded') /
                                amount(current, 'expected')),
                    ),
                    const SizedBox(height: FleetSpace.sm),
                    Text(
                      '${number(current['weight'])} kg · ${number(current['volume'])} m³ · GPS ${wib(current['last_location'])}',
                      style: text.bodySmall?.copyWith(color: FleetColors.muted),
                    ),
                    const SizedBox(height: FleetSpace.md),
                    FilledButton.tonal(
                      onPressed: () => go(context, 'tugas'),
                      child: const Text('Buka tugas'),
                    ),
                  ],
                ),
        ),
        _DashboardTile(
          title: 'Perjalanan terakhir',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (trips.isEmpty)
                const Text(
                  'Belum ada riwayat perjalanan.',
                  style: TextStyle(color: FleetColors.muted),
                ),
              for (final trip in trips.where(
                (trip) => !identical(trip, current),
              )) ...[
                _InteractiveRow(
                  icon: Icons.route_outlined,
                  title: '${trip['code']} · ${trip['destination']}',
                  subtitle:
                      '${statusLabel(trip['status'])} · ${wib(trip['scheduled_departure_at'])}',
                ),
                const Divider(height: FleetSpace.md),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => go(context, 'riwayat'),
                  child: const Text('Buka riwayat'),
                ),
              ),
            ],
          ),
        ),
      ] else
        _DashboardTile(
          title: 'Aktivitas terbaru',
          child: records(data['activity']).isEmpty
              ? const Text(
                  'Belum ada aktivitas tercatat.',
                  style: TextStyle(color: FleetColors.muted),
                )
              : Column(
                  children: [
                    for (var i = 0; i < records(data['activity']).length; i++)
                      ...[
                        if (i > 0) const Divider(height: FleetSpace.md),
                        _InteractiveRow(
                          icon: switch (records(data['activity'])[i]['kind']) {
                            'qr' => Icons.qr_code_2_outlined,
                            'shipment' => Icons.local_shipping_outlined,
                            _ => Icons.view_in_ar_outlined,
                          },
                          title:
                              '${records(data['activity'])[i]['code']} · ${statusLabel(records(data['activity'])[i]['action'])}',
                          subtitle: wib(
                            records(data['activity'])[i]['happened'],
                          ),
                          onTap: () => go(
                            context,
                            switch (records(data['activity'])[i]['kind']) {
                              'qr' => 'riwayat-qr',
                              'shipment' => 'distribusi',
                              _ => 'alokasi',
                            },
                          ),
                        ),
                      ],
                  ],
                ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                role == UserRole.warehouse
                    ? 'Operasi gudang'
                    : 'Status operasional',
                style: text.titleLarge,
              ),
            ),
            IconButton(
              onPressed: refresh,
              tooltip: 'Muat ulang ringkasan',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: FleetSpace.xs),
        FleetMetricSlab.rich(items: metrics),
        const SizedBox(height: FleetSpace.md),
        LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth >= 820
                ? (box.maxWidth - FleetSpace.md) / 2
                : box.maxWidth;
            return Wrap(
              spacing: FleetSpace.md,
              runSpacing: FleetSpace.md,
              children: [
                for (final section in sections)
                  SizedBox(width: width, child: section),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CapacityBento extends StatelessWidget {
  const _CapacityBento({required this.allocations, required this.qr});
  final ReportRow allocations;
  final ReportRow qr;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final volume = allocations['volume'] as num?;
    final weight = allocations['weight'] as num?;
    final confirmed = amount(allocations, 'confirmed');
    final draft = amount(allocations, 'draft');
    final allocatedUnits = amount(allocations, 'allocated');
    final unallocatedUnits = amount(allocations, 'unallocated');
    final expectedQr = amount(qr, 'expected');
    final loadedQr = amount(qr, 'loaded');

    String remainingLabel(num val) {
      final rem = (100 - val).clamp(0, 100);
      return 'Sisa ${number(rem)}%';
    }

    return FleetBentoTile(
      color: FleetColors.redWash,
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
                'Utilisasi alokasi aktif',
                style: text.titleMedium?.copyWith(color: FleetColors.redDark),
              ),
              FleetStatus(
                '${number(confirmed)} terkonfirmasi',
                tone: confirmed > 0 ? StatusTone.error : StatusTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: FleetSpace.md),
          if (volume == null && weight == null)
            Text(
              'Belum ada kapasitas teralokasi',
              style: text.bodyMedium?.copyWith(color: FleetColors.redDark),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (volume != null)
                  FleetRingGauge(
                    percent: volume.toDouble(),
                    centerText: '${number(volume)}%',
                    label: 'Volume terpakai',
                    sublabel: remainingLabel(volume),
                    color: FleetColors.red,
                    trackColor: Colors.white.withValues(alpha: 0.72),
                  ),
                if (weight != null)
                  FleetRingGauge(
                    percent: weight.toDouble(),
                    centerText: '${number(weight)}%',
                    label: 'Berat terpakai',
                    sublabel: remainingLabel(weight),
                    color: FleetColors.ink,
                    trackColor: Colors.white.withValues(alpha: 0.72),
                  ),
              ],
            ),
          const SizedBox(height: FleetSpace.md),
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.82),
              borderRadius: FleetRadius.control,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: FleetSpace.md,
                vertical: 10,
              ),
              child: Row(
                children: [
                  _MiniStat(label: 'Draf', value: number(draft)),
                  const _StatDivider(),
                  _MiniStat(
                    label: 'Teralokasi',
                    value: '${number(allocatedUnits)} unit',
                  ),
                  const _StatDivider(),
                  _MiniStat(
                    label: unallocatedUnits > 0 ? 'Tertahan' : 'Dimuat QR',
                    value: unallocatedUnits > 0
                        ? '${number(unallocatedUnits)} unit'
                        : '${number(loadedQr)}/${number(expectedQr)}',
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleSmall?.copyWith(
              color: FleetColors.ink,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.labelSmall?.copyWith(color: FleetColors.muted),
          ),
        ],
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 28,
    color: const Color(0xFFE7DCD8),
  );
}

class _TrendBento extends StatelessWidget {
  const _TrendBento({
    required this.trend,
    required this.shipments,
    required this.activeShipments,
  });

  final List<ReportRow> trend;
  final ReportRow shipments;
  final num activeShipments;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final maxVal = trend.fold<num>(
      0,
      (max, row) => amount(row, 'n') > max ? amount(row, 'n') : max,
    );
    return _DashboardTile(
      title: 'Jadwal pengiriman · 7 hari',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (activeShipments == 0 && amount(shipments, 'completed') == 0)
            const Padding(
              padding: EdgeInsets.only(bottom: FleetSpace.sm),
              child: Text(
                'Belum ada pengiriman aktif atau selesai.',
                style: TextStyle(color: FleetColors.muted),
              ),
            ),
          if (trend.isNotEmpty) ...[
            SizedBox(
              height: 112,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final row in trend) ...[
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              number(amount(row, 'n')),
                              style: text.labelSmall?.copyWith(
                                color: FleetColors.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: maxVal <= 0
                                  ? 6
                                  : (6 + (amount(row, 'n') / maxVal) * 62)
                                        .toDouble(),
                              decoration: BoxDecoration(
                                color: amount(row, 'n') > 0
                                    ? FleetColors.red
                                    : FleetColors.alternate,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(8),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              row['day'].toString().length >= 5
                                  ? row['day'].toString().substring(5)
                                  : row['day'].toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelSmall?.copyWith(
                                color: FleetColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: FleetSpace.md),
          ],
          Wrap(
            spacing: FleetSpace.xs,
            runSpacing: FleetSpace.xs,
            children: [
              FleetStatus('Terjadwal ${number(amount(shipments, 'scheduled'))}'),
              FleetStatus(
                'Jalan ${number(amount(shipments, 'in_transit'))}',
                tone: StatusTone.warning,
              ),
              FleetStatus(
                'Selesai ${number(amount(shipments, 'completed'))}',
                tone: StatusTone.success,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashboardTile extends StatelessWidget {
  const _DashboardTile({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => FleetBentoTile(
    padding: const EdgeInsets.all(FleetSpace.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: FleetSpace.md),
        child,
      ],
    ),
  );
}

class _InteractiveRow extends StatelessWidget {
  const _InteractiveRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: FleetRadius.control,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(
                color: FleetColors.alternate,
                borderRadius: FleetRadius.control,
              ),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(icon, size: 18, color: FleetColors.ink),
              ),
            ),
            const SizedBox(width: FleetSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleSmall),
                  Text(
                    subtitle,
                    style: text.bodySmall?.copyWith(color: FleetColors.muted),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: FleetColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}
