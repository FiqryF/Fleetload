import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:fleetload/app/app.dart';
import 'package:fleetload/app/router/role_routes.dart';
import 'package:fleetload/core/config/backend_config.dart';
import 'package:fleetload/core/services/connectivity.dart';
import 'package:fleetload/features/auth/data/auth_repository.dart';
import 'package:fleetload/features/auth/domain/profile.dart';
import 'package:fleetload/features/auth/presentation/auth_controller.dart';
import 'package:fleetload/features/inventory/inventory_data.dart';
import 'package:fleetload/features/reporting/reporting_data.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/inventory_fixture.dart';

class FakeAuth implements AuthRepository {
  FakeAuth(this.account, {this.userId, this.failure});

  final Profile account;
  final Object? failure;
  final events = StreamController<AuthChangeEvent>.broadcast();
  String? savedName;
  String? newPassword;

  @override
  String? userId;
  @override
  Stream<AuthChangeEvent> get changes => events.stream;

  @override
  Future<Profile?> profile(String id) async =>
      id == account.id ? account : null;

  @override
  Future<void> signIn(String email, String password) async {
    if (failure case final error?) throw error;
    userId = account.id;
    events.add(AuthChangeEvent.signedIn);
  }

  @override
  Future<void> signOut() async {
    userId = null;
    events.add(AuthChangeEvent.signedOut);
  }

  @override
  Future<void> changePassword(String currentPassword, String password) async {
    newPassword = password;
  }

  @override
  Future<Profile> saveProfile(String id, String name, String? phone) async {
    savedName = name;
    return Profile(
      id: id,
      fullName: name,
      email: account.email,
      role: account.role,
      isActive: account.isActive,
      phone: phone,
    );
  }
}

Profile account(UserRole role, {bool active = true}) => Profile(
  id: 'account',
  fullName: 'Operator FleetLoad',
  email: 'operator@fleetload.example',
  role: role,
  isActive: active,
);

