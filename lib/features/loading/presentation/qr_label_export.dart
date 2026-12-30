import 'dart:ui' as ui;

import 'package:file_saver/file_saver.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../domain/qr_matrix_encoder.dart';

typedef CargoQrLabel = ({
  String title,
  String subtitle,
  String code,
  String handling,
});

Future<Uint8List> renderQrPng(String code) async {
  final matrix = QrMatrixEncoder.encode(code);
  const scale = 12.0;
  final edge = ((matrix.size + 8) * scale).round();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  final ink = ui.Paint()..isAntiAlias = false;
  for (var y = 0; y < matrix.size; y++) {
    for (var x = 0; x < matrix.size; x++) {
      if (matrix.isDark(x, y)) {
        canvas.drawRect(
          ui.Rect.fromLTWH((x + 4) * scale, (y + 4) * scale, scale, scale),
          ink,
        );
      }
    }
  }
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(edge, edge);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<void> downloadQrPng(CargoQrLabel label) async {
  await FileSaver.instance.saveToDownloads(
    name: label.subtitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-'),
    bytes: await renderQrPng(label.code),
    fileExtension: 'png',
    mimeType: MimeType.png,
  );
}

Future<Uint8List> createQrLabelPdf(List<CargoQrLabel> labels) async {
  final logo = pw.MemoryImage(
    (await rootBundle.load('assets/images/fleetload-wordmark.png')).buffer
        .asUint8List(),
  );
  final doc = pw.Document();
  for (var start = 0; start < labels.length; start += 8) {
    final cards = <pw.Widget>[];
    for (final label in labels.skip(start).take(8)) {
      final qr = pw.MemoryImage(await renderQrPng(label.code));
      cards.add(
        pw.Container(
          width: 248,
          height: 172,
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: .5)),
          child: pw.Row(
            children: [
              pw.Image(qr, width: 99, height: 99),
              pw.SizedBox(width: 6),
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.center,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Image(logo, width: 88),
                    pw.SizedBox(height: 7),
                    pw.Text(
                      label.subtitle,
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                    pw.Text(
                      label.title,
                      maxLines: 3,
                      overflow: pw.TextOverflow.clip,
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    if (label.handling.isNotEmpty)
                      pw.Text(
                        label.handling,
                        style: const pw.TextStyle(fontSize: 8),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(30),
        build: (_) => pw.Wrap(spacing: 9, runSpacing: 9, children: cards),
      ),
    );
  }
  return doc.save();
}

Future<void> printQrLabels(List<CargoQrLabel> labels) async {
  if (labels.isEmpty) return;
  final bytes = await createQrLabelPdf(labels);
  await Printing.layoutPdf(
    name: 'FleetLoad-label-QR.pdf',
    format: PdfPageFormat.a4,
    onLayout: (_) async => bytes,
  );
}
