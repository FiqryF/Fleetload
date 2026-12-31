import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/bento_ui.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/domain/profile.dart';
import '../data/loading_repository.dart';
import '../domain/loading_models.dart';

class QrScanHistoryScreen extends ConsumerStatefulWidget {
  const QrScanHistoryScreen({
    super.key,
    required this.accountId,
    required this.role,
  });

  final String accountId;
  final UserRole role;

  @override
  ConsumerState<QrScanHistoryScreen> createState() =>
      _QrScanHistoryScreenState();
}

class _QrScanHistoryScreenState extends ConsumerState<QrScanHistoryScreen> {
  String _filter = 'all';

  LoadingScope get _scope => (accountId: widget.accountId, role: widget.role);

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(qrScanLogsProvider(_scope));
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: FleetSpace.sm,
          runSpacing: FleetSpace.sm,
          children: [
            for (final (key, label) in const [
              ('all', 'Semua'),
              ('accepted', 'Diterima'),
              ('rejected', 'Ditolak'),
              ('load', 'Muat'),
              ('unload', 'Bongkar'),
            ])
              FleetFilterPill(
                label: label,
                selected: _filter == key,
                onTap: () => setState(() => _filter = key),
              ),
          ],
        ),
        const SizedBox(height: FleetSpace.lg),
        logsAsync.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: FleetSpace.xxl),
            child: Center(child: BusyIndicator()),
          ),
          error: (error, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InlineNotice(loadingError(error)),
              const SizedBox(height: FleetSpace.md),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(qrScanLogsProvider(_scope)),
                icon: const Icon(Icons.refresh),
                label: const Text('Muat ulang'),
              ),
            ],
          ),
          data: (logs) {
            final filtered = logs.where((l) {
              return switch (_filter) {
                'accepted' => l.accepted,
                'rejected' => !l.accepted,
                'load' => l.scanType == QrScanType.load,
                'unload' => l.scanType == QrScanType.unload,
                _ => true,
              };
            }).toList();

            if (filtered.isEmpty) {
              return EmptyPanel(
                icon: Icons.history,
                title: 'Belum ada riwayat verifikasi QR',
                description: widget.role == UserRole.driver
                    ? 'Riwayat pemindaian bongkar muat pada armada Anda akan dicatat di sini.'
                    : 'Setiap verifikasi QR muat dan bongkar (diterima maupun ditolak) akan tercatat otomatis di sini.',
              );
            }

            return FleetPanel(
              padding: const EdgeInsets.all(FleetSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Log verifikasi (${filtered.length})',
                    style: text.titleMedium,
                  ),
                  const SizedBox(height: FleetSpace.md),
                  for (final log in filtered) ...[
                    _HistoryEntryTile(log: log),
                    const Divider(height: FleetSpace.lg),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _HistoryEntryTile extends StatelessWidget {
  const _HistoryEntryTile({required this.log});
  final QrScanLogEntry log;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = log.scannedAt.toLocal();
    final dd = t.day.toString().padLeft(2, '0');
    final mo = t.month.toString().padLeft(2, '0');
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          log.accepted ? Icons.verified_outlined : Icons.error_outline,
          color: log.accepted ? FleetColors.green : FleetColors.error,
          size: 20,
        ),
        const SizedBox(width: FleetSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: FleetSpace.xs,
                runSpacing: FleetSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${log.scanType.label} · ${log.allocationCode ?? 'Alokasi'}',
                    style: text.titleSmall,
                  ),
                  FleetStatus(
                    log.accepted ? 'Diterima' : 'Ditolak',
                    tone: log.accepted ? StatusTone.success : StatusTone.error,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                log.scannedCode,
                style: text.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '$dd/$mo/${t.year} $hh:$mm · ${log.verificationMethod.label}'
                '${log.rejectionReason != null ? ' · ${qrRejectionLabel(log.rejectionReason)}' : ''}',
                style: text.bodySmall?.copyWith(color: FleetColors.muted),
              ),
              if (log.notes.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(log.notes, style: text.bodySmall),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
