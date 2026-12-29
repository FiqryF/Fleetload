import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/role_routes.dart';
import '../../core/widgets/ui.dart';
import '../auth/presentation/auth_controller.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _profileForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.auth.profile?.fullName);
  late final _phone = TextEditingController(text: widget.auth.profile?.phone);
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _error = false;
  String? _message;

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
      if (mounted) {
        setState(() {
          _message = success;
          _error = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _message = authMessage(e);
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _phone, _current, _password, _confirm]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.auth.profile;
    if (profile == null) return const SizedBox.shrink();
    final typography = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(rolePath(profile.role, 'beranda'));
            }
          },
        ),
        title: const Text('Profil'),
        actions: [
          TextButton.icon(
            onPressed: _busy ? null : widget.auth.signOut,
            icon: const Icon(Icons.logout),
            label: const Text('Keluar'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ContentWidth(
          maxWidth: 540,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(profile.role.label, style: typography.headlineMedium),
              Text(profile.email),
              const SizedBox(height: 22),
              if (_message case final message?) ...[
                InlineNotice(message, isError: _error),
                const SizedBox(height: 14),
              ],
              if (_busy) const LinearProgressIndicator(),
              Form(
                key: _profileForm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _name,
                      enabled: !_busy,
                      decoration: const InputDecoration(
                        labelText: 'Nama lengkap',
                      ),
                      validator: (value) {
                        final length = value?.trim().runes.length ?? 0;
                        return length < 1 || length > 100
                            ? 'Gunakan 1 sampai 100 karakter.'
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _phone,
                      enabled: !_busy,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Nomor telepon (opsional)',
                      ),
                      validator: (value) =>
                          (value?.trim().runes.length ?? 0) > 32
                          ? 'Maksimal 32 karakter.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () {
                              if (_profileForm.currentState!.validate()) {
                                final phone = _phone.text.trim();
                                _run(
                                  () => widget.auth.saveProfile(
                                    _name.text.trim(),
                                    phone.isEmpty ? null : phone,
                                  ),
                                  'Profil disimpan.',
                                );
                              }
                            },
                      child: const Text('Simpan profil'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
              Text('Ganti kata sandi', style: typography.titleLarge),
              const SizedBox(height: 12),
              Form(
                key: _passwordForm,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _current,
                      enabled: !_busy,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Kata sandi saat ini',
                      ),
                      validator: (value) => value?.isNotEmpty == true
                          ? null
                          : 'Masukkan kata sandi saat ini.',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Kata sandi baru',
                      ),
                      validator: (value) => (value?.length ?? 0) >= 8
                          ? null
                          : 'Gunakan minimal 8 karakter.',
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _confirm,
                      enabled: !_busy,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Ulangi kata sandi baru',
                      ),
                      validator: (value) => value == _password.text
                          ? null
                          : 'Kata sandi tidak cocok.',
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () {
                              if (_passwordForm.currentState!.validate()) {
                                _run(() async {
                                  await widget.auth.changePassword(
                                    _current.text,
                                    _password.text,
                                  );
                                  if (mounted) {
                                    _current.clear();
                                    _password.clear();
                                    _confirm.clear();
                                  }
                                }, 'Kata sandi diperbarui.');
                              }
                            },
                      child: const Text('Perbarui kata sandi'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
