import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/role_routes.dart';
import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/asset_catalog.dart';
import '../../../core/widgets/bento_ui.dart';
import '../../../core/widgets/operations_ui.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/domain/profile.dart';
import '../../inventory/inventory_data.dart';
import '../../visualization/allocation_viewer_panel.dart';
import '../data/allocation_repository.dart';
import '../domain/allocation_models.dart';

class AllocationScreen extends ConsumerStatefulWidget {
  const AllocationScreen({
    super.key,
    required this.accountId,
    required this.role,
  });

  final String accountId;
  final UserRole role;

  @override
  ConsumerState<AllocationScreen> createState() => _AllocationScreenState();
}

class _AllocationScreenState extends ConsumerState<AllocationScreen> {
  int _modeIndex = 0; // 0 = Planner, 1 = History
  int _wizardStep = 0; // 0 = Armada, 1 = Muatan, 2 = Hasil 3D
  String? _selectedFleetId;
  final Map<String, int> _selectedQuantities = {};
  String _cargoQuery = '';
  String _cargoCategory = 'all';
  String _historyFilter = 'all';
  bool _showAllHistory = false;

  LoadAllocationResult? _result;
  bool _computing = false;
  bool _submitting = false;
  String? _notice;
  bool _noticeIsError = false;

  AllocationScope get _scope =>
      (accountId: widget.accountId, role: widget.role);

  CatalogScope get _fleetScope => (
    accountId: widget.accountId,
    role: widget.role,
    kind: InventoryKind.fleet,
  );

  CatalogScope get _cargoScope => (
    accountId: widget.accountId,
    role: widget.role,
    kind: InventoryKind.cargo,
  );

