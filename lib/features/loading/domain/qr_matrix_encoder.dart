import 'dart:convert';

import 'package:qr/qr.dart';

/// Immutable QR Code symbol matrix encoded per ISO/IEC 18004 (Byte mode, ECC Level M).
class QrMatrix {
  const QrMatrix({
    required this.version,
    required this.size,
    required this.modules,
  });

  final int version;
  final int size;
  final List<bool> modules;

  bool isDark(int x, int y) => modules[y * size + x];
}

/// Shared encoder for previews and exports. Keep the original 1–10 version limit.
class QrMatrixEncoder {
  const QrMatrixEncoder._();

  static QrMatrix encode(String text) {
    if (text.isEmpty || utf8.encode(text).length > 213) {
      throw ArgumentError('QR payload must contain 1 to 213 UTF-8 bytes.');
    }
    final qr = QrImage(
      QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M),
    );
    final size = qr.moduleCount;
    return QrMatrix(
      version: qr.typeNumber,
      size: size,
      modules: List.generate(
        size * size,
        (index) => qr.isDark(index ~/ size, index % size),
        growable: false,
      ),
    );
  }
}

enum FleetQrKind { unit, cargo, raw }

class ParsedFleetQr {
  const ParsedFleetQr({
    required this.kind,
    required this.normalized,
    this.allocationCode,
    this.loadingOrder,
    this.cargoCode,
    this.unitIndex,
  });

  final FleetQrKind kind;
  final String normalized;
  final String? allocationCode;
  final int? loadingOrder;
  final String? cargoCode;
  final int? unitIndex;
}

/// Deterministic QR payload for a cargo catalog record (KF-02).
String cargoQrPayload(String cargoCode) =>
    'FLCGO:${cargoCode.trim().toUpperCase()}';

/// Deterministic QR payload matching the PostgreSQL trigger
/// `fleetload_private.assign_allocation_item_qr()`.
String allocationUnitQrPayload({
  required String allocationCode,
  required int loadingOrder,
  required String cargoCode,
  required int unitIndex,
}) =>
    'FLQR:${allocationCode.trim().toUpperCase()}:'
    '${loadingOrder.toString().padLeft(3, '0')}:'
    '${cargoCode.trim().toUpperCase()}#$unitIndex';

ParsedFleetQr? parseFleetQrCode(String raw) {
  final normalized = raw.trim().toUpperCase();
  if (normalized.isEmpty) return null;

  final unitMatch = RegExp(r'^FLQR:([A-Z0-9-]+):(\d{1,5}):([A-Z0-9-]+)#(\d+)$')
      .firstMatch(normalized);
  if (unitMatch != null) {
    return ParsedFleetQr(
      kind: FleetQrKind.unit,
      normalized: normalized,
      allocationCode: unitMatch.group(1),
      loadingOrder: int.tryParse(unitMatch.group(2)!),
      cargoCode: unitMatch.group(3),
      unitIndex: int.tryParse(unitMatch.group(4)!),
    );
  }

  final cargoMatch = RegExp(r'^FLCGO:([A-Z0-9-]+)$').firstMatch(normalized);
  if (cargoMatch != null) {
    return ParsedFleetQr(
      kind: FleetQrKind.cargo,
      normalized: normalized,
      cargoCode: cargoMatch.group(1),
    );
  }

  return ParsedFleetQr(kind: FleetQrKind.raw, normalized: normalized);
}
