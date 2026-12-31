import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';
import '../../../core/widgets/asset_catalog.dart';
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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: FleetColors.background,
    appBar: AppBar(
      toolbarHeight: 64,
      backgroundColor: FleetColors.background,
      titleSpacing: 0,
      title: const Padding(
        padding: EdgeInsets.symmetric(horizontal: FleetSpace.lg),
        child: ContentWidth(
          child: Align(alignment: Alignment.centerLeft, child: Brand()),
        ),
      ),
    ),
    body: SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final inset = wide ? FleetSpace.xxl : FleetSpace.lg;
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: inset,
              vertical: wide ? FleetSpace.xl : FleetSpace.md,
            ),
            child: ContentWidth(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(flex: 6, child: _LogisticsHero()),
                        const SizedBox(width: FleetSpace.xl),
                        Expanded(
                          flex: 4,
                          child: ContentWidth(
                            maxWidth: 420,
                            child: _formPanel(context),
                          ),
                        ),
                      ],
                    )
                  : ContentWidth(
                      maxWidth: 520,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _LogisticsHero(compact: true),
                          const SizedBox(height: FleetSpace.lg),
                          _formPanel(context),
                        ],
                      ),
                    ),
            ),
          );
        },
      ),
    ),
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

class _LogisticsHero extends StatelessWidget {
  const _LogisticsHero({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: FleetRadius.hero,
      child: Container(
        height: compact ? 200 : 500,
        decoration: const BoxDecoration(
          color: FleetColors.ink,
          boxShadow: FleetShadows.bento,
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              editorialPhotoAsset('dispatch_hub'),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) =>
                  const DispatchArt(alignment: Alignment(.50, .38)),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x551C1C1C),
                    Color(0xBA1C1C1C),
                    Color(0xF01C1C1C),
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(compact ? FleetSpace.lg : FleetSpace.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: FleetColors.redWash,
                      borderRadius: FleetRadius.control,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(compact ? 8 : FleetSpace.md),
                      child: FleetEmblem(width: compact ? 22 : 28),
                    ),
                  ),
                  SizedBox(height: compact ? FleetSpace.sm : FleetSpace.lg),
                  Text(
                    'Satu ruang untuk\noperasi logistik.',
                    style: (compact ? text.headlineSmall : text.displayMedium)
                        ?.copyWith(color: Colors.white),
                  ),
                  if (!compact) ...[
                    const SizedBox(height: FleetSpace.sm),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Text(
                        'Alokasi muatan 3D, verifikasi QR gudang, dan pantauan distribusi armada dalam satu alur kerja.',
                        style: text.bodyLarge?.copyWith(
                          color: const Color(0xFFEAE7E1),
                        ),
                      ),
                    ),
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
