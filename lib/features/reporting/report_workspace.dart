import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/ui.dart';
import 'report_export.dart';
import 'reporting_data.dart';

class ReportWorkspace extends ConsumerStatefulWidget {
  const ReportWorkspace({super.key, required this.accountId});
  final String accountId;
  @override
  ConsumerState<ReportWorkspace> createState() => _ReportWorkspaceState();
}

class _ReportWorkspaceState extends ConsumerState<ReportWorkspace> {
  static const _pageSize = 25;
  final _search = TextEditingController();
  final _horizontal = ScrollController();
  ReportType _type = ReportType.fleet;
  String? _from, _through, _status, _vehicle;
  String _query = '';
  int _offset = 0;
  bool _exporting = false;

  ReportFilter _filter(int offset) => (
    type: _type,
    from: _from,
    through: _through,
    status: _status,
    search: _query,
    vehicle: _vehicle,
    offset: offset,
  );

  @override
  void dispose() {
    _search.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _apply(VoidCallback change) => setState(() {
    change();
    _offset = 0;
  });

  Future<void> _dates(int days) async {
    final now = jakarta(DateTime.now());
    final today = DateTime.utc(now.year, now.month, now.day);
    if (days < 0) {
      _apply(() {
        _from = null;
        _through = null;
      });
    } else if (days == 0) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(today.year + 5, 12, 31),
        currentDate: DateTime(today.year, today.month, today.day),
      );
      if (range != null && mounted) {
        _apply(() {
          _from = dateKey(range.start);
          _through = dateKey(range.end);
        });
      }
    } else {
      _apply(() {
        _from = dateKey(today.subtract(Duration(days: days - 1)));
        _through = dateKey(today);
      });
    }
  }

  Future<void> _export(bool pdf) async {
    final filter = _filter(0);
    setState(() => _exporting = true);
    try {
      final data = await ref
          .read(reportingRepositoryProvider)
          .report(filter, limit: reportExportLimit);
      if (!mounted) return;
      if (records(data['rows']).isEmpty) {
        _notice('Tidak ada catatan yang bisa diekspor.');
        return;
      }
      if (amount(object(data['summary']), 'total') > reportExportLimit) {
        _notice('Ekspor dibatasi 1.000 catatan terbaru.');
      }
      await saveReport(filter, data, pdf: pdf);
    } catch (_) {
      if (mounted) _notice('Ekspor gagal. Periksa koneksi dan coba lagi.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final provider = reportProvider((
      accountId: widget.accountId,
      filter: _filter(_offset),
    ));
    final result = ref.watch(provider);
    final vehicles = _type == ReportType.cargo
        ? const <ReportRow>[]
        : ref.watch(reportVehiclesProvider(widget.accountId)).value ??
              const <ReportRow>[];
    final values = result.value;
    final total = amount(object(values?['summary']), 'total').toInt();
    final rows = records(values?['rows']);
    final columns = reportColumns(_type);
    final wide = MediaQuery.sizeOf(context).width >= FleetSpace.desktop;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FleetBentoTile(
          padding: const EdgeInsets.all(FleetSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FleetSegmentedControl<ReportType>(
                selected: _type,
                onChanged: (next) => _apply(() {
                  _type = next;
                  _status = null;
                  _vehicle = null;
                }),
                options: [
                  for (final type in ReportType.values)
                    (value: type, label: type.label, icon: null),
                ],
              ),
              const SizedBox(height: FleetSpace.md),
              if (wide)
                Wrap(
                  spacing: FleetSpace.sm,
                  runSpacing: FleetSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PopupMenuButton<int>(
                      tooltip: 'Filter tanggal',
                      onSelected: _dates,
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: -1, child: Text('Semua tanggal')),
                        PopupMenuItem(value: 1, child: Text('Hari ini')),
                        PopupMenuItem(value: 7, child: Text('7 hari terakhir')),
                        PopupMenuItem(value: 30, child: Text('30 hari terakhir')),
                        PopupMenuItem(value: 0, child: Text('Rentang khusus')),
                      ],
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: FleetColors.alternate,
                          borderRadius: FleetRadius.pill,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                                color: FleetColors.ink,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _from == null
                                    ? '${_type.dateLabel} · Semua'
                                    : '$_from s/d $_through WIB',
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(color: FleetColors.ink),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 185,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _status,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Status',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        onChanged: (v) => _apply(() => _status = v),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Semua status'),
                          ),
                          for (final s in _type.statuses)
                            DropdownMenuItem<String?>(
                              value: s,
                              child: Text(statusLabel(s)),
                            ),
                        ],
                      ),
                    ),
                    if (vehicles.isNotEmpty)
                      SizedBox(
                        width: 210,
                        child: DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue: _vehicle,
                          decoration: const InputDecoration(
                            labelText: 'Armada',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          onChanged: (v) => _apply(() => _vehicle = v),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Semua armada'),
                            ),
                            for (final row in vehicles)
                              DropdownMenuItem<String?>(
                                value: row['id'] as String,
                                child: Text(
                                  '${row['fleet_code']} · ${row['vehicle_name']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                    SizedBox(
                      width: 260,
                      child: TextField(
                        controller: _search,
                        maxLength: 120,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (v) => _apply(() => _query = v.trim()),
                        decoration: InputDecoration(
                          labelText: 'Cari laporan',
                          counterText: '',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          suffixIcon: IconButton(
                            tooltip: 'Cari',
                            onPressed: () =>
                                _apply(() => _query = _search.text.trim()),
                            icon: const Icon(Icons.search),
                          ),
                        ),
                      ),
                    ),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: PopupMenuButton<int>(
                        tooltip: 'Filter tanggal',
                        onSelected: _dates,
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: -1,
                            child: Text('Semua tanggal'),
                          ),
                          PopupMenuItem(value: 1, child: Text('Hari ini')),
                          PopupMenuItem(
                            value: 7,
                            child: Text('7 hari terakhir'),
                          ),
                          PopupMenuItem(
                            value: 30,
                            child: Text('30 hari terakhir'),
                          ),
                          PopupMenuItem(value: 0, child: Text('Rentang khusus')),
                        ],
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            color: FleetColors.alternate,
                            borderRadius: FleetRadius.pill,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 16,
                                  color: FleetColors.ink,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    _from == null
                                        ? '${_type.dateLabel} · Semua'
                                        : '$_from s/d $_through WIB',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(color: FleetColors.ink),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: FleetSpace.sm),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String?>(
                            initialValue: _status,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                            ),
                            onChanged: (v) => _apply(() => _status = v),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('Semua'),
                              ),
                              for (final s in _type.statuses)
                                DropdownMenuItem<String?>(
                                  value: s,
                                  child: Text(
                                    statusLabel(s),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (vehicles.isNotEmpty) ...[
                          const SizedBox(width: FleetSpace.sm),
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              isExpanded: true,
                              initialValue: _vehicle,
                              decoration: const InputDecoration(
                                labelText: 'Armada',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              onChanged: (v) => _apply(() => _vehicle = v),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Semua'),
                                ),
                                for (final row in vehicles)
                                  DropdownMenuItem<String?>(
                                    value: row['id'] as String,
                                    child: Text(
                                      '${row['fleet_code']} · ${row['vehicle_name']}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: FleetSpace.sm),
                    TextField(
                      controller: _search,
                      maxLength: 120,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (v) => _apply(() => _query = v.trim()),
                      decoration: InputDecoration(
                        labelText: 'Cari laporan',
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        suffixIcon: IconButton(
                          tooltip: 'Cari',
                          onPressed: () =>
                              _apply(() => _query = _search.text.trim()),
                          icon: const Icon(Icons.search),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: FleetSpace.md),
        if (result.isLoading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat laporan'),
        if (result.hasError)
          FleetBentoTile(
            color: FleetColors.redWash,
            padding: const EdgeInsets.all(FleetSpace.md),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: FleetColors.redDark),
                const SizedBox(width: FleetSpace.md),
                const Expanded(child: Text('Laporan gagal dimuat.')),
                TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        if (values != null) ...[
          FleetMetricSlab.rich(
            items: [
              for (final (idx, metric) in reportSummary(_type, values).indexed)
                FleetMetricItem(
                  label: metric.label,
                  value: metric.value.replaceAll('—', '-'),
                  icon: switch (idx % 4) {
                    0 => Icons.assessment_rounded,
                    1 => Icons.inventory_2_rounded,
                    2 => Icons.scale_rounded,
                    _ => Icons.view_in_ar_rounded,
                  },
                  gradient: switch (idx % 4) {
                    0 => FleetMetricGradients.red,
                    1 => FleetMetricGradients.green,
                    2 => FleetMetricGradients.charcoal,
                    _ => FleetMetricGradients.amber,
                  },
                ),
            ],
          ),
          const SizedBox(height: FleetSpace.md),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: total > 0 && !_exporting
                      ? () => _export(false)
                      : null,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text(
                    'Unduh CSV',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: FleetSpace.sm),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: total > 0 && !_exporting
                      ? () => _export(true)
                      : null,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text(
                    'Cetak PDF',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: FleetSpace.xs),
              if (_exporting)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                IconButton.outlined(
                  onPressed: () => ref.invalidate(provider),
                  tooltip: 'Muat ulang laporan',
                  icon: const Icon(Icons.refresh, size: 20),
                ),
            ],
          ),
          const SizedBox(height: FleetSpace.md),
          if (rows.isEmpty)
            const EmptyPanel(
              icon: Icons.assessment_outlined,
              title: 'Tidak ada catatan',
              description: 'Ubah filter atau periksa kembali rentang tanggal.',
            )
          else if (wide)
            FleetBentoTile(
              padding: const EdgeInsets.all(FleetSpace.sm),
              child: Scrollbar(
                controller: _horizontal,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _horizontal,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 10),
                  child: DataTable(
                    headingTextStyle: Theme.of(context).textTheme.labelMedium
                        ?.copyWith(
                          color: FleetColors.muted,
                          fontWeight: FontWeight.w700,
                        ),
                    columns: columns
                        .map((c) => DataColumn(label: Text(c.label)))
                        .toList(),
                    rows: rows
                        .map(
                          (r) => DataRow(
                            cells: columns
                                .map(
                                  (c) => DataCell(
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 180,
                                      ),
                                      child: Text(
                                        c.format(r[c.key]),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in rows) ...[
                  _MobileReportCard(type: _type, row: r, columns: columns),
                  const SizedBox(height: FleetSpace.sm),
                ],
              ],
            ),
          if (total > 0)
            Padding(
              padding: const EdgeInsets.only(top: FleetSpace.sm),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    onPressed: _offset > 0
                        ? () => setState(() => _offset -= _pageSize)
                        : null,
                    tooltip: 'Halaman sebelumnya',
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(
                    '${_offset + 1} sampai ${_offset + rows.length} dari $total',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  IconButton(
                    onPressed: _offset + _pageSize < total
                        ? () => setState(() => _offset += _pageSize)
                        : null,
                    tooltip: 'Halaman berikutnya',
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: FleetSpace.lg),
      ],
    );
  }
}

class _MobileReportCard extends StatelessWidget {
  const _MobileReportCard({
    required this.type,
    required this.row,
    required this.columns,
  });

  final ReportType type;
  final ReportRow row;
  final List<ReportColumn> columns;

  String _titleCase(Object? value) {
    final raw = (value?.toString() ?? '').replaceAll('_', ' ').trim();
    if (raw.isEmpty) return '';
    return raw
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  StatusTone _toneFor(String status) => switch (status.toLowerCase()) {
    'available' || 'completed' || 'confirmed' || 'fulfilled' || 'delivered' =>
      StatusTone.success,
    'maintenance' || 'pending' || 'in_transit' || 'draft' || 'scheduled' =>
      StatusTone.warning,
    'cancelled' || 'inactive' => StatusTone.error,
    _ => StatusTone.neutral,
  };

  String _fmtDate(Object? value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '-';
    return formatIdDate(parsed);
  }

  num? _asNum(Object? value) => value is num ? value : null;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final code = row['code']?.toString() ?? '-';
    final name = row['name']?.toString() ?? '-';
    final rawStatus = row['status']?.toString() ?? '';
    final statusText = statusLabel(rawStatus);

    final subtitle = switch (type) {
      ReportType.fleet => [
        _titleCase(row['type']),
        (row['plate']?.toString() ?? '').trim(),
      ].where((s) => s.isNotEmpty).join(' · '),
      ReportType.cargo => statusLabel(row['category']),
      ReportType.allocation =>
        _asNum(row['unallocated']) != null && (_asNum(row['unallocated'])! > 0)
            ? 'Sisa belum teralokasi: ${formatIdNumber(_asNum(row['unallocated'])!, maxDecimals: 0)} unit'
            : '',
      ReportType.shipment => [
        (row['origin']?.toString() ?? '').trim(),
        (row['destination']?.toString() ?? '').trim(),
      ].where((s) => s.isNotEmpty).join(' → '),
    };

    final kpis = <(String label, String value)>[
      ...switch (type) {
        ReportType.fleet => [
          if (_asNum(row['weight']) case final w?)
            ('Kapasitas muat', '${formatIdNumber(w)} kg'),
          if (_asNum(row['volume']) case final v?)
            ('Kompartemen', '${formatIdNumber(v)} m³'),
          if (_asNum(row['volume_pct']) case final vp?)
            ('Util. volume', '${formatIdNumber(vp, maxDecimals: 1)}%'),
        ],
        ReportType.cargo => [
          if (_asNum(row['units']) case final u?)
            ('Jumlah', '${formatIdNumber(u, maxDecimals: 0)} unit'),
          if (_asNum(row['weight']) case final w?)
            ('Total berat', '${formatIdNumber(w)} kg'),
          if (_asNum(row['volume']) case final v?)
            ('Volume', '${formatIdNumber(v)} m³'),
        ],
        ReportType.allocation => [
          if (_asNum(row['units']) case final u?)
            ('Dialokasi', '${formatIdNumber(u, maxDecimals: 0)} unit'),
          if (_asNum(row['volume_pct']) case final vp?)
            ('Volume', '${formatIdNumber(vp, maxDecimals: 1)}%'),
          if (_asNum(row['weight_pct']) case final wp?)
            ('Berat', '${formatIdNumber(wp, maxDecimals: 1)}%'),
        ],
        ReportType.shipment => [
          (
            'Pengemudi',
            (row['driver']?.toString() ?? '').trim().isEmpty
                ? 'Belum ditugaskan'
                : row['driver'].toString(),
          ),
          if (row['completed'] != null)
            ('Selesai', _fmtDate(row['completed']))
          else if (row['arrived'] != null)
            ('Tiba', _fmtDate(row['arrived']))
          else if (row['departed'] != null)
            ('Berangkat', _fmtDate(row['departed'])),
        ],
      },
    ];

    final driverName = (row['driver']?.toString() ?? '').trim();

    return FleetBentoTile(
      padding: const EdgeInsets.all(FleetSpace.lg),
      borderColor: FleetColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: text.titleMedium?.copyWith(
                    color: FleetColors.ink,
                  ),
                ),
              ),
              const SizedBox(width: FleetSpace.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: FleetStatus(statusText, tone: _toneFor(rawStatus)),
              ),
            ],
          ),
          const SizedBox(height: FleetSpace.xs),
          Text(
            subtitle.isEmpty ? code : '$code · $subtitle',
            style: text.bodySmall?.copyWith(
              color: FleetColors.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (kpis.isNotEmpty) ...[
            const SizedBox(height: FleetSpace.md),
            const Divider(height: 1),
            const SizedBox(height: FleetSpace.md),
            Wrap(
              spacing: FleetSpace.xl,
              runSpacing: FleetSpace.sm,
              children: [
                for (final (label, value) in kpis)
                  _CardField(label: label, value: value),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: FleetSpace.md,
            runSpacing: FleetSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _fmtDate(row['date']),
                style: text.bodySmall?.copyWith(
                  color: FleetColors.muted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (type == ReportType.fleet) ...[
                Text(
                  driverName.isEmpty ? 'Belum ditugaskan' : driverName,
                  style: text.bodySmall?.copyWith(
                    color: FleetColors.muted,
                  ),
                ),
              ] else if (type == ReportType.cargo &&
                  row['fragile'] == true) ...[
                const FleetStatus('Pecah belah', tone: StatusTone.warning),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CardField extends StatelessWidget {
  const _CardField({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: text.bodySmall?.copyWith(color: FleetColors.muted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: text.titleMedium?.copyWith(
            color: FleetColors.ink,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
