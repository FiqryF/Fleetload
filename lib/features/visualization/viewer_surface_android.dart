import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
  static const _asset = 'visualization/bundle/index.html';
  static const _chunkSize = 256 * 1024; // 256 KB base64 chunks for safe IPC.

  WebViewController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform != TargetPlatform.android) return;
    widget.bus.attach(_send);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_setup());
    });
  }

  Future<void> _setup() async {
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel(
        'FleetLoadBridge',
        onMessageReceived: (jsMessage) => _onBridgeMessage(jsMessage.message),
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            return uri?.scheme == 'file' &&
                    uri!.path.endsWith('/flutter_assets/$_asset')
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            if (!mounted) return;
            _ready = true;
            widget.bus.markReady();
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _failed = true);
              widget.onEvent?.call({
                'type': 'viewerError',
                'code': 'WEBVIEW_ERROR',
                'message': error.description,
              });
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => _controller = controller);
      await controller.loadFlutterAsset(_asset);
    } catch (error) {
      if (!mounted) return;
      setState(() => _failed = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.onEvent?.call({
            'type': 'viewerError',
            'code': 'WEBVIEW_INIT_FAILED',
            'message': 'Penampil 3D Android gagal diinisialisasi.',
          });
        }
      });
    }
  }

  void _onBridgeMessage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final message = Map<String, Object?>.from(
        decoded.map((k, v) => MapEntry(k.toString(), v)),
      );
      final type = message['type'];
      if (type == 'viewerReady') {
        _ready = true;
        widget.bus.markReady();
      } else if (type == 'requestModelBinary') {
        final modelKey = message['modelKey'];
        if (modelKey is String && modelKey.startsWith('assets/models/')) {
          unawaited(_sendChunkedBinary(modelKey));
        }
        return;
      }
      if (mounted) widget.onEvent?.call(message);
    } catch (_) {
      // Ignore malformed bridge messages.
    }
  }

  Future<void> _sendChunkedBinary(String modelKey) async {
    try {
      final base64 = await ViewerAssetCache.instance.loadBase64(modelKey);
      if (!mounted || !_ready) return;
      final totalChunks = (base64.length / _chunkSize).ceil();
      for (var i = 0; i < totalChunks; i++) {
        final start = i * _chunkSize;
        final end = start + _chunkSize > base64.length
            ? base64.length
            : start + _chunkSize;
        final chunk = base64.substring(start, end);
        await _send({
          'version': 2,
          'type': 'loadModelChunk',
          'modelKey': modelKey,
          'index': i,
          'total': totalChunks,
          'chunk': chunk,
        });
      }
      await _send({
        'version': 2,
        'type': 'commitModelChunks',
        'modelKey': modelKey,
        'total': totalChunks,
      });
    } catch (error) {
      if (!mounted) return;
      widget.onEvent?.call({
        'type': 'viewerError',
        'code': 'ASSET_LOAD_FAILED',
        'message': 'Gagal memuat aset $modelKey: $error',
      });
    }
  }

  Future<void> _send(Map<String, Object?> command) async {
    if (!_ready || _controller == null) return;
    try {
      await _controller?.runJavaScript(
        'window.fleetLoadApply?.(${jsonEncode(command)});',
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    if (_ready) {
      unawaited(
        _controller?.runJavaScript(
          'window.fleetLoadApply?.({"version":2,"type":"dispose"});',
        ),
      );
    }
    widget.bus.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return const Center(child: Text('Penampil tersedia di Web dan Android.'));
    }
    if (_failed) return const Center(child: Text('Penampil 3D gagal dimuat.'));
    if (_controller case final controller?) {
      return WebViewWidget(
        controller: controller,
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}
