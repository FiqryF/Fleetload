import 'package:material_ui/material_ui.dart';

import '../../features/auth/domain/profile.dart';

class RoleTab {
  const RoleTab(this.segment, this.label, this.icon, [IconData? activeIcon])
      : activeIcon = activeIcon ?? icon;

  final String segment;
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

const roleTabs = <UserRole, List<RoleTab>>{
  UserRole.admin: [
    RoleTab('beranda', 'Beranda', Icons.home_outlined, Icons.home_rounded),
    RoleTab(
      'armada',
      'Armada',
      Icons.local_shipping_outlined,
      Icons.local_shipping_rounded,
    ),
    RoleTab(
      'alokasi',
      'Alokasi',
      Icons.view_in_ar_outlined,
      Icons.view_in_ar_rounded,
    ),
    RoleTab('distribusi', 'Distribusi', Icons.route_outlined, Icons.route_rounded),
    RoleTab(
      'laporan',
      'Laporan',
      Icons.insert_chart_outlined_rounded,
      Icons.insert_chart_rounded,
    ),
  ],
  UserRole.warehouse: [
    RoleTab('beranda', 'Beranda', Icons.home_outlined, Icons.home_rounded),
    RoleTab(
      'muatan',
      'Muatan',
      Icons.inventory_2_outlined,
      Icons.inventory_2_rounded,
    ),
    RoleTab(
      'alokasi',
      'Alokasi',
      Icons.view_in_ar_outlined,
      Icons.view_in_ar_rounded,
    ),
    RoleTab(
      'loading',
      'Loading',
      Icons.qr_code_scanner_outlined,
      Icons.qr_code_2_rounded,
    ),
    RoleTab(
      'riwayat',
      'Riwayat',
      Icons.watch_later_outlined,
      Icons.watch_later_rounded,
    ),
  ],
  UserRole.driver: [
    RoleTab('beranda', 'Beranda', Icons.home_outlined, Icons.home_rounded),
    RoleTab(
      'tugas',
      'Tugas',
      Icons.assignment_outlined,
      Icons.assignment_rounded,
    ),
    RoleTab(
      'muatan',
      'Muatan',
      Icons.inventory_2_outlined,
      Icons.inventory_2_rounded,
    ),
    RoleTab('peta', 'Peta', Icons.map_outlined, Icons.map_rounded),
    RoleTab(
      'riwayat',
      'Riwayat',
      Icons.watch_later_outlined,
      Icons.watch_later_rounded,
    ),
  ],
};

const secondaryRoleTabs = <UserRole, List<RoleTab>>{
  UserRole.admin: [
    RoleTab(
      'muatan',
      'Muatan',
      Icons.inventory_2_outlined,
      Icons.inventory_2_rounded,
    ),
    RoleTab(
      'loading',
      'QR Loading',
      Icons.qr_code_scanner_outlined,
      Icons.qr_code_2_rounded,
    ),
    RoleTab(
      'visualisasi',
      'Pratinjau 3D',
      Icons.view_in_ar_outlined,
      Icons.view_in_ar_rounded,
    ),
  ],
  UserRole.warehouse: [
    RoleTab(
      'armada',
      'Armada',
      Icons.local_shipping_outlined,
      Icons.local_shipping_rounded,
    ),
    RoleTab(
      'pengiriman',
      'Pengiriman',
      Icons.route_outlined,
      Icons.route_rounded,
    ),
    RoleTab(
      'riwayat-qr',
      'Riwayat QR',
      Icons.qr_code_outlined,
      Icons.qr_code_rounded,
    ),
    RoleTab(
      'visualisasi',
      'Pratinjau 3D',
      Icons.view_in_ar_outlined,
      Icons.view_in_ar_rounded,
    ),
  ],
  UserRole.driver: [
    RoleTab(
      'armada',
      'Armada saya',
      Icons.local_shipping_outlined,
      Icons.local_shipping_rounded,
    ),
    RoleTab(
      'riwayat-qr',
      'Riwayat QR',
      Icons.qr_code_outlined,
      Icons.qr_code_rounded,
    ),
    RoleTab(
      'unloading',
      'Progres muatan',
      Icons.qr_code_scanner_outlined,
      Icons.qr_code_2_rounded,
    ),
    RoleTab(
      'visualisasi',
      'Katalog 3D',
      Icons.view_in_ar_outlined,
      Icons.view_in_ar_rounded,
    ),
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
  final transition =
      path == '/selamat-datang' || path == '/masuk' || path == '/memuat';
  final nextPath = transition ? uri.queryParameters['lanjut'] : path;
  final role = profile?.isActive == true ? profile!.role : null;

  String transitionTo(String destination) => Uri(
    path: destination,
    queryParameters:
        nextPath == null || nextPath == '/' || nextPath == '/selamat-datang'
        ? null
        : {'lanjut': nextPath},
  ).toString();

  if (restoring) return path == '/memuat' ? null : transitionTo('/memuat');
  if (role == null) {
    if (path == '/masuk' || path == '/selamat-datang') return null;
    if (nextPath != null &&
        nextPath != '/' &&
        nextPath != '/selamat-datang') {
      return transitionTo('/masuk');
    }
    return '/selamat-datang';
  }
  if (transition || !_allowedPath(role, path)) {
    return nextPath != null && _allowedPath(role, nextPath)
        ? nextPath
        : rolePath(role, 'beranda');
  }
  return null;
}
