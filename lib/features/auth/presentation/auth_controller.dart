import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/auth_repository.dart';
import '../domain/profile.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => throw StateError('Autentikasi belum dikonfigurasi.'),
);

final authControllerProvider = Provider<AuthController>((ref) {
  final controller = AuthController(ref.watch(authRepositoryProvider));
  ref.onDispose(controller.dispose);
  return controller;
});

class AuthController extends ChangeNotifier {
  AuthController(this._repository) {
    _subscription = _repository.changes.listen(
      _authChanged,
      onError: _authFailed,
    );
    unawaited(revalidate());
  }

  final AuthRepository _repository;
  late final StreamSubscription<AuthChangeEvent> _subscription;
  Profile? profile;
  String? error;
  bool restoring = true;
  bool busy = false;
  bool _disposed = false;
  int _revision = 0;

  Future<void> revalidate() async {
    if (busy || _disposed) return;
    final revision = ++_revision;
    final id = _repository.userId;
    try {
      final activeProfile = id == null ? null : await _repository.profile(id);
      if (_disposed || revision != _revision || _repository.userId != id) {
        return;
      }
      profile = activeProfile?.isActive == true ? activeProfile : null;
      error = id == null || profile != null ? null : _inactiveMessage;
    } catch (e) {
      if (_disposed || revision != _revision) return;
      profile = null;
      error = authMessage(e);
    } finally {
      if (!_disposed && revision == _revision) {
        restoring = false;
        notifyListeners();
      }
    }
  }

  static const _inactiveMessage = 'Akun belum aktif. Hubungi admin FleetLoad.';

  void _authChanged(AuthChangeEvent event) {
    if (event == AuthChangeEvent.signedOut && !busy) {
      ++_revision;
      profile = null;
      error = null;
      restoring = false;
      notifyListeners();
    } else if (event == AuthChangeEvent.signedIn ||
        event == AuthChangeEvent.tokenRefreshed ||
        event == AuthChangeEvent.initialSession) {
      unawaited(revalidate());
    }
  }

  void _authFailed(Object failure) {
    if (_disposed || busy) return;
    ++_revision;
    restoring = false;
    profile = null;
    error = authMessage(failure);
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    if (busy || restoring) return;
    ++_revision;
    profile = null;
    error = null;
    busy = true;
    notifyListeners();
    try {
      await _repository.signIn(email, password);
      final id = _repository.userId;
      final candidate = id == null ? null : await _repository.profile(id);
      if (candidate?.isActive != true) {
        error = _inactiveMessage;
        await _repository.signOut();
      } else if (_repository.userId == id) {
        profile = candidate;
      }
    } catch (e) {
      error ??= authMessage(e);
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> signOut() async {
    if (busy) return;
    busy = true;
    ++_revision;
    profile = null;
    error = null;
    notifyListeners();
    try {
      await _repository.signOut();
    } catch (e) {
      error = authMessage(e);
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> saveProfile(String name, String? phone) async {
    final id = profile?.id;
    if (id == null) throw StateError('Sesi berakhir.');
    final updated = await _repository.saveProfile(id, name, phone);
    if (_disposed || profile?.id != id || _repository.userId != id) return;
    profile = updated.isActive ? updated : null;
    notifyListeners();
  }

  Future<void> changePassword(String current, String password) async {
    if (profile == null) throw StateError('Sesi berakhir.');
    await _repository.changePassword(current, password);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}

String authMessage(Object error) {
  if (error is AuthRetryableFetchException ||
      error is http.ClientException ||
      error is TimeoutException) {
    return 'Koneksi bermasalah. Periksa jaringan dan coba lagi.';
  }
  if (error is AuthException) {
    return switch (error.code) {
      'invalid_credentials' => 'Email atau kata sandi salah.',
      'weak_password' => 'Kata sandi baru belum memenuhi aturan keamanan.',
      'same_password' => 'Gunakan kata sandi yang berbeda dari sebelumnya.',
      'reauthentication_needed' => 'Masuk kembali untuk mengganti kata sandi.',
      'over_request_rate_limit' =>
        'Terlalu banyak percobaan. Coba lagi sebentar.',
      _ => 'Autentikasi gagal. Coba lagi atau hubungi admin.',
    };
  }
  return 'Permintaan gagal. Coba lagi atau hubungi admin.';
}
