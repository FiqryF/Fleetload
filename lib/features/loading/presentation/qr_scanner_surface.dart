import 'package:material_ui/material_ui.dart';

import 'qr_scanner_surface_stub.dart'
    if (dart.library.js_interop) 'qr_scanner_surface_web.dart'
    if (dart.library.io) 'qr_scanner_surface_android.dart'
    as impl;

/// Cross-platform QR camera scanner surface.
///
/// Web streams browser camera frames through a bundled QR detector. Android
/// uses CameraX and ML Kit through mobile_scanner. Other targets use manual input.
class QrScannerSurface extends StatelessWidget {
  const QrScannerSurface({
    super.key,
    required this.active,
    required this.onDetected,
    this.onError,
  });

  final bool active;
  final ValueChanged<String> onDetected;
  final ValueChanged<String>? onError;

  @override
  Widget build(BuildContext context) => impl.buildQrScannerSurface(
    active: active,
    onDetected: onDetected,
    onError: onError,
  );
}
