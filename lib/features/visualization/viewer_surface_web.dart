import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../allocation/domain/allocation_viewer_contract.dart';
import 'viewer_bridge.dart';

class ViewerSurface extends StatefulWidget {
  const ViewerSurface({super.key, required this.bus, this.onEvent});

  final ViewerCommandBus bus;
  final ValueChanged<Map<String, Object?>>? onEvent;

  @override
  State<ViewerSurface> createState() => _ViewerSurfaceState();
}

class _ViewerSurfaceState extends State<ViewerSurface> {
  web.HTMLIFrameElement? _frame;
  StreamSubscription<web.MessageEvent>? _messageSub;
  StreamSubscription<web.Event>? _loadSub;

  @override
  void initState() {
    super.initState();
    widget.bus.attach(_post);
    _messageSub = web.window.onMessage.listen(_onMessage);
  }

  void _post(Map<String, Object?> command) {
    final targetOrigin = web.window.location.origin;
    _frame?.contentWindow?.postMessage(command.jsify(), targetOrigin.toJS);
  }

  void _onMessage(web.MessageEvent event) {
    final frameWindow = _frame?.contentWindow;
    final source = event.source;
    if (frameWindow == null ||
        source == null ||
        !source.strictEquals(frameWindow).toDart ||
        event.origin != web.window.location.origin) {
      return;
    }

    final raw = event.data;
    if (raw == null || !raw.isA<JSString>()) return;
    final serialized = (raw as JSString).toDart;
    if (serialized.length > 16384) return;
    final Map<String, Object?> message;
    try {
      final decoded = jsonDecode(serialized);
      if (decoded is! Map<String, dynamic>) return;
      message = decoded;
    } on FormatException {
      return;
    }
    if (!_validViewerEvent(message)) return;
    final type = message['type'];
    if (type == 'viewerReady') {
      widget.bus.markReady();
    } else if (!widget.bus.isReady && type != 'viewerError') {
      return;
    } else if (type == 'requestModelBinary') {
      final modelKey = message['modelKey'];
      if (modelKey is String) {
        unawaited(_sendBinary(modelKey));
      }
      return;
    }
    if (mounted) widget.onEvent?.call(message);
  }

  Future<void> _sendBinary(String modelKey) async {
    try {
      final base64 = await ViewerAssetCache.instance.loadBase64(modelKey);
      if (!mounted) return;
      _post({
        'version': 2,
        'type': 'loadModelBinary',
        'modelKey': modelKey,
        'base64': base64,
      });
    } catch (error) {
      if (!mounted) return;
      widget.onEvent?.call({
        'type': 'viewerError',
        'code': 'ASSET_LOAD_FAILED',
        'message': 'Gagal membaca aset $modelKey: $error',
      });
    }
  }

  @override
  void dispose() {
    _post({'version': 2, 'type': 'dispose'});
    _loadSub?.cancel();
    _messageSub?.cancel();
    widget.bus.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      _frame = element as web.HTMLIFrameElement
        ..title = 'Visualisasi alokasi 3D FleetLoad'
        ..src = 'assets/visualization/bundle/index.html';
      _frame!
        // Same-origin bundle guarded by strict CSP in index.html.
        // Avoids Chromium's opaque-origin OOPIF bug that shrinks viewport by 1/DPR.
        ..setAttribute('sandbox', 'allow-scripts allow-same-origin')
        ..style.border = '0'
        ..style.display = 'block'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.borderRadius = '0 0 20px 20px';
      _loadSub?.cancel();
      _loadSub = _frame!.onLoad.listen((_) {
        if (mounted && !widget.bus.isReady) {
          _post({'version': 2, 'type': 'ping'});
        }
      });
    },
  );
}

bool _validViewerEvent(Map<String, Object?> message) {
  if (message['source'] != 'fleetload-viewer' || message['version'] != 2) {
    return false;
  }
  return switch (message['type']) {
    'viewerReady' =>
      message['protocolVersion'] == 2 && message['supportsWebGL'] == true,
    'requestModelBinary' =>
      message['modelKey'] == kUnitCargoBoxModelPath ||
          kVehicleModelManifest.values.any(
            (model) => model.modelPath == message['modelKey'],
          ),
    'modelLoaded' =>
      kVehicleModelManifest.containsKey(message['vehicleType']) &&
          message['cargoCount'] is num,
    'viewerWarning' || 'viewerError' => message['message'] is String,
    'playbackState' =>
      message['mode'] is String &&
          message['status'] is String &&
          message['currentStep'] is num &&
          message['totalSteps'] is num &&
          message['speed'] is num,
    'cargoSelected' =>
      message['placementId'] == null || message['placementId'] is String,
    _ => false,
  };
}
