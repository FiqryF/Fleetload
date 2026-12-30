import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ordered command bus bridging Flutter widgets and the embedded Three.js viewer.
///
/// Supports queueing commands before `viewerReady` arrives so initial
/// `loadAllocation` / `setCamera` messages are never dropped.
class ViewerCommandBus extends ChangeNotifier {
  final Queue<Map<String, Object?>> _pending = Queue<Map<String, Object?>>();
  void Function(Map<String, Object?> command)? _sink;
  bool _ready = false;

  bool get isReady => _ready;
  List<Map<String, Object?>> get sentHistory => List.unmodifiable(_history);
  final List<Map<String, Object?>> _history = [];

  void attach(void Function(Map<String, Object?> command) sink) {
    _sink = sink;
    if (_ready) _flush();
  }

  void markReady() {
    _ready = true;
    _flush();
  }

  void detach() {
    _sink = null;
    _ready = false;
  }

  void send(Map<String, Object?> command) {
    _history.add(command);
    if (_history.length > 60) _history.removeAt(0);
    if (_ready && _sink != null) {
      _sink!(command);
    } else {
      _pending.addLast(command);
    }
  }

  void _flush() {
    final sink = _sink;
    if (sink == null) return;
    while (_pending.isNotEmpty) {
      sink(_pending.removeFirst());
    }
  }

  @override
  void dispose() {
    _pending.clear();
    _sink = null;
    _ready = false;
    super.dispose();
  }
}

/// Lazily loads bundled GLB binaries from Flutter assets and caches base64
/// representations in memory so vehicle switches avoid repeated disk reads.
class ViewerAssetCache {
  ViewerAssetCache._();
  static final instance = ViewerAssetCache._();

  final Map<String, String> _base64Cache = {};

  bool has(String assetPath) => _base64Cache.containsKey(assetPath);

  Future<String> loadBase64(String assetPath) async {
    final cached = _base64Cache[assetPath];
    if (cached != null) return cached;
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final encoded = base64Encode(bytes);
    _base64Cache[assetPath] = encoded;
    return encoded;
  }

  void clear() => _base64Cache.clear();
}
