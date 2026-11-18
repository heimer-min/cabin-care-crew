import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';

/// 로그인 / 회원가입 (UI_SPEC 4.6.2)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _signup = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim(), pw = _password.text, name = _name.text.trim();
    String? err;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      err = 'eEmail';
    } else if (pw.length < 6) {
      err = 'ePassword';
    } else if (_signup && name.isEmpty) {
      err = 'eName';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_signup) {
        await widget.repo.signUp(email, pw, name);
      } else {
        await widget.repo.signIn(email, pw);
      }
      // 성공하면 AuthGate가 홈으로 바꾼다
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      setState(() => _error = m.contains('already') ? 'eExists' : m.contains('invalid') || m.contains('credentials') ? 'eWrong' : m.contains('email') ? 'eEmail' : 'eNetwork');
    } catch (_) {
      setState(() => _error = 'eNetwork');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: L.lang,
        builder: (context, _, _) => Scaffold(
          appBar: statusBarCover(),
          body: ListView(padding: EdgeInsets.zero, children: [
            HeroHeader(
              title: L.t(_signup ? 'signupTitle' : 'loginTitle'),
              subtitle: L.t(_signup ? 'signupDesc' : 'loginDesc'),
              trailing: const LangButton(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_signup) ...[
                    _field(_name, L.t('name'), hint: L.t('nameHint'), hints: const [AutofillHints.name]),
                    const SizedBox(height: 14),
                  ],
                  _field(_email, L.t('email'), keyboard: TextInputType.emailAddress, hints: const [AutofillHints.email]),
                  const SizedBox(height: 14),
                  _field(_password, L.t('password'), hint: _signup ? L.t('passwordHint') : null, obscure: true,
                      hints: [_signup ? AutofillHints.newPassword : AutofillHints.password]),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(L.t(_error!), style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w700, fontSize: 13)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text(L.t(_signup ? 'signup' : 'login')),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _busy ? null : () => setState(() {
                      _signup = !_signup;
                      _error = null;
                    }),
                    child: Text(L.t(_signup ? 'toLogin' : 'toSignup')),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      );

  Widget _field(TextEditingController c, String label,
          {String? hint, bool obscure = false, TextInputType? keyboard, List<String> hints = const []}) =>
      TextField(
        controller: c,
        obscureText: obscure,
        keyboardType: keyboard,
        autofillHints: hints,
        autocorrect: false,
        enableSuggestions: !obscure,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), filled: true, fillColor: Colors.white),
      );
}
