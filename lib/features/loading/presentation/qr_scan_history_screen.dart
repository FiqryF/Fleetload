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
  bool _showAllLogs = false;

  LoadingScope get _scope => (accountId: widget.accountId, role: widget.role);

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(qrScanLogsProvider(_scope));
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
                ('accepted', 'Diterima'),
                ('rejected', 'Ditolak'),
                ('load', 'Muat'),
                ('unload', 'Bongkar'),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: FleetSpace.sm),
                FleetFilterPill(
                  label: entry.$2,
                  selected: _filter == entry.$1,
                  onTap: () => setState(() {
                    _filter = entry.$1;
                    _showAllLogs = false;
                  }),
                ),
              ],
            ],
          ),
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

            final visibleLogs = _showAllLogs || filtered.length <= 10
                ? filtered
                : filtered.take(10).toList(growable: false);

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
                  for (var i = 0; i < visibleLogs.length; i++) ...[
                    if (i > 0) const SizedBox(height: FleetSpace.xs),
                    _HistoryEntryTile(log: visibleLogs[i]),
                  ],
                  if (filtered.length > 10) ...[
                    const SizedBox(height: FleetSpace.md),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => _showAllLogs = !_showAllLogs),
                        icon: Icon(
                          _showAllLogs
                              ? Icons.expand_less_rounded
                              : Icons.expand_more_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _showAllLogs
                              ? 'Ringkas (10 teratas)'
                              : 'Tampilkan semua (${filtered.length} log)',
                        ),
                      ),
                    ),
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

  String _shortCode(String code) {
    if (code.length <= 24) return code;
    return '${code.substring(0, 14)}…${code.substring(code.length - 6)}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9F6),
        borderRadius: FleetRadius.control,
        border: Border.all(color: const Color(0xFFECE9E3)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                log.accepted ? Icons.verified_outlined : Icons.error_outline,
                color: FleetColors.red,
                size: 19,
              ),
            ),
            const SizedBox(width: FleetSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          '${log.scanType.label} · ${log.allocationCode ?? 'Alokasi'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: FleetSpace.xs),
                      FleetStatus(
                        log.accepted ? 'Diterima' : 'Ditolak',
                        tone: log.accepted
                            ? StatusTone.success
                            : StatusTone.error,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _shortCode(log.scannedCode),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelSmall?.copyWith(
                      color: FleetColors.inkSoft,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatIdDate(log.scannedAt)} · ${log.verificationMethod.label}'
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
        ),
      ),
    );
  }
}
