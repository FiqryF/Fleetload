import 'package:fleetload/features/loading/domain/qr_matrix_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectValidFinder(QrMatrix m, int topLeftX, int topLeftY) {
    for (var dy = 0; dy < 7; dy++) {
      for (var dx = 0; dx < 7; dx++) {
        final isBorder = dx == 0 || dx == 6 || dy == 0 || dy == 6;
        final isCenter = dx >= 2 && dx <= 4 && dy >= 2 && dy <= 4;
        expect(
          m.isDark(topLeftX + dx, topLeftY + dy),
          isBorder || isCenter,
          reason: 'Finder mismatch at ($topLeftX+$dx, $topLeftY+$dy)',
        );
      }
    }
  }

  test('encodes valid ISO/IEC 18004 structure across versions 1..10', () {
    final samples = <int, String>{
      1: 'FLCGO:A1',
      2: 'FLCGO:DEMO-C01-SAMPLE-OK',
      3: 'FLQR:AL-00001:001:DEMO-C01#1-EXTRA',
      4: 'A' * 55,
      5: 'B' * 80,
      6: 'C' * 100,
      7: 'D' * 120,
      8: 'E' * 145,
      9: 'F' * 175,
      10: 'G' * 205,
    };

    for (final entry in samples.entries) {
      final m = QrMatrixEncoder.encode(entry.value);
      expect(m.version, entry.key, reason: 'Unexpected version for ${entry.value.length} bytes');
      expect(m.size, 17 + 4 * m.version);
      expect(m.modules.length, m.size * m.size);

      // Three finder patterns.
      expectValidFinder(m, 0, 0);
      expectValidFinder(m, m.size - 7, 0);
      expectValidFinder(m, 0, m.size - 7);

      // Timing patterns.
      for (var i = 8; i < m.size - 8; i++) {
        expect(m.isDark(i, 6), i.isEven);
        expect(m.isDark(6, i), i.isEven);
      }

      // Mandatory dark module.
      expect(m.isDark(8, m.size - 8), isTrue);

      // Deterministic output.
      final again = QrMatrixEncoder.encode(entry.value);
      expect(again.modules, equals(m.modules));
    }
  });

  test('format bits and zigzag data bits decode back to original payload', () {
    // Independently check ECC-M format info BCH + mask recovery and decode payload.
    for (final payload in [
      'FLCGO:DEMO-C01',
      'FLQR:AL-00001:001:DEMO-C01#1',
      'FLQR:AL-00042:012:QR-FRAGILE-ITEM#4',
    ]) {
      final m = QrMatrixEncoder.encode(payload);
      final s = m.size;

      // Read 15 format bits from copy 1 (top-left).
      var fmt = 0;
      for (var i = 14; i >= 9; i--) {
        fmt = (fmt << 1) | (m.isDark(14 - i, 8) ? 1 : 0);
      }
      fmt = (fmt << 1) | (m.isDark(7, 8) ? 1 : 0);
      fmt = (fmt << 1) | (m.isDark(8, 8) ? 1 : 0);
      fmt = (fmt << 1) | (m.isDark(8, 7) ? 1 : 0);
      for (var i = 5; i >= 0; i--) {
        fmt = (fmt << 1) | (m.isDark(8, i) ? 1 : 0);
      }
      final unmaskedFmt = fmt ^ 0x5412;
      final ecLevel = (unmaskedFmt >> 13) & 0x3;
      final mask = (unmaskedFmt >> 10) & 0x7;
      expect(ecLevel, 0, reason: 'ECC level M must encode as 00');

      // Rebuild function mask independently (versions 1..3).
      final isFn = List<bool>.filled(s * s, false);
      void markRect(int x0, int y0, int w, int h) {
        for (var y = y0; y < y0 + h; y++) {
          for (var x = x0; x < x0 + w; x++) {
            if (x >= 0 && y >= 0 && x < s && y < s) isFn[y * s + x] = true;
          }
        }
      }
      markRect(0, 0, 9, 9);
      markRect(s - 8, 0, 8, 9);
      markRect(0, s - 8, 9, 8);
      for (var i = 0; i < s; i++) {
        isFn[6 * s + i] = true;
        isFn[i * s + 6] = true;
      }
      if (m.version >= 2) {
        final c = m.version == 2 ? 18 : 22;
        markRect(c - 2, c - 2, 5, 5);
      }

      final bits = <int>[];
      for (var right = s - 1; right >= 1; right -= 2) {
        if (right == 6) right = 5;
        for (var vert = 0; vert < s; vert++) {
          for (var j = 0; j < 2; j++) {
            final x = right - j;
            final upward = ((right + 1) & 2) == 0;
            final y = upward ? s - 1 - vert : vert;
            if (isFn[y * s + x]) continue;
            final inv = switch (mask) {
              0 => (x + y) % 2 == 0,
              1 => y % 2 == 0,
              2 => x % 3 == 0,
              3 => (x + y) % 3 == 0,
              4 => ((x ~/ 3) + (y ~/ 2)) % 2 == 0,
              5 => (x * y) % 2 + (x * y) % 3 == 0,
              6 => ((x * y) % 2 + (x * y) % 3) % 2 == 0,
              7 => ((x + y) % 2 + (x * y) % 3) % 2 == 0,
              _ => false,
            };
            final dark = m.isDark(x, y) ^ inv;
            bits.add(dark ? 1 : 0);
          }
        }
      }

      int readBits(int start, int len) {
        var val = 0;
        for (var i = 0; i < len; i++) {
          val = (val << 1) | bits[start + i];
        }
        return val;
      }

      expect(readBits(0, 4), 4, reason: 'Mode must be Byte (0100)');
      final len = readBits(4, 8);
      expect(len, payload.length);
      final chars = [for (var i = 0; i < len; i++) readBits(12 + i * 8, 8)];
      expect(String.fromCharCodes(chars), payload);
    }
  });

  test('rejects empty and oversized payloads', () {
    expect(() => QrMatrixEncoder.encode(''), throwsArgumentError);
    expect(() => QrMatrixEncoder.encode('X' * 220), throwsArgumentError);
  });

  test('format and parse helpers handle unit, cargo, and raw QR codes', () {
    expect(cargoQrPayload(' demo-c01 '), 'FLCGO:DEMO-C01');
    final unit = allocationUnitQrPayload(
      allocationCode: 'al-00007',
      loadingOrder: 3,
      cargoCode: 'demo-c02',
      unitIndex: 2,
    );
    expect(unit, 'FLQR:AL-00007:003:DEMO-C02#2');

    final parsedUnit = parseFleetQrCode(unit.toLowerCase())!;
    expect(parsedUnit.kind, FleetQrKind.unit);
    expect(parsedUnit.allocationCode, 'AL-00007');
    expect(parsedUnit.loadingOrder, 3);
    expect(parsedUnit.cargoCode, 'DEMO-C02');
    expect(parsedUnit.unitIndex, 2);

    final parsedCargo = parseFleetQrCode(' flcgo:cgo-99 ')!;
    expect(parsedCargo.kind, FleetQrKind.cargo);
    expect(parsedCargo.cargoCode, 'CGO-99');

    final parsedRaw = parseFleetQrCode('cgo-99')!;
    expect(parsedRaw.kind, FleetQrKind.raw);
    expect(parsedRaw.normalized, 'CGO-99');

    expect(parseFleetQrCode('   '), isNull);
  });
}
