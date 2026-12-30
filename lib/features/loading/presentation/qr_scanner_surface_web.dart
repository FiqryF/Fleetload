import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../../../app/theme/fleet_theme.dart';

Widget buildQrScannerSurface({
  required bool active,
  required ValueChanged<String> onDetected,
  ValueChanged<String>? onError,
}) => _WebQrScannerSurface(
  active: active,
  onDetected: onDetected,
  onError: onError,
);

@JS('FleetLoadQrDetector')
extension type _BarcodeDetector._(JSObject _) implements JSObject {
  external factory _BarcodeDetector(_BarcodeDetectorOptions options);
  external JSPromise<JSArray<_DetectedBarcode>> detect(
    web.HTMLVideoElement src,
  );
}

@JS()
@anonymous
extension type _BarcodeDetectorOptions._(JSObject _) implements JSObject {
  external factory _BarcodeDetectorOptions({JSArray<JSString> formats});
}

@JS()
@anonymous
extension type _DetectedBarcode._(JSObject _) implements JSObject {
  external String get rawValue;
}

class _WebQrScannerSurface extends StatefulWidget {
  const _WebQrScannerSurface({
    required this.active,
    required this.onDetected,
    this.onError,
  });

  final bool active;
  final ValueChanged<String> onDetected;
  final ValueChanged<String>? onError;

  @override
  State<_WebQrScannerSurface> createState() => _WebQrScannerSurfaceState();
}

class _WebQrScannerSurfaceState extends State<_WebQrScannerSurface> {
  static int _seq = 0;

  late final String _viewType;
  late final web.HTMLVideoElement _video;
  web.MediaStream? _stream;
  _BarcodeDetector? _detector;
  Timer? _pollTimer;
  String? _statusMessage;
  bool _detecting = false;
  int _generation = 0;
  String? _lastCode;
  DateTime? _lastCodeAt;

  @override
  void initState() {
    super.initState();
    _viewType = 'fleetload-qr-camera-${++_seq}';
    _video = web.HTMLVideoElement()
      ..autoplay = true
      ..muted = true
      ..setAttribute('playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.backgroundColor = '#1C1C1C';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => _video,
    );

    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _start());
    }
  }

  @override
  void didUpdateWidget(covariant _WebQrScannerSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _start();
    } else if (!widget.active && oldWidget.active) {
      _stop();
    }
  }

  bool _supportsBarcodeDetector() {
    try {
      return globalContext.has('FleetLoadQrDetector');
    } catch (_) {
      return false;
    }
  }

  Future<void> _start() async {
    _stop();
    final generation = _generation;
    if (!_supportsBarcodeDetector()) {
      const msg =
          'Browser ini belum mendukung BarcodeDetector untuk pindai QR langsung. Gunakan input kode manual atau pemindai USB/Bluetooth.';
      if (mounted) setState(() => _statusMessage = msg);
      widget.onError?.call(msg);
      return;
    }

    try {
      final constraints = web.MediaStreamConstraints(
        audio: false.toJS,
        video: {'facingMode': 'environment'}.jsify()!,
      );
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(constraints)
          .toDart;
      if (!mounted || !widget.active || generation != _generation) {
        _stopStream(stream);
        return;
      }
      _stream = stream;
      _video.srcObject = stream;
      await _video.play().toDart;

      if (generation != _generation || !mounted) return;
      _detector = _BarcodeDetector(
        _BarcodeDetectorOptions(formats: ['qr_code'.toJS].toJS),
      );
      if (mounted) setState(() => _statusMessage = null);

      _pollTimer = Timer.periodic(
        const Duration(milliseconds: 350),
        (_) => _tick(),
      );
    } catch (_) {
      if (!mounted || generation != _generation) return;
      _stop();
      const msg =
          'Izin kamera ditolak atau kamera tidak tersedia. Gunakan input kode QR manual di bawah.';
      if (mounted) setState(() => _statusMessage = msg);
      widget.onError?.call(msg);
    }
  }

  Future<void> _tick() async {
    final detector = _detector;
    if (detector == null || _detecting || !mounted || !widget.active) return;
    if (_video.readyState < 2) return;
    _detecting = true;
    try {
      final hits = (await detector.detect(_video).toDart).toDart;
      if (!mounted || !widget.active || _detector != detector) return;
      if (hits.isNotEmpty) {
        final raw = hits.first.rawValue.trim();
        if (raw.isNotEmpty) {
          final now = DateTime.now();
          final isCooldown =
              _lastCode == raw &&
              _lastCodeAt != null &&
              now.difference(_lastCodeAt!).inMilliseconds < 1500;
          if (!isCooldown) {
            _lastCode = raw;
            _lastCodeAt = now;
            widget.onDetected(raw);
          }
        }
      }
    } catch (_) {
      // Transient frame errors are safe to ignore while scanning.
    } finally {
      _detecting = false;
    }
  }

  void _stopStream(web.MediaStream? stream) {
    if (stream == null) return;
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  void _stop() {
    _generation++;
    _pollTimer?.cancel();
    _pollTimer = null;
    _detector = null;
    _stopStream(_stream);
    _stream = null;
    _video.srcObject = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();
    if (_statusMessage != null) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          color: FleetColors.ink,
          borderRadius: FleetRadius.panel,
        ),
        child: Padding(
          padding: const EdgeInsets.all(FleetSpace.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.videocam_off_outlined, color: FleetColors.warm),
              const SizedBox(width: FleetSpace.md),
              Expanded(
                child: Text(
                  _statusMessage!,
                  style: const TextStyle(color: FleetColors.warm, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: FleetRadius.panel,
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            HtmlElementView(viewType: _viewType),
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(
                    border: Border.all(color: FleetColors.red, width: 3),
                    borderRadius: FleetRadius.control,
                  ),
                ),
              ),
            ),
            const Positioned(
              bottom: 10,
              left: 12,
              right: 12,
              child: Text(
                'Arahkan kode QR ke dalam bingkai merah',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
