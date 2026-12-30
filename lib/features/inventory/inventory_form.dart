import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/ui.dart';
import 'inventory_data.dart';

class InventoryForm extends ConsumerStatefulWidget {
  const InventoryForm({super.key, required this.scope, this.record});
  final CatalogScope scope;
  final InventoryRecord? record;

  @override
  ConsumerState<InventoryForm> createState() => _InventoryFormState();
}

class _InventoryFormState extends ConsumerState<InventoryForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  late String _category;
  late String _status;
  String? _driver;
  late bool _fragile;
  late bool _stackable;
  late bool _rotation;
  bool _busy = false;
  String? _error;

  InventoryKind get kind => widget.scope.kind;
  String get _length => kind.isFleet ? 'cargo_length_cm' : 'length_cm';
  String get _width => kind.isFleet ? 'cargo_width_cm' : 'width_cm';
  String get _height => kind.isFleet ? 'cargo_height_cm' : 'height_cm';

  @override
  void initState() {
    super.initState();
    final row = widget.record;
    _fields = {
      for (final key in [
        kind.codeColumn,
        kind.nameColumn,
        _length,
        _width,
        _height,
        if (kind.isFleet) ...[
          'license_plate',
          'max_payload_kg',
        ] else ...[
          'description',
          'weight_kg',
          'quantity',
          'destination',
        ],
      ])
        key: TextEditingController(
          text: row?.values[key]?.toString() ?? (key == 'quantity' ? '1' : ''),
        ),
    };
    _category = row?.category ?? kind.categories.keys.first;
    _status = row?.status ?? 'available';
    _driver = row?.driverId;
    _fragile = row?.flag('is_fragile') ?? false;
    _stackable = row?.flag('is_stackable') ?? true;
    _rotation = row?.flag('allow_rotation') ?? true;
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _text(String key) => _fields[key]!.text.trim();
  num? _number(String key) => num.tryParse(_text(key).replaceAll(',', '.'));

  Widget _field(
    String key,
    String label, {
    int? maxLength,
    num? max,
    bool optional = false,
    bool integer = false,
    RegExp? pattern,
    bool multiline = false,
  }) => TextFormField(
    controller: _fields[key],
    enabled: !_busy,
    minLines: multiline ? 2 : 1,
    maxLines: multiline ? 4 : 1,
    keyboardType: max == null
        ? null
        : TextInputType.numberWithOptions(decimal: !integer),
    decoration: InputDecoration(labelText: label),
    onChanged: max == null ? null : (_) => setState(() {}),
    validator: (_) {
      final value = _text(key);
      if (optional && value.isEmpty) return null;
      if (value.isEmpty) return 'Wajib diisi';
      if (maxLength != null && value.length > maxLength) {
        return 'Maks. $maxLength karakter';
      }
      if (pattern != null &&
          !pattern.hasMatch(
            value.toUpperCase().replaceAll(RegExp(r'\s+'), ' '),
          )) {
        return 'Format tidak valid';
      }
      if (max != null) {
        final parsed = _number(key);
        final format = integer
            ? RegExp(r'^\d+$')
            : RegExp(r'^\d+(?:[.,]\d{1,2})?$');
        if (!format.hasMatch(value) ||
            parsed == null ||
            !parsed.isFinite ||
            parsed < (integer ? 1 : .01) ||
            parsed > max) {
          return 'Isi nilai valid hingga $max';
        }
      }
      return null;
    },
  );

  Widget _grid(List<Widget> fields) {
    final columns = MediaQuery.sizeOf(context).width >= 640 ? 2 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FleetSpace.md,
      children: [
        for (var index = 0; index < fields.length; index += columns)
          if (columns == 1)
            fields[index]
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: FleetSpace.md,
              children: [
                Expanded(child: fields[index]),
                Expanded(
                  child: index + 1 < fields.length
                      ? fields[index + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
      ],
    );
  }

  Map<String, String> get _allowedStatuses {
    final initial = widget.record?.status;
    final canUse = widget.record?.active != false;
    return {
      for (final entry in fleetStatuses.entries)
        if (entry.key == 'available' ||
            (entry.key == 'maintenance' && initial != 'in_use') ||
            (entry.key == 'in_use' && canUse && initial != 'maintenance'))
          entry.key: entry.value,
    };
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (kind.isFleet && _status == 'in_use' && _driver == null) {
      setState(
        () => _error = 'Pilih pengemudi untuk kendaraan yang sedang dipakai.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final fields = <String, Object?>{
      kind.codeColumn: _text(kind.codeColumn).toUpperCase(),
      kind.nameColumn: _text(kind.nameColumn),
      kind.categoryColumn: _category,
      _length: _number(_length),
      _width: _number(_width),
      _height: _number(_height),
      if (kind.isFleet) ...{
        'license_plate': _text('license_plate')
            .toUpperCase()
            .replaceAll(RegExp(r'\s+'), ' '),
        'max_payload_kg': _number('max_payload_kg'),
        'assigned_driver_id': _driver,
        'status': _status,
      } else ...{
        'description': _text('description'),
        'weight_kg': _number('weight_kg'),
        'quantity': _number('quantity')!.toInt(),
        'destination': _text('destination'),
        'is_fragile': _fragile,
        'is_stackable': _stackable,
        'allow_rotation': _rotation,
      },
    };
    try {
      final repository = ref.read(inventoryRepositoryProvider);
      final row = widget.record;
      if (row == null) {
        await repository.insert(kind, fields);
      } else {
        await repository.update(kind, row.id, fields);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = inventoryError(error);
          _busy = false;
        });
      }
    }
  }

  Widget _driverSelector() {
    final scope = (accountId: widget.scope.accountId, role: widget.scope.role);
    final query = ref.watch(driverDirectoryProvider(scope));
    return query.when(
      loading: () => const LinearProgressIndicator(),
      error: (_, _) => OutlinedButton.icon(
        onPressed: _busy
            ? null
            : () => ref.invalidate(driverDirectoryProvider(scope)),
        icon: const Icon(Icons.refresh),
        label: const Text('Muat ulang pilihan pengemudi'),
      ),
      data: (drivers) {
        final options = {
          '': 'Belum ditugaskan',
          for (final driver in drivers)
            if (driver.active || driver.id == _driver)
              driver.id: driver.active
                  ? driver.name
                  : '${driver.name} (nonaktif)',
          if (_driver != null && !drivers.any((driver) => driver.id == _driver))
            _driver!: 'Pengemudi saat ini',
        };
        return DropdownButtonFormField<String>(
          initialValue: _driver ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Pengemudi'),
          items: [
            for (final entry in options.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: _busy || widget.record?.status == 'in_use'
              ? null
              : (value) => setState(() => _driver = value == '' ? null : value),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final volume = volumeM3(
      _number(_length) ?? 0,
      _number(_width) ?? 0,
      _number(_height) ?? 0,
    );
    final count = kind.isFleet ? 1 : _number('quantity') ?? 0;
    final weight = kind.isFleet ? 0 : (_number('weight_kg') ?? 0) * count;
    String display(num value, int decimals) => value.isFinite && value >= 0
        ? quantityText(value, decimals: decimals)
        : '—';
    final verb = widget.record == null ? 'Tambah' : 'Edit';
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        constraints: const BoxConstraints(maxWidth: 690),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        title: Text('$verb ${kind.item}'),
        content: SizedBox(
          width: 620,
          child: Form(
            key: _form,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _grid([
                  _field(
                    kind.codeColumn,
                    'Kode ${kind.item}',
                    maxLength: 24,
                    pattern: RegExp(r'^[A-Z0-9][A-Z0-9-]{1,23}$'),
                  ),
                  _field(kind.nameColumn, 'Nama ${kind.item}', maxLength: 100),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: kind.isFleet ? 'Jenis kendaraan' : 'Kategori',
                    ),
                    items: [
                      for (final entry in kind.categories.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _category = value!),
                  ),
                  if (kind.isFleet)
                    _field(
                      'license_plate',
                      'Nomor polisi',
                      maxLength: 20,
                      pattern: RegExp(r'^(?=.{2,20}$)[A-Z0-9]+( [A-Z0-9]+)*$'),
                    )
                  else
                    _field('destination', 'Tujuan', maxLength: 160),
                ]),
                const SizedBox(height: FleetSpace.lg),
                Text(
                  kind.isFleet ? 'Dimensi ruang angkut' : 'Dimensi per unit',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: FleetSpace.sm),
                _grid([
                  _field(_length, 'Panjang (cm)', max: 3000),
                  _field(_width, 'Lebar (cm)', max: 600),
                  _field(_height, 'Tinggi (cm)', max: 600),
                  if (kind.isFleet)
                    _field('max_payload_kg', 'Kapasitas (kg)', max: 100000)
                  else ...[
                    _field('weight_kg', 'Berat per unit (kg)', max: 100000),
                    _field(
                      'quantity',
                      'Jumlah unit',
                      max: 100000,
                      integer: true,
                    ),
                  ],
                ]),
                const SizedBox(height: FleetSpace.md),
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: FleetColors.redWash,
                    borderRadius: FleetRadius.control,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(FleetSpace.md),
                    child: Text(
                      kind.isFleet
                          ? 'Volume ruang angkut  ${display(volume, 6)} m³'
                          : 'Total  ${display(weight, 2)} kg  ·  ${display(volume * count, 6)} m³',
                    ),
                  ),
                ),
                const SizedBox(height: FleetSpace.lg),
                if (kind.isFleet)
                  _grid([
                    DropdownButtonFormField<String>(
                      initialValue: _status,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Status operasional',
                      ),
                      items: [
                        for (final entry in _allowedStatuses.entries)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _status = value!),
                    ),
                    _driverSelector(),
                  ])
                else ...[
                  _field(
                    'description',
                    'Deskripsi (opsional)',
                    maxLength: 500,
                    optional: true,
                    multiline: true,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mudah pecah'),
                    value: _fragile,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _fragile = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Bisa ditumpuk'),
                    value: _stackable,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _stackable = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Boleh diputar'),
                    value: _rotation,
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _rotation = value),
                  ),
                ],
                if (_error case final message?) ...[
                  const SizedBox(height: FleetSpace.md),
                  InlineNotice(message),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Menyimpan…' : 'Simpan'),
          ),
        ],
      ),
    );
  }
}
