import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import 'road_routes.dart';
import 'shipment_map.dart';
import 'shipment_models.dart';
import 'shipment_repository.dart';

String shipmentDate(DateTime date) {
  final local = date.toLocal();
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${pad(local.day)}/${pad(local.month)}/${local.year} · ${pad(local.hour)}:${pad(local.minute)}';
}

String shipmentEstimate(double? distance, int? seconds) {
  if (distance == null || seconds == null) {
    return 'Estimasi rute belum tersedia';
  }
  final minutes = (seconds / 60).ceil();
  final duration = minutes >= 60
      ? '${minutes ~/ 60} j ${minutes % 60} mnt'
      : '$minutes mnt';
  return '${distance.toStringAsFixed(1)} km · $duration';
}

class ShipmentForm extends ConsumerStatefulWidget {
  const ShipmentForm({super.key, this.shipment});
  final Shipment? shipment;
  @override
  ConsumerState<ShipmentForm> createState() => _ShipmentFormState();
}

class _ShipmentFormState extends ConsumerState<ShipmentForm> {
  late final Future<(List<ShipmentAllocation>, Map<String, String>)> _choices;
  late final _notes = TextEditingController(text: widget.shipment?.notes);
  late DateTime _departure =
      widget.shipment?.scheduled.toLocal() ??
      DateTime.now().add(const Duration(hours: 1));
  late ShipmentStop? _origin = widget.shipment?.origin;
  late ShipmentStop? _destination = widget.shipment?.destination;
  ShipmentAllocation? _allocation;
  RoadRoute? _route;
  String? _error, _routeError;
  var _routing = false;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    final repo = ref.read(shipmentRepositoryProvider);
    _choices = widget.shipment == null
        ? (repo.allocations(), repo.drivers()).wait
        : Future.value((
            const <ShipmentAllocation>[],
            const <String, String>{},
          ));
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pick(bool origin) async {
    final stop = await showModalBottomSheet<ShipmentStop>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _StopPicker(
        title: origin ? 'Tentukan titik asal' : 'Tentukan titik tujuan',
        initial: origin ? _origin : _destination,
        center: _origin?.point ?? defaultMapCenter,
      ),
    );
    if (!mounted || stop == null) return;
    setState(() {
      if (origin) {
        _origin = stop;
      } else {
        _destination = stop;
      }
      _route = null;
      _routing = false;
      _routeError = null;
    });
  }

  Future<void> _schedule() async {
    final today = DateTime.now();
    final first = DateTime(today.year - 1);
    final last = DateTime(today.year + 4);
    final day = await showDatePicker(
      context: context,
      initialDate: _departure.isBefore(first) || _departure.isAfter(last)
          ? today
          : _departure,
      firstDate: first,
      lastDate: last,
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departure),
    );
    if (!mounted || time == null) return;
    setState(
      () => _departure = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _preview() async {
    final origin = _origin, destination = _destination;
    if (origin == null || destination == null || _routing) return;
    setState(() {
      _routing = true;
      _routeError = null;
    });
    try {
      final route = await ref
          .read(roadRouteProvider)
          .route(origin.point, destination.point);
      if (mounted && origin == _origin && destination == _destination) {
        setState(() => _route = route);
      }
    } catch (_) {
      if (mounted && origin == _origin && destination == _destination) {
        setState(
          () => _routeError = 'Rute jalan tidak tersedia. Titik yang dipilih tetap tersimpan di formulir.',
        );
      }
    } finally {
      if (mounted && origin == _origin && destination == _destination) {
        setState(() => _routing = false);
      }
    }
  }

  Future<void> _save() async {
    final origin = _origin,
        destination = _destination,
        allocation = widget.shipment?.allocationId ?? _allocation?.id;
    if (allocation == null ||
        origin == null ||
        destination == null ||
        origin.point == destination.point) {
      setState(
        () => _error =
            'Pilih alokasi serta dua titik asal dan tujuan yang berbeda.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final old = widget.shipment;
    final unchanged =
        old?.origin.point == origin.point &&
        old?.destination.point == destination.point;
    final estimate =
        _route ??
        (unchanged && old?.distanceKm != null && old?.durationSeconds != null
            ? RoadRoute(const [], old!.distanceKm!, old.durationSeconds!)
            : null);
    try {
      final saved = await ref
          .read(shipmentRepositoryProvider)
          .save(
            id: old?.id,
            allocationId: allocation,
            origin: origin,
            destination: destination,
            scheduled: _departure,
            notes: _notes.text,
            estimate: estimate,
          );
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = shipmentError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .96,
    child: AbsorbPointer(
      absorbing: _saving,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          18,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          Text(
            widget.shipment == null
                ? 'Jadwalkan pengiriman'
                : 'Edit pengiriman',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          if (widget.shipment case final existing?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.local_shipping_outlined),
              title: Text('${existing.vehicle} · ${existing.plate}'),
              subtitle: Text(existing.driver),
            )
          else
            FutureBuilder(
              future: _choices,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(shipmentError(snapshot.error!));
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final (choices, drivers) = snapshot.data!;
                if (choices.isEmpty) {
                  return const Text(
                    'Belum ada alokasi terkonfirmasi dengan armada tersedia dan pengemudi aktif.',
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DropdownButtonFormField<ShipmentAllocation>(
                      initialValue: _allocation,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Alokasi terkonfirmasi',
                      ),
                      items: [
                        for (final item in choices)
                          DropdownMenuItem(
                            value: item,
                            child: Text(
                              '${item.code} · ${item.plate}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => _allocation = value),
                    ),
                    if (_allocation case final selected?)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.local_shipping_outlined),
                        title: Text(
                          '${selected.vehicle} · ${drivers[selected.driverId] ?? "Pengemudi ditugaskan"}',
                        ),
                        subtitle: Text(
                          physicalStatusLabel(selected.physicalStatus),
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 12),
          _stopTile('Asal', _origin, () => _pick(true)),
          _stopTile('Tujuan', _destination, () => _pick(false)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_outlined),
            title: const Text('Jadwal berangkat'),
            subtitle: Text(shipmentDate(_departure)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _schedule,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Catatan pengiriman'),
          ),
          if (_origin != null && _destination != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _routing ? null : _preview,
                icon: const Icon(Icons.route_outlined),
                label: Text(
                  _routeError == null
                      ? 'Pratinjau rute jalan'
                      : 'Coba rute lagi',
                ),
              ),
            ),
            if (_routing) const LinearProgressIndicator(),
            if (_routeError case final error?) Text(error),
            if (_route != null || _routeError != null)
              SizedBox(
                height: 280,
                child: ShipmentMap(
                  origin: _origin?.point,
                  destination: _destination?.point,
                  route: _route,
                ),
              ),
            if (_route case final route?)
              Text(shipmentEstimate(route.kilometers, route.durationSeconds)),
            const Text(
              'Estimasi memakai profil mobil. Periksa batas tinggi, berat, dan akses truk secara terpisah.',
            ),
          ],
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                error,
                style: const TextStyle(color: FleetColors.redDark),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Menyimpan…' : 'Simpan pengiriman'),
          ),
        ],
      ),
    ),
  );

  Widget _stopTile(String label, ShipmentStop? stop, VoidCallback onTap) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          label == 'Asal' ? Icons.trip_origin : Icons.flag_outlined,
        ),
        title: Text(stop?.name ?? 'Pilih $label'),
        subtitle: stop == null ? null : Text(stop.address),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
}

class _StopPicker extends StatefulWidget {
  const _StopPicker({
    required this.title,
    required this.initial,
    required this.center,
  });
  final String title;
  final ShipmentStop? initial;
  final LatLng center;
  @override
  State<_StopPicker> createState() => _StopPickerState();
}

class _StopPickerState extends State<_StopPicker> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _address = TextEditingController(text: widget.initial?.address);
  late final _lat = TextEditingController(
    text: widget.initial?.point.latitude.toStringAsFixed(6),
  );
  late final _lon = TextEditingController(
    text: widget.initial?.point.longitude.toStringAsFixed(6),
  );
  late LatLng? _chosen = widget.initial?.point;
  var _locating = false;
  String? _error;
  LatLng? _parse() {
    final lat = double.tryParse(_lat.text.trim().replaceAll(',', '.'));
    final lon = double.tryParse(_lon.text.trim().replaceAll(',', '.'));
    return lat != null && lon != null && ShipmentStop.valid(lat, lon)
        ? LatLng(lat, lon)
        : null;
  }

  void _select(LatLng point) {
    _lat.text = point.latitude.toStringAsFixed(6);
    _lon.text = point.longitude.toStringAsFixed(6);
    setState(() => _chosen = point);
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      final point = await chooseCurrentPosition();
      if (mounted) _select(point);
    } on LocationAccess catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Lokasi belum tersedia. Periksa izin dan GPS.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _address, _lat, _lon]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    heightFactor: .97,
    child: ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        SizedBox(
          height: 300,
          child: ShipmentMap(
            origin: _chosen,
            caption: 'Ketuk peta untuk memilih titik',
            pick: _select,
            center: widget.center,
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _locating ? null : _locate,
            icon: const Icon(Icons.my_location),
            label: Text(
              _locating
                  ? 'Mencari lokasi…'
                  : 'Pakai lokasi saya untuk titik ini',
            ),
          ),
        ),
        TextField(
          controller: _name,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Nama lokasi'),
        ),
        TextField(
          controller: _address,
          maxLength: 300,
          decoration: const InputDecoration(labelText: 'Alamat atau petunjuk'),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _lat,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                onChanged: (_) => setState(() => _chosen = _parse()),
                decoration: const InputDecoration(labelText: 'Lintang'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _lon,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                onChanged: (_) => setState(() => _chosen = _parse()),
                decoration: const InputDecoration(labelText: 'Bujur'),
              ),
            ),
          ],
        ),
        if (_error case final error?)
          Text(error, style: const TextStyle(color: FleetColors.redDark)),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () {
            final point = _parse();
            if (point == null || _name.text.trim().isEmpty) {
              setState(
                () => _error = 'Isi nama lokasi dan koordinat yang valid.',
              );
              return;
            }
            Navigator.pop(
              context,
              ShipmentStop(_name.text.trim(), _address.text.trim(), point),
            );
          },
          child: const Text('Gunakan titik ini'),
        ),
      ],
    ),
  );
}
