import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ViewerSurface extends StatefulWidget {
  const ViewerSurface({super.key, required this.commands});

  final ValueNotifier<Map<String, Object?>?> commands;

  @override
  State<ViewerSurface> createState() => _ViewerSurfaceState();
}

class _ViewerSurfaceState extends State<ViewerSurface> {
  static const _asset = 'visualization/bundle/index.html';
  WebViewController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform != TargetPlatform.android) return;
    widget.commands.addListener(_send);
    _setup();
  }

  Future<void> _setup() async {
    try {
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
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
            if (widget.commands.value?['type'] == 'camera') _send();
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _failed = true);
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => _controller = controller);
      await controller.loadFlutterAsset(_asset);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _send() async {
    final command = widget.commands.value;
    if (!_ready || command == null) return;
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
    widget.commands.removeListener(_send);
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
