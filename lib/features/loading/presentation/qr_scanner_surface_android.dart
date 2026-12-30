import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../app/theme/fleet_theme.dart';

Widget buildQrScannerSurface({
  required bool active,
  required ValueChanged<String> onDetected,
  ValueChanged<String>? onError,
}) {
  if (!active) return const SizedBox.shrink();
  if (defaultTargetPlatform != TargetPlatform.android) {
    return const Text(
      'Gunakan kolom kode untuk verifikasi pada perangkat ini.',
    );
  }
  return _AndroidQrScanner(onDetected: onDetected);
}

class _AndroidQrScanner extends StatefulWidget {
  const _AndroidQrScanner({required this.onDetected});

  final ValueChanged<String> onDetected;

  @override
  State<_AndroidQrScanner> createState() => _AndroidQrScannerState();
}

class _AndroidQrScannerState extends State<_AndroidQrScanner> {
  final _camera = MobileScannerController(
    formats: [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  @override
  void dispose() {
    unawaited(_camera.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 230,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final area = Rect.fromCenter(
              center: constraints.biggest.center(Offset.zero),
              width: constraints.maxWidth * .68,
              height: 155,
            );
            return ClipRRect(
              borderRadius: FleetRadius.panel,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _camera,
                    scanWindow: area,
                    placeholderBuilder: (_) =>
                        const Center(child: CircularProgressIndicator()),
                    errorBuilder: (_, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          error.errorCode ==
                                  MobileScannerErrorCode.permissionDenied
                              ? 'Izin kamera ditolak. Aktifkan izin lewat pengaturan atau masukkan kode.'
                              : 'Kamera belum tersedia. Masukkan kode secara manual.',
                        ),
                      ),
                    ),
                    onDetect: (capture) {
                      final code = capture.barcodes
                          .map((barcode) => barcode.rawValue)
                          .whereType<String>()
                          .firstOrNull;
                      if (code != null) widget.onDetected(code);
                    },
                  ),
                  Positioned.fromRect(
                    rect: area,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 2),
                          borderRadius: FleetRadius.control,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
      ValueListenableBuilder<MobileScannerState>(
        valueListenable: _camera,
        builder: (context, state, _) => Wrap(
          children: [
            if (state.isRunning && (state.availableCameras ?? 0) > 1)
              IconButton(
                tooltip: 'Ganti kamera',
                onPressed: _camera.switchCamera,
                icon: const Icon(Icons.cameraswitch_outlined),
              ),
            if (state.isRunning && state.torchState != TorchState.unavailable)
              IconButton(
                tooltip: 'Lampu kamera',
                onPressed: _camera.toggleTorch,
                icon: Icon(
                  state.torchState == TorchState.on
                      ? Icons.flash_on
                      : Icons.flash_off,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
