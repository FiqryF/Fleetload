import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/bento_ui.dart';
import '../../../core/widgets/dispatch_art.dart';
import '../../../core/widgets/ui.dart';
import 'auth_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  final AuthController auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;

  void _submit() {
    if (!widget.auth.busy && _form.currentState!.validate()) {
      FocusScope.of(context).unfocus();
      widget.auth.signIn(_email.text.trim(), _password.text);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      backgroundColor: FleetColors.background,
      body: wide ? _desktopBody(context) : _mobileBody(context),
    );
  }

  Widget _desktopBody(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: FleetSpace.xxl,
          vertical: FleetSpace.xl,
        ),
        child: ContentWidth(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 6,
                child: _loginHero(context, fullBleedTop: false),
              ),
              const SizedBox(width: FleetSpace.xl),
              Expanded(
                flex: 4,
                child: ContentWidth(
                  maxWidth: 420,
                  child: _formPanel(context),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _mobileBody(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _loginHero(context, fullBleedTop: true),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            FleetSpace.lg,
            FleetSpace.lg,
            FleetSpace.lg,
            FleetSpace.xl,
          ),
          child: ContentWidth(
            maxWidth: 520,
            child: _formPanel(context),
          ),
        ),
      ],
    ),
  );

  Widget _loginHero(BuildContext context, {required bool fullBleedTop}) =>
      FleetReferenceHero(
        photoKey: 'dispatch_hub',
        fullBleedTop: fullBleedTop,
        minHeight: fullBleedTop ? 236 : 440,
        topLeading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: FleetColors.redWash,
                borderRadius: BorderRadius.all(Radius.circular(10)),
              ),
              child: Padding(
                padding: EdgeInsets.all(6),
                child: FleetEmblem(width: 20),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'FleetLoad',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        subtitle: 'Sistem Operasi Logistik',
        title: 'Satu ruang untuk\noperasi logistik.',
        caption: fullBleedTop
            ? 'Alokasi muatan 3D, verifikasi QR gudang, dan pantauan distribusi armada.'
            : 'Alokasi muatan 3D, audit QR gudang, dan pantauan distribusi armada dalam satu alur kerja.',
      );

  Widget _formPanel(BuildContext context) => FleetBentoTile(
    padding: const EdgeInsets.all(FleetSpace.xl),
    borderRadius: FleetRadius.hero,
    child: ListenableBuilder(
      listenable: widget.auth,
      builder: (context, child) => AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Masuk ke FleetLoad',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: FleetSpace.xs),
              const Text(
                'Gunakan akun operasional yang diberikan admin.',
                style: TextStyle(color: FleetColors.muted),
              ),
              const SizedBox(height: FleetSpace.xl),
              if (widget.auth.error case final message?) ...[
                InlineNotice(message),
                const SizedBox(height: FleetSpace.lg),
              ],
              TextFormField(
                controller: _email,
                enabled: !widget.auth.busy,
                autofillHints: const [AutofillHints.username],
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                validator: (value) =>
                    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                        .hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Masukkan alamat email yang valid.',
              ),
              const SizedBox(height: FleetSpace.md),
              TextFormField(
                controller: _password,
                enabled: !widget.auth.busy,
                obscureText: _hide,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Kata sandi',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _hide = !_hide),
                    tooltip: _hide
                        ? 'Tampilkan kata sandi'
                        : 'Sembunyikan kata sandi',
                    icon: Icon(
                      _hide
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) => value == null || value.isEmpty
                    ? 'Masukkan kata sandi.'
                    : null,
              ),
              const SizedBox(height: FleetSpace.xl),
              FilledButton(
                onPressed: widget.auth.busy ? null : _submit,
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : FleetMotion.standard,
                  child: widget.auth.busy
                      ? const BusyIndicator(color: Colors.white)
                      : const Text('Masuk', key: ValueKey('submit-login')),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
