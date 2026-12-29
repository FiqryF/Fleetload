import 'package:material_ui/material_ui.dart';

import '../../../app/theme/fleet_theme.dart';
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
    backgroundColor: Colors.white,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 860;
          final form = SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 48 : 24,
              vertical: 32,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 64)
                    .clamp(0, double.infinity)
                    .toDouble(),
              ),
              child: Center(
                child: ContentWidth(
                  maxWidth: 392,
                  child: ListenableBuilder(
                    listenable: widget.auth,
                    builder: (context, child) => AutofillGroup(
                      child: Form(
                        key: _form,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!wide) ...[
                              const Brand(),
                              const SizedBox(height: 36),
                            ],
                            Text(
                              'Masuk ke FleetLoad',
                              style: Theme.of(context).textTheme.headlineLarge,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Gunakan akun operasional yang diberikan admin.',
                              style: TextStyle(color: mutedText),
                            ),
                            const SizedBox(height: 28),
                            if (widget.auth.error case final message?) ...[
                              InlineNotice(message),
                              const SizedBox(height: 16),
                            ],
                            TextFormField(
                              controller: _email,
                              enabled: !widget.auth.busy,
                              autofillHints: const [AutofillHints.username],
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                              ),
                              validator: (value) =>
                                  RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                      .hasMatch(value?.trim() ?? '')
                                  ? null
                                  : 'Masukkan alamat email yang valid.',
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _password,
                              enabled: !widget.auth.busy,
                              obscureText: _hide,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Kata sandi',
                                suffixIcon: IconButton(
                                  onPressed: () =>
                                      setState(() => _hide = !_hide),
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
                              validator: (value) =>
                                  value == null || value.isEmpty
                                  ? 'Masukkan kata sandi.'
                                  : null,
                            ),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: widget.auth.busy ? null : _submit,
                              child: widget.auth.busy
                                  ? const BusyIndicator()
                                  : const Text('Masuk'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          return wide
              ? Row(
                  children: [
                    const Expanded(child: _LogisticsPanel()),
                    Expanded(child: form),
                  ],
                )
              : form;
        },
      ),
    ),
  );
}

class _LogisticsPanel extends StatelessWidget {
  const _LogisticsPanel();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: charcoal,
    child: Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Brand(light: true),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1.65,
                child: CustomPaint(painter: _CargoDiagram()),
              ),
            ),
          ),
          Text(
            'Smarter Loads,\nBetter Logistics.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(color: Colors.white),
          ),
        ],
      ),
    ),
  );
}

class _CargoDiagram extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 330, size.height / 200);
    final structure = Paint()
      ..color = const Color(0xFF888888)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final guide = Paint()
      ..color = const Color(0xFF444444)
      ..strokeWidth = 1;
    final cargo = Paint()
      ..color = orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (var x = 12.0; x <= 318; x += 18) {
      canvas.drawLine(Offset(x, 26), Offset(x, 170), guide);
    }
    for (var y = 26.0; y <= 170; y += 18) {
      canvas.drawLine(Offset(12, y), Offset(318, y), guide);
    }
    canvas.drawRect(const Rect.fromLTWH(31, 53, 182, 83), structure);
    final cab = Path()
      ..moveTo(213, 136)
      ..lineTo(302, 136)
      ..lineTo(302, 109)
      ..lineTo(271, 78)
      ..lineTo(225, 78)
      ..lineTo(225, 136);
    canvas.drawPath(cab, structure);
    for (final x in [68.0, 184.0, 268.0]) {
      canvas.drawCircle(Offset(x, 139), 14, Paint()..color = charcoal);
      canvas.drawCircle(Offset(x, 139), 14, structure);
      canvas.drawCircle(Offset(x, 139), 5, structure);
    }
    canvas.drawRect(const Rect.fromLTWH(46, 90, 44, 43), cargo);
    canvas.drawRect(const Rect.fromLTWH(94, 105, 34, 28), cargo);
    canvas.drawRect(const Rect.fromLTWH(132, 76, 63, 57), cargo);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CargoDiagram oldDelegate) => false;
}
