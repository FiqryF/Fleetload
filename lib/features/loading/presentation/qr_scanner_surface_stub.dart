import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';

Widget buildQrScannerSurface({
  required bool active,
  required ValueChanged<String> onDetected,
  ValueChanged<String>? onError,
}) {
  if (!active) return const SizedBox.shrink();
  return DecoratedBox(
    decoration: BoxDecoration(
      color: FleetColors.ink,
      borderRadius: FleetRadius.panel,
    ),
    child: const Padding(
      padding: EdgeInsets.all(FleetSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.qr_code_scanner_outlined,
            color: FleetColors.warm,
            size: 24,
          ),
          SizedBox(width: FleetSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kamera langsung belum aktif pada platform ini',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: FleetSpace.xs),
                Text(
                  'Gunakan pemindai barcode/QR USB/Bluetooth atau ketik kode FLQR/FLCGO pada kolom verifikasi di bawah. Kamera langsung berbasis BarcodeDetector aktif pada browser Web modern.',
                  style: TextStyle(color: FleetColors.warm, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