  void _setNotice(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _notice = message;
      _noticeIsError = isError;
    });
  }

  AllocationVehicle _toVehicle(InventoryRecord rec) => AllocationVehicle(
    fleetId: rec.id,
    fleetCode: rec.code,
    vehicleName: rec.name,
    vehicleType: rec.category,
    licensePlate: rec.text('license_plate'),
    assignedDriverId: rec.driverId,
    rawLengthCm: rec.number('cargo_length_cm').toDouble(),
    rawWidthCm: rec.number('cargo_width_cm').toDouble(),
    rawHeightCm: rec.number('cargo_height_cm').toDouble(),
    maxPayloadKg: rec.number('max_payload_kg').toDouble(),
    status: rec.status,
    isActive: rec.active,
  );

  CargoCandidate _toCargo(InventoryRecord rec, int qty) => CargoCandidate(
    cargoId: rec.id,
    cargoCode: rec.code,
    cargoName: rec.name,
    category: rec.category,
    destination: rec.text('destination'),
    rawLengthCm: rec.number('length_cm').toDouble(),
    rawWidthCm: rec.number('width_cm').toDouble(),
    rawHeightCm: rec.number('height_cm').toDouble(),
    weightKg: rec.number('weight_kg').toDouble(),
    selectedQuantity: qty,
    isFragile: rec.flag('is_fragile'),
    isStackable: rec.flag('is_stackable'),
    allowRotation: rec.flag('allow_rotation'),
  );

  Future<void> _compute(
    List<InventoryRecord> fleets,
    List<InventoryRecord> cargos,
    Map<String, int> reservations,
  ) async {
    if (_computing || _submitting) return;
    final fleetRec = fleets.where((f) => f.id == _selectedFleetId).firstOrNull;
    if (fleetRec == null) {
      _setNotice('Pilih kendaraan terlebih dahulu.', isError: true);
      return;
    }

    final candidates = <CargoCandidate>[];
    for (final cargo in cargos) {
      final chosen = _selectedQuantities[cargo.id] ?? 0;
      if (chosen <= 0) continue;
      final available =
          cargo.number('quantity').toInt() - (reservations[cargo.id] ?? 0);
      if (chosen > available) {
        _setNotice(
          'Jumlah ${cargo.name} ($chosen) melebihi sisa tersedia ($available).',
          isError: true,
        );
        return;
      }
      candidates.add(_toCargo(cargo, chosen));
    }
    if (candidates.isEmpty) {
      _setNotice('Pilih minimal satu muatan dengan jumlah > 0.', isError: true);
      return;
    }

    final totalUnits = candidates.fold<int>(
      0,
      (s, c) => s + c.selectedQuantity,
    );
    if (totalUnits > kMaxAllocationUnits) {
      _setNotice(
        'Jumlah total unit ($totalUnits) melebihi batas $kMaxAllocationUnits unit.',
        isError: true,
      );
      return;
    }

    setState(() {
      _computing = true;
      _notice = null;
    });
    try {
      final existingDraftId = _result?.status == AllocationStatus.draft
          ? _result?.allocationId
          : null;
      final existingCode = _result?.status == AllocationStatus.draft
          ? _result?.allocationCode
          : null;
      final computed = await ref.read(allocationRunnerProvider)(
        vehicle: _toVehicle(fleetRec),
        cargos: candidates,
      );
      if (!mounted) return;
      setState(() {
        _result = existingDraftId == null
            ? computed
            : computed.copyWith(
                allocationId: existingDraftId,
                allocationCode: existingCode,
              );
        _wizardStep = 2;
        _computing = false;
      });
      _setNotice(
        'Alokasi selesai dalam ${computed.executionTimeMs} ms: '
        '${computed.totalAllocatedQuantity} teralokasi, '
        '${computed.totalUnallocatedQuantity} tidak teralokasi.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _computing = false);
      _setNotice(allocationError(error), isError: true);
    }
  }

  Future<void> _saveDraft() async {
    final res = _result;
    if (res == null || _submitting || _computing) return;
    setState(() => _submitting = true);
    try {
      final repo = ref.read(allocationRepositoryProvider);
      final id = await repo.saveDraft(res);
      final fresh = await repo.getDetail(id);
      ref.invalidate(allocationHistoryProvider(_scope));
      if (!mounted) return;
      setState(() {
        _result = fresh;
        _submitting = false;
      });
      _setNotice('Draft alokasi ${fresh.allocationCode} tersimpan.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _setNotice(allocationError(error), isError: true);
    }
  }

  Future<void> _confirm() async {
    final res = _result;
    if (res == null || _submitting || _computing) return;
    if (res.totalAllocatedQuantity == 0) {
      _setNotice(
        'Tidak ada unit teralokasi untuk dikonfirmasi.',
        isError: true,
      );
      return;
    }

    final vehicleName =
        (res.fleetSnapshot['vehicle_name'] ?? 'Armada') as String;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final t = Theme.of(ctx).textTheme;
        return AlertDialog(
          constraints: const BoxConstraints(maxWidth: 440),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
          contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
          actionsPadding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          title: Row(
            children: [
              const Icon(
                Icons.verified_outlined,
                color: FleetColors.red,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Konfirmasi alokasi muatan',
                  style: t.titleLarge,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: FleetColors.background,
                  borderRadius: FleetRadius.control,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Armada',
                        style: t.labelSmall?.copyWith(color: FleetColors.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        vehicleName,
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: Color(0xFFE3DFD8)),
                      ),
                      Text(
                        'Unit teralokasi',
                        style: t.labelSmall?.copyWith(color: FleetColors.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${res.totalAllocatedQuantity} / ${res.totalSelectedQuantity} unit',
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Utilisasi volume',
                                  style: t.labelSmall?.copyWith(
                                    color: FleetColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${quantityText(res.volumeUtilizationPercent)}%',
                                  style: t.titleMedium?.copyWith(
                                    color: FleetColors.redDark,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Utilisasi berat',
                                  style: t.labelSmall?.copyWith(
                                    color: FleetColors.muted,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${quantityText(res.weightUtilizationPercent)}%',
                                  style: t.titleMedium?.copyWith(
                                    color: FleetColors.green,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Server akan memvalidasi ulang batas ruang, tabrakan 3D, aturan tumpuk, dan reservasi kuantitas secara atomik.',
                style: t.bodySmall?.copyWith(color: FleetColors.muted),
              ),
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: FleetSpace.sm),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Konfirmasi'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;

    setState(() => _submitting = true);
    try {
      final repo = ref.read(allocationRepositoryProvider);
      final id = await repo.confirmAllocation(res);
      final fresh = await repo.getDetail(id);
      _invalidateAll();
      if (!mounted) return;
      setState(() {
        _result = fresh;
        _submitting = false;
      });
      _setNotice('Alokasi ${fresh.allocationCode} berhasil dikonfirmasi.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _setNotice(allocationError(error), isError: true);
    }
  }

  Future<void> _cancel() async {
    final res = _result;
    if (res?.allocationId == null || _submitting || _computing) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batalkan alokasi ini?'),
        content: const Text(
          'Riwayat alokasi tetap disimpan, sedangkan reservasi muatan akan dilepas agar dapat dialokasikan ulang.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Tutup'),
                ),
              ),
              const SizedBox(width: FleetSpace.sm),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: FleetColors.red,
                  ),
                  child: const Text(
                    'Batalkan alokasi',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _submitting = true);
    try {
      final repo = ref.read(allocationRepositoryProvider);
      await repo.cancelAllocation(res!.allocationId!);
      final fresh = await repo.getDetail(res.allocationId!);
      _invalidateAll();
      if (!mounted) return;
      setState(() {
        _result = fresh;
        _submitting = false;
      });
      _setNotice(
        'Alokasi ${fresh.allocationCode} dibatalkan dan reservasi dilepas.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _setNotice(allocationError(error), isError: true);
    }
  }

  Future<void> _openSaved(AllocationSummary summary) async {
    setState(() {
      _submitting = true;
      _notice = null;
    });
    try {
      final detail = await ref
          .read(allocationRepositoryProvider)
          .getDetail(summary.id);
      if (!mounted) return;
      setState(() {
        _result = detail;
        _selectedFleetId = detail.fleetId;
        _modeIndex = 0;
        _wizardStep = 2;
        _submitting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _setNotice(allocationError(error), isError: true);
    }
  }

  void _startNewAllocation() {
    setState(() {
      _result = null;
      _selectedQuantities.clear();
      _wizardStep = 0;
      _notice = null;
    });
  }

  void _invalidateAll() {
    ref.invalidate(allocationHistoryProvider(_scope));
    ref.invalidate(activeReservationsProvider(_scope));
    ref.invalidate(catalogProvider(_cargoScope));
    ref.invalidate(catalogProvider(_fleetScope));
  }

  @override
  Widget build(BuildContext context) {
    final fleetsAsync = ref.watch(catalogProvider(_fleetScope));
    final cargosAsync = ref.watch(catalogProvider(_cargoScope));
    final resvAsync = ref.watch(activeReservationsProvider(_scope));
    final historyAsync = ref.watch(allocationHistoryProvider(_scope));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, bounds) => FleetSegmentedControl<int>(
            selected: _modeIndex,
            expand: bounds.maxWidth < 560,
            onChanged: (idx) => setState(() => _modeIndex = idx),
            options: const [
              (value: 0, label: 'Alokasi Baru', icon: Icons.add_box_outlined),
              (value: 1, label: 'Riwayat Alokasi', icon: Icons.history),
            ],
          ),
        ),
        const SizedBox(height: FleetSpace.lg),
        if (_modeIndex == 1) ...[
          if (_notice != null) ...[
            InlineNotice(_notice!, isError: _noticeIsError),
            const SizedBox(height: FleetSpace.lg),
          ],
          _buildHistoryView(historyAsync),
        ] else
          _buildPlannerView(fleetsAsync, cargosAsync, resvAsync, historyAsync),
      ],
    );
  }

  Widget _buildPlannerView(
    AsyncValue<List<InventoryRecord>> fleetsAsync,
    AsyncValue<List<InventoryRecord>> cargosAsync,
    AsyncValue<Map<String, int>> resvAsync,
    AsyncValue<List<AllocationSummary>> historyAsync,
  ) {
    if (fleetsAsync.hasError || cargosAsync.hasError || resvAsync.hasError) {
      final err =
          fleetsAsync.error ?? cargosAsync.error ?? resvAsync.error ?? '';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InlineNotice(allocationError(err)),
          const SizedBox(height: FleetSpace.md),
          OutlinedButton.icon(
            onPressed: _invalidateAll,
            icon: const Icon(Icons.refresh),
            label: const Text('Muat ulang'),
          ),
        ],
      );
    }
    if (!fleetsAsync.hasValue || !cargosAsync.hasValue || !resvAsync.hasValue) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: FleetSpace.xxl),
        child: Center(child: BusyIndicator()),
      );
    }

    final fleets = fleetsAsync.requireValue
        .where((f) => f.active)
        .toList(growable: false);
    final cargos = cargosAsync.requireValue
        .where((c) => c.status == 'pending')
        .toList(growable: false);
    final reservations = resvAsync.requireValue;
    final confirmedFleetIds = {
      if (historyAsync.hasValue)
        for (final h in historyAsync.requireValue)
          if (h.status == AllocationStatus.confirmed) h.fleetId,
    };

    final filteredCargos = cargos
        .where((c) {
          final matchCat =
              _cargoCategory == 'all' || c.category == _cargoCategory;
          final matchQuery =
              _cargoQuery.trim().isEmpty || c.matches(_cargoQuery);
          final available =
              c.number('quantity').toInt() - (reservations[c.id] ?? 0);
          return matchCat && matchQuery && available > 0;
        })
        .toList(growable: false);

    final lockedResult =
        _result != null && _result!.status != AllocationStatus.draft;
    final selectedUnitCount = _selectedQuantities.values.fold<int>(
      0,
      (sum, qty) => sum + qty,
    );
    final wide = MediaQuery.sizeOf(context).width >= FleetSpace.desktop;

    final selectedFleetRec = fleets
        .where((f) => f.id == _selectedFleetId)
        .firstOrNull;
    final previewFleet =
        selectedFleetRec ??
        fleets
            .where(
              (f) =>
                  f.status == 'available' && !confirmedFleetIds.contains(f.id),
            )
            .firstOrNull ??
        fleets.firstOrNull;

    final effectiveStep = lockedResult ? 2 : _wizardStep.clamp(0, 2);
    final canVisitCargo = !lockedResult && selectedFleetRec != null;
    final canVisitResult = _result != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WizardStepBar(
          currentStep: effectiveStep,
          canTapStep: (step) => switch (step) {
            0 => !lockedResult,
            1 => canVisitCargo,
            _ => canVisitResult,
          },
          onStepTap: (step) => setState(() {
            _wizardStep = step;
            if (step == 0 && !_noticeIsError) _notice = null;
          }),
        ),
        if (_notice != null && (effectiveStep != 0 || _noticeIsError)) ...[
          const SizedBox(height: FleetSpace.md),
          InlineNotice(_notice!, isError: _noticeIsError),
        ],
        const SizedBox(height: FleetSpace.lg),
        if (effectiveStep == 0 && !lockedResult) ...[
          if (previewFleet != null) ...[
            AllocationViewerPanel(
              accountId: widget.accountId,
              initialVehicleType: previewFleet.category,
              showVehicleSwitcher: false,
              readOnly: true,
            ),
            const SizedBox(height: FleetSpace.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () =>
                    context.push(rolePath(widget.role, 'visualisasi')),
                icon: const Icon(Icons.view_in_ar_outlined, size: 18),
                label: const Text('Buka Katalog 3D Armada'),
              ),
            ),
            const SizedBox(height: FleetSpace.xl),
          ],
          const _StepHeader(
            step: '01',
            title: 'Pilih armada',
            subtitle: 'Pilih kendaraan aktif dengan ruang angkut tersedia.',
          ),
          const SizedBox(height: FleetSpace.md),
          if (fleets.isEmpty)
            const EmptyPanel(
              icon: Icons.local_shipping_outlined,
              title: 'Belum ada armada aktif',
              description: 'Tambahkan atau aktifkan kendaraan di menu Armada.',
            )
          else
            LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: FleetSpace.md,
                runSpacing: FleetSpace.md,
                children: [
                  for (final fleet in fleets)
                    _FleetChoiceTile(
                      fleet: fleet,
                      selected: _selectedFleetId == fleet.id,
                      hasActiveAllocation: confirmedFleetIds.contains(fleet.id),
                      width: wide
                          ? (constraints.maxWidth - FleetSpace.md) / 2
                          : constraints.maxWidth,
                      onTap:
                          fleet.status != 'available' ||
                              confirmedFleetIds.contains(fleet.id)
                          ? null
                          : () => setState(() => _selectedFleetId = fleet.id),
                    ),
                ],
              ),
            ),
          const SizedBox(height: FleetSpace.xl),
          FilledButton.icon(
            onPressed: selectedFleetRec == null
                ? null
                : () => setState(() => _wizardStep = 1),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Selanjutnya: Pilih muatan'),
          ),
        ] else if (effectiveStep == 1 && !lockedResult) ...[
          if (selectedFleetRec != null) ...[
            FleetBentoTile(
              color: FleetColors.redWash,
              elevated: false,
              padding: const EdgeInsets.symmetric(
                horizontal: FleetSpace.md,
                vertical: 12,
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.local_shipping_outlined,
                    color: FleetColors.redDark,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${selectedFleetRec.name} · ${selectedFleetRec.code}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: FleetColors.redDark,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        Text(
                          '${quantityText(selectedFleetRec.number('cargo_length_cm'), decimals: 0)}×'
                          '${quantityText(selectedFleetRec.number('cargo_width_cm'), decimals: 0)}×'
                          '${quantityText(selectedFleetRec.number('cargo_height_cm'), decimals: 0)} cm · '
                          'Maks ${quantityText(selectedFleetRec.number('max_payload_kg'))} kg',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: FleetColors.redDark),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _wizardStep = 0),
                    child: const Text('Ubah'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: FleetSpace.lg),
          ],
          _StepHeader(
            step: '02',
            title: 'Pilih muatan & kuantitas',
            subtitle:
                'Dukung alokasi parsial. Unit terpilih: $selectedUnitCount / $kMaxAllocationUnits.',
          ),
          const SizedBox(height: FleetSpace.md),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: FleetSpace.md,
              runSpacing: FleetSpace.md,
              children: [
                SizedBox(
                  width: wide ? 320 : constraints.maxWidth,
                  child: FleetSearchField(
                    label: 'Cari muatan menunggu',
                    onChanged: (v) => setState(() => _cargoQuery = v),
                  ),
                ),
                SizedBox(
                  width: wide ? 260 : constraints.maxWidth,
                  child: DropdownButtonFormField<String>(
                    initialValue: _cargoCategory,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: [
                      const DropdownMenuItem(
                        value: 'all',
                        child: Text('Semua'),
                      ),
                      for (final entry in cargoCategories.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            entry.value,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _cargoCategory = value ?? 'all'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: FleetSpace.md),
          if (filteredCargos.isEmpty)
            const EmptyPanel(
              icon: Icons.inventory_2_outlined,
              title: 'Tidak ada muatan tersedia',
              description:
                  'Semua muatan sudah tereservasi penuh atau tidak cocok dengan filter.',
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final cargo in filteredCargos) ...[
                  _CargoSelectorRow(
                    cargo: cargo,
                    reservedQty: reservations[cargo.id] ?? 0,
                    selectedQty: _selectedQuantities[cargo.id] ?? 0,
                    onChanged: (qty) => setState(() {
                      if (qty <= 0) {
                        _selectedQuantities.remove(cargo.id);
                      } else {
                        _selectedQuantities[cargo.id] = qty;
                      }
                    }),
                  ),
                  const SizedBox(height: FleetSpace.sm),
                ],
              ],
            ),
          const SizedBox(height: FleetSpace.xl),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _computing || _submitting
                    ? null
                    : () => setState(() => _wizardStep = 0),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Kembali'),
              ),
              const SizedBox(width: FleetSpace.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _computing || _submitting
                      ? null
                      : () => _compute(fleets, cargos, reservations),
                  icon: _computing
                      ? const BusyIndicator(color: Colors.white)
                      : const Icon(Icons.auto_awesome_mosaic_outlined),
                  label: Text(
                    _computing
                        ? 'Menghitung...'
                        : (_result == null
                              ? 'Hitung alokasi 3D'
                              : 'Hitung ulang'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ] else if (_result case final result?) ...[
          if (!lockedResult) ...[
            Row(
              children: [
                Flexible(
                  child: TextButton.icon(
                    onPressed: _computing || _submitting
                        ? null
                        : () => setState(() => _wizardStep = 1),
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text(
                      'Ubah muatan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: FleetSpace.sm),
                Flexible(
                  child: OutlinedButton.icon(
                    onPressed: _computing || _submitting
                        ? null
                        : () => _compute(fleets, cargos, reservations),
                    icon: _computing
                        ? const BusyIndicator()
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text(
                      'Hitung ulang',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: FleetSpace.sm),
          ],
          _StepHeader(
            step: '03',
            title: 'Tinjau hasil alokasi',
            subtitle: result.allocationCode == null
                ? 'Hasil sementara (belum disimpan ke database).'
                : 'Kode ${result.allocationCode} · Status: ${result.status.label}.',
          ),
          const SizedBox(height: FleetSpace.md),
          _ResultSummarySection(
            accountId: widget.accountId,
            result: result,
            role: widget.role,
          ),
          const SizedBox(height: FleetSpace.xl),
          _StepHeader(
            step: '04',
            title: switch (result.status) {
              AllocationStatus.draft => 'Simpan atau konfirmasi',
              AllocationStatus.confirmed => 'Alokasi terkonfirmasi',
              _ => 'Tindakan alokasi',
            },
            subtitle: switch (result.status) {
              AllocationStatus.draft =>
                'Draft tidak mereservasi muatan. Konfirmasi menjalankan validasi transaksi penuh di server.',
              AllocationStatus.confirmed =>
                'Muatan telah direservasi. Lanjutkan ke verifikasi QR atau buat alokasi baru.',
              _ => 'Alokasi sudah final. Mulai alokasi baru jika diperlukan.',
            },
          ),
          const SizedBox(height: FleetSpace.md),
          if (result.status == AllocationStatus.draft) ...[
            FilledButton.icon(
              onPressed: _submitting ? null : _confirm,
              icon: _submitting
                  ? const BusyIndicator(color: Colors.white)
                  : const Icon(Icons.verified_outlined),
              label: const Text('Konfirmasi alokasi'),
            ),
            const SizedBox(height: FleetSpace.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : _saveDraft,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text(
                      'Simpan draft',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (result.allocationId != null) ...[
                  const SizedBox(width: FleetSpace.sm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _submitting ? null : _cancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: FleetColors.redDark,
                        side: const BorderSide(color: FleetColors.warm),
                      ),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text(
                        'Batalkan alokasi',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ] else if (result.status == AllocationStatus.confirmed) ...[
            FilledButton.icon(
              onPressed: () => widget.role == UserRole.admin
                  ? context.push(rolePath(widget.role, 'loading'))
                  : context.go(rolePath(widget.role, 'loading')),
              icon: const Icon(Icons.qr_code_scanner_outlined),
              label: const Text('Buka Verifikasi QR'),
            ),
            const SizedBox(height: FleetSpace.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _startNewAllocation,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text(
                      'Buat alokasi baru',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: FleetSpace.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _submitting ? null : _cancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FleetColors.redDark,
                      side: const BorderSide(color: FleetColors.warm),
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text(
                      'Batalkan alokasi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ] else
            FilledButton.icon(
              onPressed: _startNewAllocation,
              icon: const Icon(Icons.add),
              label: const Text('Buat alokasi baru'),
            ),
        ],
      ],
    );
  }

  Widget _buildHistoryView(AsyncValue<List<AllocationSummary>> historyAsync) {
    if (historyAsync.hasError) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InlineNotice(allocationError(historyAsync.error!)),
          const SizedBox(height: FleetSpace.md),
          OutlinedButton.icon(
            onPressed: () => ref.invalidate(allocationHistoryProvider(_scope)),
            icon: const Icon(Icons.refresh),
            label: const Text('Muat ulang'),
          ),
        ],
      );
    }
    if (!historyAsync.hasValue) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: FleetSpace.xxl),
        child: Center(child: BusyIndicator()),
      );
    }

    final rows = historyAsync.requireValue
        .where(
          (r) => _historyFilter == 'all' || r.status.value == _historyFilter,
        )
        .toList(growable: false);
    final visibleRows = _showAllHistory || rows.length <= 10
        ? rows
        : rows.take(10).toList(growable: false);
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, entry) in const [
                ('all', 'Semua'),
                ('draft', 'Draft'),
                ('confirmed', 'Terkonfirmasi'),
                ('cancelled', 'Dibatalkan'),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: FleetSpace.sm),
                FleetFilterPill(
                  label: entry.$2,
                  selected: _historyFilter == entry.$1,
                  onTap: () => setState(() {
                    _historyFilter = entry.$1;
                    _showAllHistory = false;
                  }),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: FleetSpace.lg),
        if (rows.isEmpty)
          const EmptyPanel(
            icon: Icons.history,
            title: 'Belum ada riwayat alokasi',
            description:
                'Draft atau alokasi yang dikonfirmasi akan tercatat di sini.',
          )
        else ...[
          for (final row in visibleRows) ...[
            FleetBentoTile(
              padding: const EdgeInsets.all(FleetSpace.md),
              borderColor: const Color(0xFFE9E6DF),
              onTap: _submitting ? null : () => _openSaved(row),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                row.allocationCode,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelMedium?.copyWith(
                                  color: FleetColors.redDark,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            Text(
                              ' · ${formatIdDate(row.createdAt, includeTime: false)}',
                              maxLines: 1,
                              style: text.labelSmall?.copyWith(
                                color: FleetColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: FleetSpace.sm),
                      FleetStatus(
                        row.status.label,
                        tone: switch (row.status) {
                          AllocationStatus.confirmed ||
                          AllocationStatus.fulfilled => StatusTone.success,
                          AllocationStatus.draft => StatusTone.warning,
                          AllocationStatus.cancelled => StatusTone.neutral,
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    row.vehicleName,
                    style: text.titleMedium?.copyWith(
                      color: FleetColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    row.licensePlate,
                    style: text.bodySmall?.copyWith(
                      color: FleetColors.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Color(0xFFF7F6F2),
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Expanded(
                              child: _MiniSpec(
                                label: 'Muatan',
                                value: '${row.allocatedQuantity} unit',
                              ),
                            ),
                            const VerticalDivider(
                              width: 14,
                              color: Color(0xFFE4E0D8),
                            ),
                            Expanded(
                              child: _MiniSpec(
                                label: 'Volume',
                                value:
                                    '${formatIdNumber(row.volumeUtilizationPercent, maxDecimals: 1)}%',
                              ),
                            ),
                            const VerticalDivider(
                              width: 14,
                              color: Color(0xFFE4E0D8),
                            ),
                            Expanded(
                              child: _MiniSpec(
                                label: 'Berat',
                                value:
                                    '${formatIdNumber(row.weightUtilizationPercent, maxDecimals: 1)}%',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: FleetSpace.sm),
          ],
          if (rows.length > 10) ...[
            const SizedBox(height: FleetSpace.xs),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _showAllHistory = !_showAllHistory),
                icon: Icon(
                  _showAllHistory
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(
                  _showAllHistory
                      ? 'Ringkas (10 teratas)'
                      : 'Tampilkan semua (${rows.length} riwayat)',
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _WizardStepBar extends StatelessWidget {
  const _WizardStepBar({
    required this.currentStep,
    required this.canTapStep,
    required this.onStepTap,
  });

  final int currentStep;
  final bool Function(int step) canTapStep;
  final ValueChanged<int> onStepTap;

  static const _steps = ['Armada', 'Muatan', 'Hasil'];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: FleetColors.surface,
        borderRadius: FleetRadius.pill,
        boxShadow: FleetShadows.bento,
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            for (var i = 0; i < _steps.length; i++) ...[
              if (i > 0)
                Container(
                  width: 14,
                  height: 1.5,
                  color: i <= currentStep
                      ? FleetColors.red
                      : const Color(0xFFE3DFD8),
                ),
              Expanded(
                child: Material(
                  color: i == currentStep
                      ? FleetColors.ink
                      : i < currentStep
                      ? FleetColors.redWash
                      : Colors.transparent,
                  borderRadius: FleetRadius.pill,
                  child: InkWell(
                    onTap: canTapStep(i) ? () => onStepTap(i) : null,
                    borderRadius: FleetRadius.pill,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i == currentStep
                                  ? FleetColors.red
                                  : i < currentStep
                                  ? FleetColors.redDark
                                  : const Color(0xFFE3DFD8),
                            ),
                            child: Center(
                              child: Text(
                                '${i + 1}',
                                style: text.labelSmall?.copyWith(
                                  fontSize: 10,
                                  color: i <= currentStep
                                      ? Colors.white
                                      : FleetColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              _steps[i],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.labelMedium?.copyWith(
                                color: i == currentStep
                                    ? Colors.white
                                    : i < currentStep
                                    ? FleetColors.redDark
                                    : canTapStep(i)
                                    ? FleetColors.ink
                                    : FleetColors.muted,
                                fontWeight: i == currentStep
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StepHeader extends StatelessWidget {
  const _StepHeader({
    required this.step,
    required this.title,
    required this.subtitle,
  });

  final String step;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => FleetSectionHeader(
    step: step,
    title: title,
    subtitle: subtitle,
  );
}

class _FleetChoiceTile extends StatelessWidget {
  const _FleetChoiceTile({
    required this.fleet,
    required this.selected,
    required this.hasActiveAllocation,
    required this.width,
    this.onTap,
  });

  final InventoryRecord fleet;
  final bool selected;
  final bool hasActiveAllocation;
  final double width;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    final length = fleet.number('cargo_length_cm');
    final widthCm = fleet.number('cargo_width_cm');
    final height = fleet.number('cargo_height_cm');
    final payload = fleet.number('max_payload_kg');
    final text = Theme.of(context).textTheme;

    final statusBadge = selected
        ? const FleetStatus('Dipilih', tone: StatusTone.success)
        : hasActiveAllocation
        ? const FleetStatus('Teralokasi', tone: StatusTone.warning)
        : fleet.status != 'available'
        ? FleetStatus(
            fleetStatuses[fleet.status] ?? fleet.status,
            tone: StatusTone.neutral,
          )
        : const FleetStatus('Tersedia', tone: StatusTone.success);

    return SizedBox(
      width: width,
      child: Material(
        color: selected ? const Color(0xFFFDF8F7) : FleetColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: FleetRadius.panel,
          side: BorderSide(
            color: selected ? FleetColors.red : const Color(0xFFE9E6DF),
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: disabled ? 0.62 : 1,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CatalogThumbnail(
                        assetPath: vehicleCatalogAsset(fleet.category),
                        fallbackIcon: Icons.local_shipping_outlined,
                        width: 74,
                        height: 54,
                      ),
                      const SizedBox(width: FleetSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    fleet.code,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.labelSmall?.copyWith(
                                      color: FleetColors.redDark,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                statusBadge,
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              fleet.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: FleetColors.ink,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              '${vehicleTypes[fleet.category] ?? fleet.category} · ${fleet.text('license_plate')}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: FleetColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Color(0xFFF7F6F2),
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Expanded(
                              flex: 6,
                              child: _MiniSpec(
                                label: 'Dimensi ruang',
                                value:
                                    '${formatIdNumber(length, maxDecimals: 0)} × ${formatIdNumber(widthCm, maxDecimals: 0)} × ${formatIdNumber(height, maxDecimals: 0)} cm',
                              ),
                            ),
                            const VerticalDivider(
                              width: 14,
                              color: Color(0xFFE4E0D8),
                            ),
                            Expanded(
                              flex: 4,
                              child: _MiniSpec(
                                label: 'Kapasitas maks',
                                value: '${formatIdNumber(payload)} kg',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniSpec extends StatelessWidget {
  const _MiniSpec({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.labelSmall?.copyWith(
            fontSize: 10.5,
            color: FleetColors.muted,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.labelMedium?.copyWith(
            color: FleetColors.ink,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _CargoSelectorRow extends StatelessWidget {
  const _CargoSelectorRow({
    required this.cargo,
    required this.reservedQty,
    required this.selectedQty,
    required this.onChanged,
  });

  final InventoryRecord cargo;
  final int reservedQty;
  final int selectedQty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final totalQty = cargo.number('quantity').toInt();
    final available = totalQty - reservedQty;
    final selected = selectedQty > 0;
    final text = Theme.of(context).textTheme;

    return Material(
      color: selected ? const Color(0xFFFDF8F7) : FleetColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: FleetRadius.panel,
        side: BorderSide(
          color: selected ? FleetColors.red : const Color(0xFFE9E6DF),
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(selected ? 0 : available),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: selected ? FleetColors.red : FleetColors.surface,
                      borderRadius: const BorderRadius.all(Radius.circular(6)),
                      border: Border.all(
                        color: selected
                            ? FleetColors.red
                            : const Color(0xFFC9C5BC),
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: Colors.white,
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cargo.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: FleetColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          cargo.code,
                          style: text.labelSmall?.copyWith(
                            color: FleetColors.redDark,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: FleetSpace.sm),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: selected
                          ? FleetColors.redWash
                          : const Color(0xFFF3F1ED),
                      borderRadius: FleetRadius.pill,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Kurangi ${cargo.name}',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: selectedQty > 0
                              ? () => onChanged(selectedQty - 1)
                              : null,
                          icon: const Icon(Icons.remove_rounded, size: 17),
                        ),
                        SizedBox(
                          width: 24,
                          child: Text(
                            selectedQty.toString(),
                            textAlign: TextAlign.center,
                            style: text.labelLarge?.copyWith(
                              color: selected
                                  ? FleetColors.redDark
                                  : FleetColors.ink,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Tambah ${cargo.name}',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          onPressed: selectedQty < available
                              ? () => onChanged(selectedQty + 1)
                              : null,
                          icon: const Icon(Icons.add_rounded, size: 17),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: Color(0xFFF7F6F2),
                  borderRadius: FleetRadius.control,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: _MiniSpec(
                            label: 'Dimensi',
                            value:
                                '${quantityText(cargo.number('length_cm'), decimals: 0)}×'
                                '${quantityText(cargo.number('width_cm'), decimals: 0)}×'
                                '${quantityText(cargo.number('height_cm'), decimals: 0)} cm',
                          ),
                        ),
                        const VerticalDivider(
                          width: 12,
                          color: Color(0xFFE4E0D8),
                        ),
                        Expanded(
                          flex: 4,
                          child: _MiniSpec(
                            label: 'Berat',
                            value:
                                '${formatIdNumber(cargo.number('weight_kg'))} kg',
                          ),
                        ),
                        const VerticalDivider(
                          width: 12,
                          color: Color(0xFFE4E0D8),
                        ),
                        Expanded(
                          flex: 4,
                          child: _MiniSpec(
                            label: 'Tersedia',
                            value: '$available/$totalQty unit',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (cargo.flag('is_fragile') ||
                  !cargo.flag('is_stackable') ||
                  !cargo.flag('allow_rotation')) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    if (cargo.flag('is_fragile'))
                      const _CompactTag(
                        'Pecah belah',
                        tone: StatusTone.warning,
                      ),
                    if (!cargo.flag('is_stackable'))
                      const _CompactTag('Non-tumpuk', tone: StatusTone.error),
                    if (!cargo.flag('allow_rotation'))
                      const _CompactTag('Tanpa rotasi'),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactTag extends StatelessWidget {
  const _CompactTag(this.label, {this.tone = StatusTone.neutral});
  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (tone) {
      StatusTone.neutral => (FleetColors.inkSoft, FleetColors.alternate),
      StatusTone.success => (const Color(0xFF1F5132), const Color(0xFFE4F1E7)),
      StatusTone.warning => (const Color(0xFF6B4204), const Color(0xFFFBF0D6)),
      StatusTone.error => (FleetColors.redDark, FleetColors.redWash),
    };
    return DecoratedBox(
      decoration: BoxDecoration(color: bg, borderRadius: FleetRadius.pill),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: fg,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ResultSummarySection extends StatefulWidget {
  const _ResultSummarySection({
    required this.accountId,
    required this.result,
    required this.role,
  });

  final String accountId;
  final LoadAllocationResult result;
  final UserRole role;

  @override
  State<_ResultSummarySection> createState() => _ResultSummarySectionState();
}

class _ResultSummarySectionState extends State<_ResultSummarySection> {
  String? _selectedPlacementId;
  bool _showAllPlacements = false;

  @override
  void didUpdateWidget(covariant _ResultSummarySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.result != widget.result) {
      _selectedPlacementId = null;
      _showAllPlacements = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: const BoxDecoration(
            color: FleetColors.ink,
            borderRadius: FleetRadius.hero,
            boxShadow: FleetShadows.bento,
          ),
          child: Padding(
            padding: const EdgeInsets.all(FleetSpace.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (result.fleetSnapshot['vehicle_name'] ?? 'Armada')
                            as String,
                        style: text.headlineSmall?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    FleetStatus(
                      result.status.label,
                      tone: switch (result.status) {
                        AllocationStatus.confirmed ||
                        AllocationStatus.fulfilled => StatusTone.success,
                        AllocationStatus.draft => StatusTone.warning,
                        AllocationStatus.cancelled => StatusTone.neutral,
                      },
                    ),
                  ],
                ),
                const SizedBox(height: FleetSpace.xs),
                Text(
                  'Algoritma ${result.algorithmVersion} · ${result.executionTimeMs} ms · '
                  'Validasi: ${result.validationResult.isValid ? 'Lulus' : 'Perlu cek'}',
                  style: text.bodySmall?.copyWith(color: FleetColors.warm),
                ),
                const SizedBox(height: FleetSpace.lg),
                Wrap(
                  spacing: FleetSpace.xl,
                  runSpacing: FleetSpace.md,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FleetRingGauge(
                      percent: result.volumeUtilizationPercent.toDouble(),
                      label:
                          'Volume (${quantityText(result.totalAllocatedVolumeM3, decimals: 3)} m³)',
                      color: FleetColors.red,
                      dark: true,
                    ),
                    FleetRingGauge(
                      percent: result.weightUtilizationPercent.toDouble(),
                      label:
                          'Berat (${quantityText(result.totalAllocatedWeightKg)} kg)',
                      color: FleetColors.green,
                      dark: true,
                    ),
                    _SummaryMetric(
                      value:
                          '${result.totalAllocatedQuantity} / ${result.totalSelectedQuantity}',
                      label: 'Unit teralokasi',
                    ),
                    _SummaryMetric(
                      value: '${result.totalUnallocatedQuantity}',
                      label: 'Tidak teralokasi',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: FleetSpace.md),
        AllocationViewerPanel(
          accountId: widget.accountId,
          allocation: result,
          selectedPlacementId: _selectedPlacementId,
          onPlacementSelected: (id) =>
              setState(() => _selectedPlacementId = id),
          readOnly: result.status != AllocationStatus.draft,
        ),
        if (result.allocatedUnits.isNotEmpty) ...[
          const SizedBox(height: FleetSpace.md),
          FleetPanel(
            padding: const EdgeInsets.all(FleetSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Urutan muat & penempatan (${result.allocatedUnits.length} unit)',
                  style: text.titleMedium,
                ),
                const SizedBox(height: FleetSpace.xs),
                Text(
                  'Z = 0 adalah dinding depan. Ketuk baris untuk menyorot unit di penampil 3D.',
                  style: text.bodySmall?.copyWith(color: FleetColors.muted),
                ),
                const SizedBox(height: FleetSpace.md),
                for (final unit in (_showAllPlacements
                    ? result.allocatedUnits
                    : result.allocatedUnits.take(10).toList(growable: false))) ...[
                  Builder(
                    builder: (_) {
                      final isSel = _selectedPlacementId == unit.placementId;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: isSel
                              ? const Color(0xFFFBF0EE)
                              : const Color(0xFFFAF9F6),
                          shape: RoundedRectangleBorder(
                            borderRadius: FleetRadius.control,
                            side: BorderSide(
                              color: isSel
                                  ? FleetColors.red
                                  : const Color(0xFFECE9E3),
                              width: isSel ? 1.5 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => setState(
                              () => _selectedPlacementId = isSel
                                  ? null
                                  : unit.placementId,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: isSel
                                          ? FleetColors.red
                                          : const Color(0xFFECE9E3),
                                      borderRadius: const BorderRadius.all(
                                        Radius.circular(9),
                                      ),
                                    ),
                                    child: SizedBox(
                                      width: 36,
                                      height: 36,
                                      child: Center(
                                        child: Text(
                                          '#${unit.loadingOrder}',
                                          style: text.labelSmall?.copyWith(
                                            color: isSel
                                                ? Colors.white
                                                : FleetColors.ink,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: FleetSpace.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                unit.cargoName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: text.titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(
                                              width: FleetSpace.xs,
                                            ),
                                            Text(
                                              '${formatIdNumber(unit.weightKg)} kg',
                                              style: text.labelMedium?.copyWith(
                                                color: FleetColors.redDark,
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            _CompactTag(
                                              '${unit.cargoCode} · Unit #${unit.cargoUnitIndex}',
                                            ),
                                            _CompactTag(unit.orientation.code),
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          'Posisi (${unit.positionXCm}, ${unit.positionYCm}, ${unit.positionZCm}) cm  ·  '
                                          '${unit.placedWidthCm}×${unit.placedHeightCm}×${unit.placedLengthCm} cm',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: text.bodySmall?.copyWith(
                                            color: FleetColors.muted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                if (result.allocatedUnits.length > 10) ...[
                  const SizedBox(height: FleetSpace.xs),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(
                        () => _showAllPlacements = !_showAllPlacements,
                      ),
                      icon: Icon(
                        _showAllPlacements
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _showAllPlacements
                            ? 'Ringkas (10 teratas)'
                            : 'Tampilkan semua (${result.allocatedUnits.length} unit)',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (result.unallocatedUnits.isNotEmpty) ...[
          const SizedBox(height: FleetSpace.md),
          FleetPanel(
            padding: const EdgeInsets.all(FleetSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Muatan tidak teralokasi (${result.unallocatedUnits.length} unit)',
                  style: text.titleMedium?.copyWith(color: FleetColors.redDark),
                ),
                const SizedBox(height: FleetSpace.md),
                for (final u in result.unallocatedUnits) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FleetStatus(u.reasonCode.code, tone: StatusTone.error),
                      const SizedBox(width: FleetSpace.sm),
                      Expanded(
                        child: Text(
                          '${u.cargoName} (unit ${u.cargoUnitIndex}): ${u.reasonMessage}',
                          style: text.bodySmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.sm),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: text.titleLarge?.copyWith(
            color: Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(label, style: text.bodySmall?.copyWith(color: FleetColors.warm)),
      ],
    );
  }
}
