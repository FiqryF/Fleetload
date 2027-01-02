import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/ui.dart';
import '../domain/loading_models.dart';
import '../domain/qr_matrix_encoder.dart';
import 'qr_label_export.dart';

/// Crisp vector-rendered ISO/IEC 18004 QR Code with a standard 4-module quiet zone.
class FleetQrCode extends StatelessWidget {
  const FleetQrCode({
    super.key,
    required this.data,
    this.size = 160,
    this.foreground = FleetColors.ink,
    this.background = Colors.white,
  });

  final String data;
  final double size;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final matrix = QrMatrixEncoder.encode(data);
    return Semantics(
      label: 'Kode QR $data',
      image: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: FleetRadius.control,
          border: Border.all(color: FleetColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(
              painter: _QrMatrixPainter(
                matrix: matrix,
                foreground: foreground,
                background: background,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QrMatrixPainter extends CustomPainter {
  const _QrMatrixPainter({
    required this.matrix,
    required this.foreground,
    required this.background,
  });

  final QrMatrix matrix;
  final Color foreground;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    const quietZone = 4;
    final totalModules = matrix.size + quietZone * 2;
    final moduleSize = size.width / totalModules;

    final bgPaint = Paint()..color = background;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final fgPaint = Paint()
      ..color = foreground
      ..isAntiAlias = false;

    for (var y = 0; y < matrix.size; y++) {
      for (var x = 0; x < matrix.size; x++) {
        if (!matrix.isDark(x, y)) continue;
        final left = (x + quietZone) * moduleSize;
        final top = (y + quietZone) * moduleSize;
        canvas.drawRect(
          Rect.fromLTWH(left, top, moduleSize + 0.05, moduleSize + 0.05),
          fgPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrMatrixPainter oldDelegate) =>
      oldDelegate.matrix != matrix ||
      oldDelegate.foreground != foreground ||
      oldDelegate.background != background;
}

/// Modal label dialog displaying a scannable QR code for a cargo record or
/// a specific allocated cargo unit.
class QrLabelDialog extends StatelessWidget {
  const QrLabelDialog({
    super.key,
    required this.title,
    required this.subtitle,
    required this.qrData,
    this.loadingOrder,
    this.status,
    this.isFragile = false,
    this.isStackable = true,
    this.dimensionsLabel,
    this.positionLabel,
  });

  final String title;
  final String subtitle;
  final String qrData;
  final int? loadingOrder;
  final UnitLoadingStatus? status;
  final bool isFragile;
  final bool isStackable;
  final String? dimensionsLabel;
  final String? positionLabel;

  Future<void> _export(BuildContext context, {required bool print}) async {
    final label = (
      title: title,
      subtitle: subtitle,
      code: qrData,
      handling: [
        if (isFragile) 'Pecah belah',
        if (!isStackable) 'Jangan ditumpuk',
      ].join(' / '),
    );
    try {
      if (print) {
        await printQrLabels([label]);
      } else {
        await downloadQrPng(label);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Label belum bisa diekspor. Coba lagi.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 420),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      scrollable: true,
      title: Row(
        children: [
          if (loadingOrder != null) ...[
            DecoratedBox(
              decoration: const BoxDecoration(
                color: FleetColors.redDark,
                borderRadius: FleetRadius.control,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: FleetSpace.sm,
                  vertical: 4,
                ),
                child: Text(
                  '#$loadingOrder',
                  style: text.labelMedium?.copyWith(color: Colors.white),
                ),
              ),
            ),
            const SizedBox(width: FleetSpace.sm),
          ],
          Expanded(child: Text(title, style: text.titleLarge)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: FleetColors.muted),
          ),
          const SizedBox(height: FleetSpace.lg),
          FleetQrCode(data: qrData, size: 196),
          const SizedBox(height: FleetSpace.md),
          SelectableText(
            qrData,
            textAlign: TextAlign.center,
            style: text.labelMedium?.copyWith(
              color: FleetColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (status != null || isFragile || !isStackable) ...[
            const SizedBox(height: FleetSpace.md),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: FleetSpace.xs,
              runSpacing: FleetSpace.xs,
              children: [
                if (status != null)
                  FleetStatus(
                    status!.label,
                    tone: switch (status!) {
                      UnitLoadingStatus.pending => StatusTone.neutral,
                      UnitLoadingStatus.loaded => StatusTone.warning,
                      UnitLoadingStatus.unloaded => StatusTone.success,
                    },
                  ),
                if (isFragile)
                  const FleetStatus('Pecah belah', tone: StatusTone.warning),
                if (!isStackable)
                  const FleetStatus('Jangan ditumpuk', tone: StatusTone.error),
              ],
            ),
          ],
          if (dimensionsLabel != null || positionLabel != null) ...[
            const SizedBox(height: FleetSpace.md),
            DecoratedBox(
              decoration: BoxDecoration(
                color: FleetColors.background,
                borderRadius: FleetRadius.control,
              ),
              child: Padding(
                padding: const EdgeInsets.all(FleetSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (dimensionsLabel != null)
                      Text(
                        'Dimensi: $dimensionsLabel',
                        style: text.bodySmall?.copyWith(color: FleetColors.ink),
                      ),
                    if (positionLabel != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Posisi 3D: $positionLabel',
                        style: text.bodySmall?.copyWith(
                          color: FleetColors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _export(context, print: false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                      ),
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Unduh PNG', maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _export(context, print: true),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                      ),
                      icon: const Icon(Icons.print_outlined, size: 16),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Cetak', maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: qrData));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Kode QR disalin ke clipboard.'),
                            ),
                          );
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 10,
                        ),
                      ),
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Salin kode', maxLines: 1),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: FleetSpace.sm),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Tutup'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
