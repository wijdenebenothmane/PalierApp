import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/auth.dart';
import '../core/i18n.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// The mark: three plates of a stack climbing like stairs, the pin in the top one.
class PalierMark extends StatelessWidget {
  const PalierMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _MarkPainter(context.c.ink)));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48);
    RRect r(double x, double y, double w, double h) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(2.5));
    final paint = Paint()..color = ink;
    canvas.drawRRect(r(3, 33, 38, 9), paint);
    canvas.drawRRect(r(14, 21, 27, 9), paint);
    canvas.drawRRect(r(25, 9, 16, 9), Paint()..color = Palette.yellow);
    canvas.drawRRect(r(41, 11.5, 6, 4), Paint()..color = Palette.yellow);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.ink != ink;
}

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _password = TextEditingController();
  bool _creating = false, _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final x in [_name, _email, _password]) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
_busy = true;
_error = null;
});
    final auth = context.read<Auth>();
    try {
      _creating ? await auth.register(_name.text.trim(), _email.text.trim(), _password.text) : await auth.signIn(_email.text.trim(), _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    String? required(String? v) => (v ?? '').trim().isEmpty ? t('Required', 'Obligatoire') : null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Align(alignment: Alignment.centerLeft, child: PalierMark(size: 56)),
                    const SizedBox(height: 20),
                    Text(t('Know when to go heavier', 'Sachez quand monter en charge'), style: Type.title.copyWith(fontSize: 32)),
                    const SizedBox(height: 8),
                    Text(t('Palier remembers every weight you lift and tells you when to add the next one.', 'Palier retient chaque poids soulevé et vous dit quand ajouter le suivant.'), style: Type.body.copyWith(color: c.ink2)),
                    const SizedBox(height: 28),
                    if (_creating) ...[
                      TextFormField(controller: _name, validator: required, autofillHints: const [AutofillHints.givenName], textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: t('First name', 'Prénom'))),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(controller: _email, validator: required, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Email')),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password, validator: required, obscureText: true, onFieldSubmitted: (_) => _submit(),
                      autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                      decoration: InputDecoration(labelText: t('Password', 'Mot de passe'), helperText: _creating ? t('8 characters or more, with a letter and a digit', '8 caractères ou plus, avec une lettre et un chiffre') : null),
                    ),
                    if (_error != null) Remark.warning(_error!, context: context),
                    const SizedBox(height: 20),
                    FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? t('One moment...', 'Un instant...') : _creating ? t('Create account', 'Créer un compte') : t('Sign in', 'Se connecter'))),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => setState(() {
_creating = !_creating;
_error = null;
}),
                      child: Text(_creating ? t('I already have an account', "J'ai déjà un compte") : t('Create an account', 'Créer un compte')),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: c.ink2),
                      onPressed: () => I18n.instance.set(I18n.instance.lang == 'fr' ? 'en' : 'fr'),
                      child: Text(I18n.instance.lang == 'fr' ? 'English' : 'Français'),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