Future<void> mount(
  WidgetTester tester,
  FakeAuth fake, {
  double width = 390,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 820);
  addTearDown(tester.view.reset);
  addTearDown(fake.events.close);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(fake),
        inventoryRepositoryProvider.overrideWithValue(
          InventoryFixture(fake.account.role),
        ),
        dashboardProvider.overrideWith(
          (ref, scope) async => {
            'fleet': {'available': 1},
            'shipments': {'completed': 2},
            'cargo': {'pending': 3},
          },
        ),
        connectivityProvider.overrideWith(
          (ref) => Stream.value([ConnectivityResult.wifi]),
        ),
      ],
      child: const FleetLoadApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> submit(WidgetTester tester) async {
  if (find.text('Login').evaluate().isNotEmpty) {
    await tester.ensureVisible(find.text('Login'));
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();
  }
  await tester.enterText(
    find.byType(TextFormField).at(0),
    'operator@fleetload.example',
  );
  await tester.enterText(find.byType(TextFormField).at(1), 'local-test-value');
  await tester.tap(find.text('Masuk'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'first open shows welcome animation with logo, greeting, and login button',
    (tester) async {
      for (final width in [390.0, 1440.0]) {
        await mount(tester, FakeAuth(account(UserRole.admin)), width: width);
        expect(find.text('Selamat datang'), findsOneWidget);
        expect(find.text('Login'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Login'));
        await tester.pumpAndSettle();
        expect(find.text('Masuk ke FleetLoad'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('welcome opening video falls back cleanly to reveal without errors', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 820);
    addTearDown(tester.view.reset);
    final fake = FakeAuth(account(UserRole.admin));
    addTearDown(fake.events.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(fake),
          inventoryRepositoryProvider.overrideWithValue(
            InventoryFixture(fake.account.role),
          ),
          dashboardProvider.overrideWith(
            (ref, scope) async => {
              'fleet': {'available': 1},
              'shipments': {'completed': 2},
              'cargo': {'pending': 3},
            },
          ),
          connectivityProvider.overrideWith(
            (ref) => Stream.value([ConnectivityResult.wifi]),
          ),
        ],
        child: const FleetLoadApp(),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey('fleetload-opening-video')), findsNothing);
    expect(find.text('Selamat datang'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('login controls have labels and Android touch targets', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await mount(tester, FakeAuth(account(UserRole.admin)), width: 360);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.text('Login'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('admin dock stays reachable with large text', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(
        tester,
        FakeAuth(account(UserRole.admin), userId: 'account'),
        width: 360,
      );
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      final dock = tester
          .widget<Scaffold>(find.byType(Scaffold).first)
          .bottomNavigationBar!;
      final distribution = find.descendant(
        of: find.byWidget(dock),
        matching: find.text('Distribusi'),
      );
      expect(distribution.hitTestable(), findsOneWidget);
      final label = tester.renderObject<RenderParagraph>(distribution);
      expect(label.didExceedMaxLines, isFalse);
    } finally {
      semantics.dispose();
    }
  });

  test('configuration rejects missing settings and privileged keys', () {
    expect(() => BackendConfig.parse('', '', ''), throwsFormatException);
    expect(
      () => BackendConfig.parse(
        'https://test.supabase.co',
        'sb_secret_local_test_only',
        '',
      ),
      throwsFormatException,
    );
    expect(
      () => BackendConfig.parse(
        'https://test.supabase.co',
        '',
        'header.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.signature',
      ),
      throwsFormatException,
    );
    expect(
      BackendConfig.parse(
        'https://test.supabase.co',
        '',
        'header.eyJyb2xlIjoiYW5vbiJ9.signature',
      ).url,
      'https://test.supabase.co',
    );
  });

  test('route guards preserve same-role deep links and block anonymous or cross-role access', () {
    expect(
      routeRedirect(uri: Uri.parse('/'), restoring: false, profile: null),
      '/selamat-datang',
    );
    expect(
      routeRedirect(
        uri: Uri.parse('/selamat-datang'),
        restoring: false,
        profile: account(UserRole.admin),
      ),
      '/admin/beranda',
    );
    final uri = Uri.parse('/driver/tugas');
    final pending = routeRedirect(uri: uri, restoring: true, profile: null)!;
    final signIn = routeRedirect(
      uri: Uri.parse(pending),
      restoring: false,
      profile: null,
    )!;
    expect(Uri.parse(signIn).path, '/masuk');
    expect(Uri.parse(signIn).queryParameters['lanjut'], uri.path);
    for (final (role, path) in [
      (UserRole.admin, '/admin/muatan'),
      (UserRole.warehouse, '/warehouse_staff/armada'),
      (UserRole.driver, '/driver/visualisasi'),
    ]) {
      expect(
        routeRedirect(
          uri: Uri.parse(path),
          restoring: false,
          profile: account(role),
        ),
        isNull,
      );
    }
    expect(
      routeRedirect(
        uri: Uri.parse('/admin/muatan'),
        restoring: false,
        profile: account(UserRole.driver),
      ),
      '/driver/beranda',
    );
    expect(
      routeRedirect(
        uri: Uri.parse(signIn),
        restoring: false,
        profile: account(UserRole.driver),
      ),
      uri.path,
    );
    expect(
      routeRedirect(
        uri: uri,
        restoring: false,
        profile: account(UserRole.admin),
      ),
      '/admin/beranda',
    );
    expect(
      routeRedirect(
        uri: uri,
        restoring: false,
        profile: account(UserRole.driver, active: false),
      ),
      startsWith('/masuk'),
    );
    expect(
      routeRedirect(
        uri: Uri.parse('/masuk?lanjut=https://example.org'),
        restoring: false,
        profile: account(UserRole.driver),
      ),
      '/driver/beranda',
    );
  });

  for (final role in UserRole.values) {
    testWidgets('login opens ${role.label} with the correct dock', (
      tester,
    ) async {
      await mount(
        tester,
        FakeAuth(account(role)),
        width: role == UserRole.admin ? 1200 : 390,
      );
      await submit(tester);
      expect(find.text(role.label), findsOneWidget);
      final overview = switch (role) {
        UserRole.admin => 'Armada aktif',
        UserRole.warehouse => 'Armada tersedia',
        UserRole.driver => 'Perjalanan aktif',
      };
      expect(find.text(overview), findsOneWidget);
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      final dock = find.byWidget(scaffold.bottomNavigationBar!);
      final viewportHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(tester.getTopLeft(dock).dy, greaterThan(viewportHeight - 120));
      expect(
        tester.getTopLeft(find.text(overview)).dy,
        lessThan(tester.getTopLeft(dock).dy),
      );
      for (final tab in roleTabs[role]!) {
        expect(find.text(tab.label), findsWidgets);
      }
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      final other = role == UserRole.admin ? UserRole.driver : UserRole.admin;
      router.go(rolePath(other, 'beranda'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, rolePath(role, 'beranda'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('restores the saved session and logout protects routes again', (
    tester,
  ) async {
    final fake = FakeAuth(account(UserRole.admin), userId: 'account');
    await mount(tester, fake);
    expect(find.text('Admin Logistik'), findsOneWidget);
    await tester.tap(find.byTooltip('Profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(fake.userId, isNull);
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/admin/armada');
    await tester.pumpAndSettle();
    expect(router.state.uri.path, '/masuk');
  });

  testWidgets('inactive accounts see feedback and do not retain a session', (
    tester,
  ) async {
    final fake = FakeAuth(account(UserRole.driver, active: false));
    await mount(tester, fake);
    await submit(tester);
    expect(
      find.text('Akun belum aktif. Hubungi admin FleetLoad.'),
      findsOneWidget,
    );
    expect(fake.userId, isNull);
  });

  testWidgets(
    'incorrect password and network failures have separate messages',
    (tester) async {
      final failures = {
        const AuthException('Induced failure', code: 'invalid_credentials'):
            'Email atau kata sandi salah.',
        ClientException('Induced failure'):
            'Koneksi bermasalah. Periksa jaringan dan coba lagi.',
      };
      for (final entry in failures.entries) {
        await mount(
          tester,
          FakeAuth(account(UserRole.warehouse), failure: entry.key),
        );
        await submit(tester);
        expect(find.text(entry.value), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'profile form updates permitted fields and changes authenticated password',
    (tester) async {
      final fake = FakeAuth(account(UserRole.warehouse), userId: 'account');
      await mount(tester, fake, width: 1024);
      await tester.tap(find.byTooltip('Profil'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama lengkap'),
        'Nama Baru',
      );
      await tester.tap(find.text('Simpan profil'));
      await tester.pumpAndSettle();
      expect(fake.savedName, 'Nama Baru');
      for (final field in {
        'Kata sandi saat ini': 'current-local-value',
        'Kata sandi baru': 'new-local-value',
        'Ulangi kata sandi baru': 'new-local-value',
      }.entries) {
        final finder = find.widgetWithText(TextFormField, field.key);
        await tester.ensureVisible(finder);
        await tester.enterText(finder, field.value);
      }
      await tester.ensureVisible(find.text('Perbarui kata sandi'));
      await tester.tap(find.text('Perbarui kata sandi'));
      await tester.pumpAndSettle();
      expect(fake.newPassword, 'new-local-value');
    },
  );
}
