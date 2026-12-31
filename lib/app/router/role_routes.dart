import 'package:material_ui/material_ui.dart';

import '../../features/auth/domain/profile.dart';

class RoleTab {
  const RoleTab(this.segment, this.label, this.icon);

  final String segment;
  final String label;
  final IconData icon;
}

const roleTabs = <UserRole, List<RoleTab>>{
  UserRole.admin: [
    RoleTab('beranda', 'Beranda', Icons.home_outlined),
    RoleTab('armada', 'Armada', Icons.local_shipping_outlined),
    RoleTab('alokasi', 'Alokasi', Icons.view_in_ar_outlined),
    RoleTab('distribusi', 'Distribusi', Icons.route_outlined),
    RoleTab('laporan', 'Laporan', Icons.assessment_outlined),
  ],
  UserRole.warehouse: [
    RoleTab('beranda', 'Beranda', Icons.home_outlined),
    RoleTab('muatan', 'Muatan', Icons.inventory_2_outlined),
    RoleTab('alokasi', 'Alokasi', Icons.view_in_ar_outlined),
    RoleTab('loading', 'Loading', Icons.qr_code_scanner_outlined),
    RoleTab('riwayat', 'Riwayat', Icons.history),
  ],
  UserRole.driver: [
    RoleTab('beranda', 'Beranda', Icons.home_outlined),
    RoleTab('tugas', 'Tugas', Icons.assignment_outlined),
    RoleTab('muatan', 'Muatan', Icons.inventory_2_outlined),
    RoleTab('peta', 'Peta', Icons.map_outlined),
    RoleTab('riwayat', 'Riwayat', Icons.history),
  ],
};

const secondaryRoleTabs = <UserRole, List<RoleTab>>{
  UserRole.admin: [
    RoleTab('muatan', 'Muatan', Icons.inventory_2_outlined),
    RoleTab('loading', 'QR Loading', Icons.qr_code_scanner_outlined),
    RoleTab('visualisasi', 'Pratinjau 3D', Icons.view_in_ar_outlined),
  ],
  UserRole.warehouse: [
    RoleTab('armada', 'Armada', Icons.local_shipping_outlined),
    RoleTab('pengiriman', 'Pengiriman', Icons.route_outlined),
    RoleTab('riwayat-qr', 'Riwayat QR', Icons.qr_code_outlined),
    RoleTab('visualisasi', 'Pratinjau 3D', Icons.view_in_ar_outlined),
  ],
  UserRole.driver: [
    RoleTab('armada', 'Armada saya', Icons.local_shipping_outlined),
    RoleTab('riwayat-qr', 'Riwayat QR', Icons.qr_code_outlined),
    RoleTab('unloading', 'Progres muatan', Icons.qr_code_scanner_outlined),
    RoleTab('visualisasi', 'Katalog 3D', Icons.view_in_ar_outlined),
  ],
};

String rolePath(UserRole role, String segment) => '/${role.value}/$segment';

bool isViewerTab(UserRole role, String segment) => segment == 'visualisasi';

bool _allowedPath(UserRole role, String path) =>
    path == '/profil' ||
    [
      ...roleTabs[role]!,
      ...secondaryRoleTabs[role]!,
    ].any((tab) => path == rolePath(role, tab.segment));

String? routeRedirect({
  required Uri uri,
  required bool restoring,
  required Profile? profile,
}) {
  final path = uri.path;
  final transition = path == '/masuk' || path == '/memuat';
  final nextPath = transition ? uri.queryParameters['lanjut'] : path;
  final role = profile?.isActive == true ? profile!.role : null;

  String transitionTo(String destination) => Uri(
    path: destination,
    queryParameters: nextPath == null || nextPath == '/'
        ? null
        : {'lanjut': nextPath},
  ).toString();

  if (restoring) return path == '/memuat' ? null : transitionTo('/memuat');
  if (role == null) return path == '/masuk' ? null : transitionTo('/masuk');
  if (transition || !_allowedPath(role, path)) {
    return nextPath != null && _allowedPath(role, nextPath)
        ? nextPath
        : rolePath(role, 'beranda');
  }
  return null;
}
