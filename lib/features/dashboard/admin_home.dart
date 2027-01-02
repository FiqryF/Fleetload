import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../auth/domain/profile.dart';
import '../auth/presentation/auth_controller.dart';
import 'operational_dashboard.dart';

String _firstNameGreeting(String? fullName) {
  final trimmed = (fullName ?? '').trim();
  if (trimmed.isEmpty) return 'Halo, Tim FleetLoad';
  final first = trimmed.split(RegExp(r'\s+')).first;
  return 'Halo, $first';
}

class AdminHome extends ConsumerWidget {
  const AdminHome({
    super.key,
    required this.accountId,
    this.fullBleedTop = false,
  });

  final String? accountId;
  final bool fullBleedTop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final profile = ref.watch(authControllerProvider).profile;
    final hero = FleetReferenceHero(
      photoKey: 'dispatch_hub',
      fullBleedTop: fullBleedTop,
      minHeight: fullBleedTop ? 214 : 206,
      topLeading: Text(
        _firstNameGreeting(profile?.fullName),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text.titleMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      topActions: [
        if (fullBleedTop)
          FleetHeroAction(
            icon: Icons.person_outline,
            tooltip: 'Profil',
            onTap: () => context.push('/profil'),
          ),
      ],
      subtitle: 'Admin Logistik',
      title: 'Ringkasan operasi',
      caption:
          'Pantau kesiapan armada, muatan menunggu, dan alokasi aktif dalam satu layar.',
    );

    final quickAccess = Row(
      children: [
        Expanded(
          child: FleetQuickAccessTile(
            icon: Icons.inventory_2_outlined,
            label: 'Muatan',
            subtitle: 'Inventaris & QR',
            onTap: () => context.push(rolePath(UserRole.admin, 'muatan')),
          ),
        ),
        const SizedBox(width: FleetSpace.sm),
        Expanded(
          child: FleetQuickAccessTile(
            icon: Icons.qr_code_scanner_outlined,
            label: 'QR Loading',
            subtitle: 'Muat & bongkar',
            onTap: () => context.push(rolePath(UserRole.admin, 'loading')),
          ),
        ),
      ],
    );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        quickAccess,
        const SizedBox(height: FleetSpace.lg),
        OperationalDashboard(accountId: accountId, role: UserRole.admin),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        Padding(
          padding: fullBleedTop
              ? const EdgeInsets.fromLTRB(
                  FleetSpace.lg,
                  FleetSpace.lg,
                  FleetSpace.lg,
                  FleetSpace.xl,
                )
              : const EdgeInsets.only(top: FleetSpace.lg),
          child: body,
        ),
      ],
    );
  }
}
