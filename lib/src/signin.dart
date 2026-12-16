import 'package:flutter/material.dart';
import 'auth.dart';
import 'theme.dart';

class SignIn extends StatefulWidget {
  const SignIn(this.auth, this.onDone, {super.key});
  final AuthApi auth;
  final void Function(Account) onDone;
  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final name = TextEditingController(), email = TextEditingController(), pw = TextEditingController();
  bool create = false, busy = false;
  String? error;

  Future<void> _go() async {
    setState(() { busy = true; error = null; });
    try {
      final a = create ? await widget.auth.signUp(name.text, email.text, pw.text) : await widget.auth.signIn(email.text, pw.text);
      widget.onDone(a);
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Centered(max: 460, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 30),
              Text('LearnLoop', style: h1(40)),
              const SizedBox(height: 8),
              Text(create ? 'Create your account' : 'Welcome back', style: serif(30)),
              const SizedBox(height: 22),
              NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (create) ...[const Lb('Name'), const SizedBox(height: 6), NbField(controller: name, hint: 'Your name'), const SizedBox(height: 14)],
                const Lb('Email'),
                const SizedBox(height: 6),
                NbField(controller: email, hint: 'you@example.com'),
                const SizedBox(height: 14),
                const Lb('Password'),
                const SizedBox(height: 6),
                NbField(controller: pw, obscure: true, hint: 'At least 8 characters', onSubmitted: (_) => _go()),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: C.bad, fontWeight: FontWeight.w600))),
                const SizedBox(height: 18),
                SizedBox(width: double.infinity, child: NbBtn(create ? 'Create account' : 'Sign in', busy: busy, onTap: _go)),
                const SizedBox(height: 12),
                if (widget.auth.hasGuest) SizedBox(width: double.infinity, child: NbBtn('Continue as guest', primary: false, onTap: () async => widget.onDone(await widget.auth.guest()))),
              ])),
              const SizedBox(height: 14),
              TextButton(onPressed: () => setState(() { create = !create; error = null; }), child: Text(create ? 'I already have an account' : 'New here? Create an account')),
              Text(widget.auth.hasGuest ? 'Accounts and notebooks are stored on this device only.' : 'Your notebooks sync to your account so you can sign in on any device.', style: TextStyle(color: C.mute, fontSize: 12.5)),
            ])),
          ),
        ),
      );
}
