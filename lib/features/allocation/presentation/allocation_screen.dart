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
  String? _selectedFleetId;
  final Map<String, int> _selectedQuantities = {};
  String _cargoQuery = '';
  String _cargoCategory = 'all';
  String _historyFilter = 'all';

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
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi alokasi muatan?'),
        content: Text(
          'Armada: $vehicleName\n'
          'Unit teralokasi: ${res.totalAllocatedQuantity} dari ${res.totalSelectedQuantity}\n'
          'Utilisasi volume: ${quantityText(res.volumeUtilizationPercent)}%\n'
          'Utilisasi berat: ${quantityText(res.weightUtilizationPercent)}%\n\n'
          'Server akan memvalidasi ulang batas ruang, tabrakan 3D, aturan tumpuk, dan reservasi kuantitas secara atomik.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Konfirmasi'),
          ),
        ],
      ),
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
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Tutup'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Batalkan alokasi'),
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
          builder: (context, bounds) {
            final segmented = FleetSegmentedControl<int>(
              selected: _modeIndex,
              expand: bounds.maxWidth < 560,
              onChanged: (idx) => setState(() => _modeIndex = idx),
              options: const [
                (value: 0, label: 'Alokasi Baru', icon: Icons.add_box_outlined),
                (value: 1, label: 'Riwayat Alokasi', icon: Icons.history),
              ],
            );
            final catalogLink = TextButton.icon(
              onPressed: () =>
                  context.push(rolePath(widget.role, 'visualisasi')),
              icon: const Icon(Icons.view_in_ar_outlined, size: 18),
              label: const Text('Katalog 3D Armada'),
            );
            if (bounds.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  segmented,
                  const SizedBox(height: FleetSpace.xs),
                  Align(alignment: Alignment.centerRight, child: catalogLink),
                ],
              );
            }
            return Row(
              children: [segmented, const Spacer(), catalogLink],
            );
          },
        ),
        const SizedBox(height: FleetSpace.lg),
        if (_notice != null) ...[
          InlineNotice(_notice!, isError: _noticeIsError),
          const SizedBox(height: FleetSpace.lg),
        ],
        if (_modeIndex == 1)
          _buildHistoryView(historyAsync)
        else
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Focal live 3D vehicle preview before calculation (strictly empty compartment, zero fake cargo).
        if (_result == null && previewFleet != null) ...[
          AllocationViewerPanel(
            accountId: widget.accountId,
            initialVehicleType: previewFleet.category,
            showVehicleSwitcher: false,
            readOnly: true,
          ),
          const SizedBox(height: FleetSpace.xl),
        ],
        if (!lockedResult) ...[
          _StepHeader(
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
          const SizedBox(height: FleetSpace.xxl),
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
              description: 'Semua muatan sudah tereservasi penuh atau tidak cocok dengan filter.',
            )
          else
            FleetPanel(
              padding: const EdgeInsets.all(FleetSpace.md),
              child: Column(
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
                    const Divider(height: FleetSpace.lg),
                  ],
                ],
              ),
            ),
          const SizedBox(height: FleetSpace.xl),
          _StepHeader(
            step: '03',
            title: 'Jalankan alokasi 3D',
            subtitle: 'Heuristik Extreme Point deterministik (pendekatan, bukan optimal matematis).',
          ),
          const SizedBox(height: FleetSpace.md),
          Wrap(
            spacing: FleetSpace.md,
            runSpacing: FleetSpace.sm,
            children: [
              FilledButton.icon(
                onPressed: _computing || _submitting
                    ? null
                    : () => _compute(fleets, cargos, reservations),
                icon: _computing
                    ? const BusyIndicator(color: Colors.white)
                    : const Icon(Icons.auto_awesome_mosaic_outlined),
                label: Text(
                  _computing
                      ? 'Menghitung alokasi…'
                      : (_result == null
                            ? 'Hitung alokasi 3D'
                            : 'Hitung ulang'),
                ),
              ),
              if (_result != null)
                OutlinedButton(
                  onPressed: _submitting ? null : _startNewAllocation,
                  child: const Text('Reset pilihan'),
                ),
            ],
          ),
        ],
        if (_result case final result?) ...[
          const SizedBox(height: FleetSpace.xxl),
          _StepHeader(
            step: '04',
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
            step: '05',
            title: 'Simpan atau konfirmasi',
            subtitle: 'Draft tidak mereservasi muatan. Konfirmasi menjalankan validasi transaksi penuh di server.',
          ),
          const SizedBox(height: FleetSpace.md),
          Wrap(
            spacing: FleetSpace.md,
            runSpacing: FleetSpace.sm,
            children: [
              if (result.status == AllocationStatus.draft) ...[
                OutlinedButton.icon(
                  onPressed: _submitting ? null : _saveDraft,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Simpan draft'),
                ),
                FilledButton.icon(
                  onPressed: _submitting ? null : _confirm,
                  icon: _submitting
                      ? const BusyIndicator(color: Colors.white)
                      : const Icon(Icons.verified_outlined),
                  label: const Text('Konfirmasi alokasi'),
                ),
              ],
              if (result.allocationId != null &&
                  result.status == AllocationStatus.confirmed)
                FilledButton.icon(
                  onPressed: () => widget.role == UserRole.admin
                      ? context.push(rolePath(widget.role, 'loading'))
                      : context.go(rolePath(widget.role, 'loading')),
                  icon: const Icon(Icons.qr_code_scanner_outlined),
                  label: const Text('Buka Verifikasi QR'),
                ),
              if (result.allocationId != null &&
                  result.status != AllocationStatus.cancelled &&
                  result.status != AllocationStatus.fulfilled)
                OutlinedButton.icon(
                  onPressed: _submitting ? null : _cancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Batalkan alokasi'),
                ),
              if (lockedResult)
                FilledButton.icon(
                  onPressed: _startNewAllocation,
                  icon: const Icon(Icons.add),
                  label: const Text('Buat alokasi baru'),
                ),
            ],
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: FleetSpace.sm,
          runSpacing: FleetSpace.sm,
          children: [
            for (final (value, label) in const [
              ('all', 'Semua'),
              ('draft', 'Draft'),
              ('confirmed', 'Terkonfirmasi'),
              ('cancelled', 'Dibatalkan'),
            ])
              FleetFilterPill(
                label: label,
                selected: _historyFilter == value,
                onTap: () => setState(() => _historyFilter = value),
              ),
          ],
        ),
        const SizedBox(height: FleetSpace.lg),
        if (rows.isEmpty)
          const EmptyPanel(
            icon: Icons.history,
            title: 'Belum ada riwayat alokasi',
            description:
                'Draft atau alokasi yang dikonfirmasi akan tercatat di sini.',
          )
        else
          for (final row in rows) ...[
            FleetPanel(
              padding: const EdgeInsets.all(FleetSpace.lg),
              child: InkWell(
                onTap: _submitting ? null : () => _openSaved(row),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${row.allocationCode} · ${row.vehicleName}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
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
                    const SizedBox(height: FleetSpace.xs),
                    Text(
                      '${row.licensePlate} · ${row.allocatedQuantity} unit · '
                      'Vol ${quantityText(row.volumeUtilizationPercent)}% · '
                      'Berat ${quantityText(row.weightUtilizationPercent)}% · '
                      '${_formatDate(row.createdAt)}',
                      style: const TextStyle(color: FleetColors.muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: FleetSpace.md),
          ],
      ],
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    return '$d/$m/${local.year}';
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

    return SizedBox(
      width: width,
      child: Material(
        color: selected ? FleetColors.redWash : FleetColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: FleetRadius.panel,
          side: BorderSide(
            color: selected ? FleetColors.red : FleetColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Opacity(
            opacity: disabled ? 0.6 : 1,
            child: Padding(
              padding: const EdgeInsets.all(FleetSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CatalogThumbnail(
                        assetPath: vehicleCatalogAsset(fleet.category),
                        fallbackIcon: Icons.local_shipping_outlined,
                        width: 68,
                        height: 48,
                      ),
                      const SizedBox(width: FleetSpace.sm),
                      Expanded(
                        child: Text(
                          fleet.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      if (hasActiveAllocation)
                        const FleetStatus(
                          'Teralokasi',
                          tone: StatusTone.warning,
                        )
                      else if (fleet.status != 'available')
                        FleetStatus(
                          fleetStatuses[fleet.status] ?? fleet.status,
                          tone: StatusTone.neutral,
                        )
                      else if (selected)
                        const FleetStatus('Dipilih', tone: StatusTone.success),
                    ],
                  ),
                  const SizedBox(height: FleetSpace.xs),
                  Text(
                    '${fleet.code} · ${fleet.text('license_plate')} · '
                    '${vehicleTypes[fleet.category] ?? fleet.category}',
                    style: const TextStyle(color: FleetColors.muted),
                  ),
                  const SizedBox(height: FleetSpace.sm),
                  Text(
                    'Ruang ${quantityText(length, decimals: 0)}×${quantityText(widthCm, decimals: 0)}×${quantityText(height, decimals: 0)} cm · '
                    'Maks ${quantityText(payload)} kg',
                    style: Theme.of(context).textTheme.bodySmall,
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
    final text = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: selectedQty > 0,
          onChanged: (checked) => onChanged(checked == true ? available : 0),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${cargo.name} (${cargo.code})', style: text.titleMedium),
              const SizedBox(height: FleetSpace.xs),
              Text(
                '${quantityText(cargo.number('length_cm'), decimals: 0)}×'
                '${quantityText(cargo.number('width_cm'), decimals: 0)}×'
                '${quantityText(cargo.number('height_cm'), decimals: 0)} cm · '
                '${quantityText(cargo.number('weight_kg'))} kg/unit · '
                'Tersedia $available dari $totalQty unit',
                style: text.bodySmall?.copyWith(color: FleetColors.muted),
              ),
              const SizedBox(height: FleetSpace.xs),
              Wrap(
                spacing: FleetSpace.xs,
                runSpacing: FleetSpace.xs,
                children: [
                  if (cargo.flag('is_fragile'))
                    const FleetStatus('Pecah belah', tone: StatusTone.warning),
                  if (!cargo.flag('is_stackable'))
                    const FleetStatus('Non-tumpuk', tone: StatusTone.neutral),
                  if (!cargo.flag('allow_rotation'))
                    const FleetStatus('Tanpa rotasi', tone: StatusTone.neutral),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: FleetSpace.sm),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Kurangi ${cargo.name}',
              onPressed: selectedQty > 0
                  ? () => onChanged(selectedQty - 1)
                  : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            SizedBox(
              width: 28,
              child: Text(
                selectedQty.toString(),
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Tambah ${cargo.name}',
              onPressed: selectedQty < available
                  ? () => onChanged(selectedQty + 1)
                  : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
      ],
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

  @override
  void didUpdateWidget(covariant _ResultSummarySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.result != widget.result) {
      _selectedPlacementId = null;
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
                for (final unit in result.allocatedUnits) ...[
                  InkWell(
                    borderRadius: FleetRadius.control,
                    onTap: () => setState(
                      () => _selectedPlacementId =
                          _selectedPlacementId == unit.placementId
                          ? null
                          : unit.placementId,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _selectedPlacementId == unit.placementId
                            ? FleetColors.redWash
                            : null,
                        borderRadius: FleetRadius.control,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: FleetSpace.xs,
                          vertical: FleetSpace.xs,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 40,
                              child: Text(
                                '#${unit.loadingOrder}',
                                style: text.labelLarge?.copyWith(
                                  color: FleetColors.red,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${unit.cargoName} (${unit.cargoCode} · unit ${unit.cargoUnitIndex})',
                                    style: text.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '(${unit.positionXCm}, ${unit.positionYCm}, ${unit.positionZCm}) cm · '
                                    '${unit.placedWidthCm}×${unit.placedHeightCm}×${unit.placedLengthCm} cm · '
                                    '${unit.orientation.code} · ${quantityText(unit.weightKg)} kg',
                                    style: text.bodySmall?.copyWith(
                                      color: FleetColors.muted,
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
                  const Divider(height: FleetSpace.md),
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
