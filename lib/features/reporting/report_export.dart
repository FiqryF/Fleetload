import 'dart:convert';

import 'package:file_saver/file_saver.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'reporting_data.dart';

typedef ReportColumn = ({
  String label,
  String key,
  String Function(Object?) format,
});

String display(Object? value) => value?.toString() ?? '—';
String _date(Object? value) => wib(value);
String _flag(Object? value) => value == true ? 'Ya' : 'Tidak';

List<ReportColumn> reportColumns(ReportType type) => [
  (label: 'Kode', key: 'code', format: display),
  (
    label: type == ReportType.cargo ? 'Nama muatan' : 'Armada',
    key: 'name',
    format: display,
  ),
  (label: 'Status', key: 'status', format: statusLabel),
  (label: type.dateLabel, key: 'date', format: _date),
  ...switch (type) {
    ReportType.fleet => <ReportColumn>[
      (label: 'Pelat', key: 'plate', format: display),
      (label: 'Tipe', key: 'type', format: statusLabel),
      (label: 'Pengemudi', key: 'driver', format: display),
      (label: 'Payload (kg)', key: 'weight', format: number),
      (label: 'Kompartemen (m³)', key: 'volume', format: number),
      (label: 'Volume (%)', key: 'volume_pct', format: number),
      (label: 'Berat (%)', key: 'weight_pct', format: number),
    ],
    ReportType.cargo => <ReportColumn>[
      (label: 'Kategori', key: 'category', format: statusLabel),
      (label: 'Unit', key: 'units', format: number),
      (label: 'Berat (kg)', key: 'weight', format: number),
      (label: 'Volume (m³)', key: 'volume', format: number),
      (label: 'Rapuh', key: 'fragile', format: _flag),
      (label: 'Bisa ditumpuk', key: 'stackable', format: _flag),
    ],
    ReportType.allocation => <ReportColumn>[
      (label: 'Dialokasi', key: 'units', format: number),
      (label: 'Sisa', key: 'unallocated', format: number),
      (label: 'Berat (kg)', key: 'weight', format: number),
      (label: 'Volume (m³)', key: 'volume', format: number),
      (label: 'Volume (%)', key: 'volume_pct', format: number),
      (label: 'Berat (%)', key: 'weight_pct', format: number),
    ],
    ReportType.shipment => <ReportColumn>[
      (label: 'Pengemudi', key: 'driver', format: display),
      (label: 'Asal', key: 'origin', format: display),
      (label: 'Tujuan', key: 'destination', format: display),
      (label: 'Berangkat', key: 'departed', format: _date),
      (label: 'Tiba', key: 'arrived', format: _date),
      (label: 'Selesai', key: 'completed', format: _date),
      (label: 'Muat selesai', key: 'loaded', format: _date),
      (label: 'Bongkar selesai', key: 'unloaded', format: _date),
    ],
  },
];

List<({String label, String value})> reportSummary(
  ReportType type,
  ReportRow result,
) {
  final stats = object(result['summary']);
  final states = object(result['statuses']);
  return [
    (label: 'Total catatan', value: number(stats['total'])),
    for (final status in type.statuses)
      if (states.containsKey(status))
        (label: statusLabel(status), value: number(states[status])),
    if (type == ReportType.cargo || type == ReportType.allocation) ...[
      (label: 'Unit', value: number(stats['units'])),
      (label: 'Berat (kg)', value: number(stats['weight'])),
      (label: 'Volume (m³)', value: number(stats['volume'])),
    ],
    if (type == ReportType.allocation) ...[
      (label: 'Utilisasi volume (%)', value: number(stats['volume_pct'])),
      (label: 'Utilisasi berat (%)', value: number(stats['weight_pct'])),
    ],
  ];
}

String csvCell(String text, {bool formulaSafe = false}) {
  final unsafe = RegExp(r'^(?:\s*[=+@-]|[\t\r\n])').hasMatch(text);
  final escaped = formulaSafe && unsafe ? "'$text" : text;
  return '"${escaped.replaceAll('"', '""')}"';
}

Uint8List reportCsv(ReportType type, List<ReportRow> rows) {
  final columns = reportColumns(type);
  final lines = [
    columns.map((c) => csvCell(c.label)).join(','),
    for (final row in rows)
      columns
          .map(
            (c) => csvCell(
              c.format(row[c.key]),
              formulaSafe: row[c.key] is String,
            ),
          )
          .join(','),
  ];
  return Uint8List.fromList(utf8.encode('\uFEFF${lines.join('\r\n')}\r\n'));
}

const reportExportLimit = 1000;

Future<Uint8List> reportPdf(
  ReportFilter filter,
  ReportRow result,
  DateTime generated,
) async {
  final columns = reportColumns(filter.type);
  final rows = records(result['rows']);
  final logo = await rootBundle.load('assets/images/fleetload-wordmark.png');
  final image = pw.MemoryImage(
    logo.buffer.asUint8List(logo.offsetInBytes, logo.lengthInBytes),
  );
  final doc = pw.Document();
  final period = filter.from == null
      ? 'Semua tanggal'
      : '${filter.from} hingga ${filter.through} WIB';
  final summary = reportSummary(filter.type, result);
  String ascii(String text) => text.replaceAll('—', '-');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(26),
      maxPages: 100,
      header: (_) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Image(image, width: 100),
          pw.Text(
            'Laporan ${filter.type.label}',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
      footer: (page) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'FleetLoad · Operasi logistik',
            style: const pw.TextStyle(fontSize: 8),
          ),
          pw.Text(
            '${page.pageNumber} / ${page.pagesCount}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ],
      ),
      build: (_) => [
        pw.SizedBox(height: 10),
        pw.Text('${filter.type.dateLabel} · $period'),
        pw.Text(
          'Dibuat ${wib(generated.toUtc().toIso8601String())} · ${rows.length} dari ${object(result['summary'])['total']} catatan',
          style: const pw.TextStyle(fontSize: 9),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
          summary.map((v) => '${v.label} ${ascii(v.value)}').join('  |  '),
          style: const pw.TextStyle(fontSize: 9),
        ),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: columns.map((c) => c.label).toList(),
          data: rows
              .map(
                (row) =>
                    columns.map((c) => ascii(c.format(row[c.key]))).toList(),
              )
              .toList(),
          headerDecoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF872820),
          ),
          headerStyle: pw.TextStyle(
            color: PdfColors.white,
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
          ),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellPadding: const pw.EdgeInsets.all(4),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        ),
      ],
    ),
  );
  return doc.save();
}

Future<void> saveReport(
  ReportFilter filter,
  ReportRow result, {
  required bool pdf,
}) async {
  final now = DateTime.now();
  final name = 'FleetLoad_${filter.type.name}_${dateKey(jakarta(now))}';
  if (pdf) {
    final bytes = await reportPdf(filter, result, now);
    await Printing.layoutPdf(
      name: '$name.pdf',
      format: PdfPageFormat.a4.landscape,
      onLayout: (_) async => bytes,
    );
  } else {
    await FileSaver.instance.saveToDownloads(
      name: name,
      bytes: reportCsv(filter.type, records(result['rows'])),
      fileExtension: 'csv',
      mimeType: MimeType.csv,
    );
  }
}
