import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router/role_routes.dart';
import '../../app/theme/fleet_theme.dart';
import '../../core/widgets/bento_ui.dart';
import '../../core/widgets/ui.dart';
import '../auth/domain/profile.dart';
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

  void _saveProfile() {
    if (!_profileForm.currentState!.validate()) return;
    final phone = _phone.text.trim();
    _run(
      () => widget.auth.saveProfile(
        _name.text.trim(),
        phone.isEmpty ? null : phone,
      ),
      'Profil disimpan.',
    );
  }

  void _savePassword() {
    if (!_passwordForm.currentState!.validate()) return;
    _run(() async {
      await widget.auth.changePassword(_current.text, _password.text);
      if (mounted) {
        _current.clear();
        _password.clear();
        _confirm.clear();
      }
    }, 'Kata sandi diperbarui.');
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
    final initial = profile.fullName.trim().isNotEmpty
        ? profile.fullName.trim().characters.first.toUpperCase()
        : 'F';
    return Scaffold(
      backgroundColor: FleetColors.background,
      appBar: AppBar(
        backgroundColor: FleetColors.background,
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
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Keluar'),
          ),
          const SizedBox(width: FleetSpace.md),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(FleetSpace.lg),
          child: ContentWidth(
            maxWidth: 920,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FleetPhotoHero(
                  photoKey: switch (profile.role) {
                    UserRole.admin => 'dispatch_hub',
                    UserRole.warehouse => 'warehouse_dock',
                    UserRole.driver => 'freight_highway',
                  },
                  label: profile.role.label,
                  title: profile.fullName.isNotEmpty
                      ? profile.fullName
                      : profile.role.label,
                  subtitle: profile.email,
                  minHeight: 156,
                  trailing: CircleAvatar(
                    radius: 30,
                    backgroundColor: FleetColors.redWash,
                    foregroundColor: FleetColors.redDark,
                    child: Text(
                      initial,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(color: FleetColors.redDark),
                    ),
                  ),
                ),
                const SizedBox(height: FleetSpace.lg),
                if (_message case final message?) ...[
                  InlineNotice(message, isError: _error),
                  const SizedBox(height: FleetSpace.lg),
                ],
                if (_busy) const LinearProgressIndicator(),
                LayoutBuilder(
                  builder: (context, box) {
                    final personal = _personalPanel(context);
                    final password = _passwordPanel(context);
                    if (box.maxWidth >= 680) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: personal),
                          const SizedBox(width: FleetSpace.lg),
                          Expanded(child: password),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        personal,
                        const SizedBox(height: FleetSpace.lg),
                        password,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _personalPanel(BuildContext context) => _formPanel(
    context,
    key: _profileForm,
    step: '01',
    title: 'Informasi akun',
    children: [
      TextFormField(
        controller: _name,
        enabled: !_busy,
        decoration: const InputDecoration(labelText: 'Nama lengkap'),
        validator: (value) {
          final length = value?.trim().runes.length ?? 0;
          return length < 1 || length > 100
              ? 'Gunakan 1 sampai 100 karakter.'
              : null;
        },
      ),
      TextFormField(
        controller: _phone,
        enabled: !_busy,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(
          labelText: 'Nomor telepon (opsional)',
        ),
        validator: (value) => (value?.trim().runes.length ?? 0) > 32
            ? 'Maksimal 32 karakter.'
            : null,
      ),
      FilledButton(
        onPressed: _busy ? null : _saveProfile,
        child: const Text('Simpan profil'),
      ),
    ],
  );

  Widget _passwordPanel(BuildContext context) => _formPanel(
    context,
    key: _passwordForm,
    step: '02',
    title: 'Ganti kata sandi',
    children: [
      _passwordField(
        _current,
        'Kata sandi saat ini',
        (value) =>
            value?.isNotEmpty == true ? null : 'Masukkan kata sandi saat ini.',
      ),
      _passwordField(
        _password,
        'Kata sandi baru',
        (value) =>
            (value?.length ?? 0) >= 8 ? null : 'Gunakan minimal 8 karakter.',
      ),
      _passwordField(
        _confirm,
        'Ulangi kata sandi baru',
        (value) => value == _password.text ? null : 'Kata sandi tidak cocok.',
      ),
      OutlinedButton(
        onPressed: _busy ? null : _savePassword,
        child: const Text('Perbarui kata sandi'),
      ),
    ],
  );

  Widget _passwordField(
    TextEditingController controller,
    String label,
    String? Function(String?) validate,
  ) => TextFormField(
    controller: controller,
    enabled: !_busy,
    obscureText: true,
    decoration: InputDecoration(labelText: label),
    validator: validate,
  );

  Widget _formPanel(
    BuildContext context, {
    required GlobalKey<FormState> key,
    required String step,
    required String title,
    required List<Widget> children,
  }) => FleetBentoTile(
    padding: const EdgeInsets.all(FleetSpace.xl),
    child: Form(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FleetSectionHeader(step: step, title: title),
          for (final child in children) ...[
            const SizedBox(height: FleetSpace.lg),
            child,
          ],
        ],
      ),
    ),
  );
}
