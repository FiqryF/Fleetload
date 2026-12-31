import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/presentation/auth_controller.dart';
import 'shipment_map.dart';
import 'shipment_models.dart';
import 'shipment_repository.dart';

bool shouldSendFix(
  Position fix,
  Position? previous,
  DateTime now,
  DateTime? sentAt,
) {
  if (!ShipmentStop.valid(fix.latitude, fix.longitude) ||
      !fix.accuracy.isFinite ||
      fix.accuracy < 0 ||
      fix.accuracy > 100 ||
      now.difference(fix.timestamp).abs() > const Duration(seconds: 45)) {
    return false;
  }
  if (previous == null || sentAt == null) return true;
  final elapsed = now.difference(sentAt);
  if (elapsed < const Duration(seconds: 12) ||
      !fix.timestamp.isAfter(previous.timestamp)) {
    return false;
  }
  final moved = Geolocator.distanceBetween(
    previous.latitude,
    previous.longitude,
    fix.latitude,
    fix.longitude,
  );
  return moved >= 20 || (moved >= 3 && elapsed >= const Duration(seconds: 60));
}

class DriverTracking extends ConsumerStatefulWidget {
  const DriverTracking({
    super.key,
    required this.shipment,
    required this.accountId,
  });
  final Shipment shipment;
  final String accountId;

  @override
  ConsumerState<DriverTracking> createState() => _DriverTrackingState();
}

class _DriverTrackingState extends ConsumerState<DriverTracking>
    with WidgetsBindingObserver {
  StreamSubscription<Position>? _subscription;
  var _generation = 0;
  var _starting = false;
  var _sending = false;
  Position? _previous;
  DateTime? _lastSent;
  String _message =
      'Bagikan lokasi GPS selama perjalanan. Pembaruan berhenti saat halaman atau aplikasi menjadi tidak aktif.';

  bool get _eligible =>
      widget.shipment.status == ShipmentStatus.transit &&
      widget.shipment.driverId == widget.accountId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(DriverTracking oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_eligible ||
        oldWidget.shipment.id != widget.shipment.id ||
        oldWidget.accountId != widget.accountId) {
      _stop('Pengiriman tidak lagi aktif.', notify: false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed &&
        (_subscription != null ||
            (_starting && state != AppLifecycleState.inactive))) {
      _stop(
        'Pelacakan dijeda saat aplikasi tidak aktif. Bagikan kembali saat siap.',
      );
    }
  }

  void _stop(String message, {bool notify = true}) {
    _generation++;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _starting = false;
    _sending = false;
    _previous = null;
    _lastSent = null;
    _message = message;
    if (notify && mounted) setState(() {});
  }

  Future<void> _start() async {
    final generation = ++_generation;
    setState(() {
      _starting = true;
      _message = 'Memeriksa izin dan penugasan GPS…';
    });
    try {
      final shipment = await ref
          .read(shipmentRepositoryProvider)
          .detail(widget.shipment.id);
      if (!mounted || generation != _generation) return;
      if (shipment.shipment.status != ShipmentStatus.transit ||
          shipment.shipment.driverId != widget.accountId) {
        _stop('Penugasan perjalanan tidak lagi aktif.');
        return;
      }
      await requestForegroundLocation();
      if (!mounted || generation != _generation) return;
      final settings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: kIsWeb ? 0 : 8,
      );
      _subscription = Geolocator.getPositionStream(locationSettings: settings)
          .listen(
            (fix) => _send(fix, generation),
            onError: (Object error) => _stop(
              'GPS tidak tersedia. Periksa izin atau layanan lokasi, lalu coba lagi.',
            ),
            onDone: () =>
                _stop('Pembaruan GPS berhenti. Bagikan kembali saat siap.'),
          );
      setState(() {
        _starting = false;
        _message = 'Menunggu posisi GPS dengan akurasi yang cukup.';
      });
    } on LocationAccess catch (error) {
      if (mounted && generation == _generation) _stop(error.message);
    } catch (error) {
      if (mounted && generation == _generation) _stop(shipmentError(error));
    }
  }

  Future<void> _send(Position fix, int generation) async {
    if (!mounted || !_eligible || generation != _generation || _sending) return;
    final auth = ref.read(authControllerProvider).profile;
    if (auth?.id != widget.accountId || auth?.isActive != true) {
      _stop('Sesi berakhir. Pelacakan dihentikan.');
      return;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        ModalRoute.isCurrentOf(context) == false) {
      _stop('Halaman tidak aktif. Bagikan kembali saat siap.');
      return;
    }
    final now = DateTime.now();
    if (_lastSent case final last?
        when now.difference(last) < const Duration(seconds: 12)) {
      return;
    }
    if (!shouldSendFix(fix, _previous, now, _lastSent)) {
      if (fix.accuracy > 100 || !fix.accuracy.isFinite) {
        setState(() => _message = 'Akurasi GPS rendah. Posisi belum dikirim.');
      }
      return;
    }
    _sending = true;
    try {
      final location = await ref
          .read(shipmentRepositoryProvider)
          .submit(widget.shipment.id, fix);
      if (!mounted || generation != _generation) return;
      _previous = fix;
      _lastSent = DateTime.now();
      setState(
        () => _message =
            'Lokasi diterima server. Akurasi ±${location.accuracy.round()} m.',
      );
    } on PostgrestException catch (error) {
      if (!mounted || generation != _generation) return;
      if (error.code == '42501' || error.code == '23514') {
        _stop(shipmentError(error));
      } else {
        setState(() => _message = shipmentError(error));
        _lastSent = DateTime.now();
      }
    } catch (_) {
      if (!mounted || generation != _generation) return;
      _lastSent = DateTime.now();
      setState(
        () => _message = 'Jaringan terputus. Lokasi ini belum diterima server.',
      );
    } finally {
      if (generation == _generation) _sending = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop('', notify: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (_, controller) {
      if (controller.profile?.id != widget.accountId &&
          (_subscription != null || _starting)) {
        _stop('Sesi berakhir. Pelacakan dihentikan.');
      }
    });
    if (!_eligible) return const SizedBox.shrink();
    if ((_subscription != null || _starting) &&
        ModalRoute.isCurrentOf(context) == false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) == false) {
          _stop('Halaman tidak aktif. Bagikan kembali saat siap.');
        }
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_message),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _starting
              ? null
              : _subscription != null
              ? () => _stop('Berbagi lokasi dihentikan.')
              : _start,
          icon: Icon(
            _subscription != null
                ? Icons.location_off_outlined
                : Icons.my_location,
          ),
          label: Text(
            _subscription != null ? 'Hentikan berbagi' : 'Bagikan lokasi GPS',
          ),
        ),
      ],
    );
  }
}
