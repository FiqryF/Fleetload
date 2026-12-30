import 'dart:async';
import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import 'viewer_bridge.dart';

class ViewerSurface extends StatefulWidget {
  const ViewerSurface({
    super.key,
    required this.bus,
    this.onEvent,
  });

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
    _frame?.contentWindow?.postMessage(command.jsify(), '*'.toJS);
  }

  void _onMessage(web.MessageEvent event) {
    final frameWindow = _frame?.contentWindow;
    if (frameWindow == null) return;
    final raw = event.data.dartify();
    if (raw is! Map) return;
    final message = Map<String, Object?>.from(
      raw.map((k, v) => MapEntry(k.toString(), v)),
    );
    // Validate viewer source signature (works cleanly with sandboxed opaque-origin iframes).
    if (message['source'] != 'fleetload-viewer') return;
    final type = message['type'];
    if (type == 'viewerReady') {
      widget.bus.markReady();
    } else if (type == 'requestModelBinary') {
      final modelKey = message['modelKey'];
      if (modelKey is String && modelKey.startsWith('assets/models/')) {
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
        ..setAttribute('sandbox', 'allow-scripts')
        ..style.border = '0'
        ..style.width = '100%'
        ..style.height = '100%';
      _loadSub?.cancel();
      _loadSub = _frame!.onLoad.listen((_) {
        if (mounted && !widget.bus.isReady) {
          _post({'version': 2, 'type': 'ping'});
        }
      });
    },
  );
}
