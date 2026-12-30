import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';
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
    backgroundColor: FleetColors.surface,
    appBar: AppBar(
      toolbarHeight: 68,
      titleSpacing: 0,
      title: const Padding(
        padding: EdgeInsets.symmetric(horizontal: FleetSpace.lg),
        child: ContentWidth(
          child: Align(alignment: Alignment.centerLeft, child: Brand()),
        ),
      ),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1),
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
              vertical: wide ? FleetSpace.section : FleetSpace.lg,
            ),
            child: ContentWidth(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(flex: 6, child: _LogisticsPanel()),
                        const SizedBox(width: 64),
                        Expanded(
                          flex: 4,
                          child: ContentWidth(
                            maxWidth: 370,
                            child: _formPanel(context),
                          ),
                        ),
                      ],
                    )
                  : ContentWidth(
                      maxWidth: 540,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _LogisticsPanel(compact: true),
                          const SizedBox(height: FleetSpace.xl),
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

  Widget _formPanel(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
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
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: FleetSpace.sm),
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
                      ? const BusyIndicator()
                      : const Row(
                          key: ValueKey('submit-login'),
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('Masuk'),
                            SizedBox(width: FleetSpace.sm),
                            Icon(Icons.arrow_forward, size: 18),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _LogisticsPanel extends StatelessWidget {
  const _LogisticsPanel({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: FleetRadius.hero,
    child: ColoredBox(
      color: FleetColors.ink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                FleetSpace.xxl,
                FleetSpace.xxl,
                FleetSpace.xxl,
                FleetSpace.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: FleetColors.redWash,
                      borderRadius: FleetRadius.control,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(FleetSpace.md),
                      child: FleetEmblem(),
                    ),
                  ),
                  const SizedBox(height: FleetSpace.xl),
                  Text(
                    'Satu ruang untuk\noperasi logistik.',
                    style: Theme.of(context).textTheme.displayMedium
                        ?.copyWith(color: Colors.white),
                  ),
                ],
              ),
            ),
          AspectRatio(
            aspectRatio: compact ? 2.15 : 1.68,
            child: const DispatchArt(alignment: Alignment(.50, .38)),
          ),
        ],
      ),
    ),
  );
}
