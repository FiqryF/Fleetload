import 'dart:convert';

import 'package:fleetload/features/reporting/report_export.dart';
import 'package:fleetload/features/reporting/reporting_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'CSV keeps Indonesian labels, escapes quotes and neutralizes formulas',
    () {
      final csv = utf8.decode(
        reportCsv(ReportType.cargo, [
          {
            'code': 'FL-01',
            'name': '  =SUM(1,2)',
            'category': 'Kotak "kaca"',
            'units': 2,
            'volume': 1.5,
          },
        ]),
      );
      expect(csv, contains('"Kode"'));
      expect(csv, contains('''"'  =SUM(1,2)"'''));
      expect(csv, contains('"Kotak ""kaca"""'));
      expect(csv, contains('"1.5"'));
      expect(csv, endsWith('\r\n'));
    },
  );

  test(
    'PDF contains a branded multipage report using the shared column spec',
    () async {
      final bytes = await reportPdf(
        (
          type: ReportType.cargo,
          from: '2030-01-01',
          through: '2030-01-02',
          status: null,
          search: '',
          vehicle: null,
          offset: 0,
        ),
        {
          'summary': {'total': 70, 'units': 140, 'weight': 280, 'volume': 2},
          'rows': [
            for (var index = 1; index <= 70; index++)
              {
                'code': 'MUAT-$index',
                'name': 'Peti Bandung',
                'status': 'pending',
                'units': 2,
                'weight': 4,
                'volume': 0.05,
                'date': '2030-01-01T17:00:00Z',
              },
          ],
        },
        DateTime.utc(2030, 1, 2),
      );
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(bytes.length, greaterThan(10000));
    },
  );

  test('WIB day crosses the UTC date boundary', () {
    expect(wib('2030-01-01T17:00:00Z'), '2030-01-02 00:00 WIB');
  });
}
