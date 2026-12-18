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
              if (!create && widget.auth.canReset)
                TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ResetPassword(widget.auth, widget.onDone, email: email.text))),
                  child: const Text('Forgot your password?'),
                ),
              Text(widget.auth.hasGuest ? 'Accounts and notebooks are stored on this device only.' : 'Your notebooks sync to your account so you can sign in on any device.', style: TextStyle(color: C.mute, fontSize: 12.5)),
            ])),
          ),
        ),
      );
}


/// Reset by email: ask for the address, then enter the code from the email with a new password.
class ResetPassword extends StatefulWidget {
  const ResetPassword(this.auth, this.onDone, {super.key, this.email = ''});
  final AuthApi auth;
  final void Function(Account) onDone;
  final String email;
  @override
  State<ResetPassword> createState() => _ResetPasswordState();
}

class _ResetPasswordState extends State<ResetPassword> {
  late final email = TextEditingController(text: widget.email);
  final code = TextEditingController(), pw = TextEditingController();
  bool sent = false, busy = false;
  String? error, note;

  Future<void> _run(Future<void> Function() job) async {
    setState(() { busy = true; error = null; note = null; });
    try {
      await job();
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _send() => _run(() async {
        await widget.auth.sendReset(email.text);
        sent = true;
        note = 'If that email has an account, a message is on its way. Enter the code from it below, or open the link in it.';
      });

  Future<void> _set() => _run(() async {
        final a = await widget.auth.resetWithCode(email.text, code.text, pw.text);
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onDone(a);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.bg,
        appBar: AppBar(backgroundColor: C.bg, elevation: 0, foregroundColor: C.ink),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Centered(max: 460, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Reset your password', style: serif(30)),
              const SizedBox(height: 18),
              NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Lb('Email'),
                const SizedBox(height: 6),
                NbField(controller: email, hint: 'you@example.com', onSubmitted: (_) => sent ? null : _send()),
                if (sent) ...[
                  const SizedBox(height: 14),
                  const Lb('Code from the email'),
                  const SizedBox(height: 6),
                  NbField(controller: code, hint: 'The code'),
                  const SizedBox(height: 14),
                  const Lb('New password'),
                  const SizedBox(height: 6),
                  NbField(controller: pw, obscure: true, hint: 'At least 8 characters', onSubmitted: (_) => _set()),
                ],
                if (note != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(note!, style: const TextStyle(height: 1.4))),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: C.bad, fontWeight: FontWeight.w600))),
                const SizedBox(height: 18),
                SizedBox(width: double.infinity, child: NbBtn(sent ? 'Set new password' : 'Send reset email', busy: busy, onTap: sent ? _set : _send)),
                if (sent) TextButton(onPressed: busy ? null : _send, child: const Text('Send it again')),
              ])),
            ])),
          ),
        ),
      );
}

/// Shown after someone opens the reset link in their email: they are signed in and must choose a new password.
class NewPassword extends StatefulWidget {
  const NewPassword(this.auth, this.onDone, {super.key});
  final AuthApi auth;
  final void Function(Account) onDone;
  @override
  State<NewPassword> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<NewPassword> {
  final pw = TextEditingController();
  bool busy = false;
  String? error;

  Future<void> _set() async {
    setState(() { busy = true; error = null; });
    try {
      final a = await widget.auth.updatePassword(pw.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onDone(a);
      return;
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
              Text('Choose a new password', style: serif(30)),
              const SizedBox(height: 18),
              NbCard(shadow: false, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Lb('New password'),
                const SizedBox(height: 6),
                NbField(controller: pw, obscure: true, hint: 'At least 8 characters', onSubmitted: (_) => _set()),
                if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: const TextStyle(color: C.bad, fontWeight: FontWeight.w600))),
                const SizedBox(height: 18),
                SizedBox(width: double.infinity, child: NbBtn('Save password', busy: busy, onTap: _set)),
              ])),
            ])),
          ),
        ),
      );
}
