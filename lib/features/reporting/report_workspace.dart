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
                      decoration: BoxDecoration(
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
                    width: wide ? 185 : double.infinity,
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
                      width: wide ? 210 : double.infinity,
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
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: wide ? 260 : double.infinity,
                    ),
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
          FleetMetricSlab(
            metrics: [
              for (final metric in reportSummary(_type, values))
                (metric.label, metric.value),
            ],
          ),
          const SizedBox(height: FleetSpace.md),
          Wrap(
            spacing: FleetSpace.sm,
            runSpacing: FleetSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: total > 0 && !_exporting
                    ? () => _export(false)
                    : null,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Unduh CSV'),
              ),
              OutlinedButton.icon(
                onPressed: total > 0 && !_exporting
                    ? () => _export(true)
                    : null,
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: const Text('Cetak PDF'),
              ),
              if (_exporting)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              IconButton(
                onPressed: () => ref.invalidate(provider),
                tooltip: 'Muat ulang laporan',
                icon: const Icon(Icons.refresh),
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
                  _MobileReportCard(row: r, columns: columns),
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
  const _MobileReportCard({required this.row, required this.columns});

  final ReportRow row;
  final List<ReportColumn> columns;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final titleCol = columns.first;
    final rest = columns.skip(1).toList();
    return FleetBentoTile(
      padding: const EdgeInsets.all(FleetSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titleCol.format(row[titleCol.key]),
            style: text.titleSmall?.copyWith(color: FleetColors.redDark),
          ),
          const SizedBox(height: FleetSpace.xs),
          Wrap(
            spacing: FleetSpace.lg,
            runSpacing: 6,
            children: [
              for (final c in rest)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.label,
                      style: text.labelSmall?.copyWith(
                        color: FleetColors.muted,
                      ),
                    ),
                    Text(
                      c.format(row[c.key]),
                      style: text.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}
