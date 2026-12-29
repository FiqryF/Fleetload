import 'dart:js_interop';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

class ViewerSurface extends StatefulWidget {
  const ViewerSurface({super.key, required this.commands});

  final ValueNotifier<Map<String, Object?>?> commands;

  @override
  State<ViewerSurface> createState() => _ViewerSurfaceState();
}

class _ViewerSurfaceState extends State<ViewerSurface> {
  web.HTMLIFrameElement? _frame;

  @override
  void initState() {
    super.initState();
    widget.commands.addListener(_send);
  }

  void _send() {
    final command = widget.commands.value;
    if (command != null) {
      _frame?.contentWindow?.postMessage(command.jsify(), '*'.toJS);
    }
  }

  @override
  void dispose() {
    widget.commands.removeListener(_send);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      _frame = element as web.HTMLIFrameElement
        ..title = 'Pratinjau muatan 3D'
        ..src = 'assets/visualization/bundle/index.html';
      _frame!
        ..setAttribute('sandbox', 'allow-scripts')
        ..style.border = '0';
      _frame!.onLoad.listen((_) {
        if (mounted && widget.commands.value?['type'] == 'camera') _send();
      });
    },
  );
}
