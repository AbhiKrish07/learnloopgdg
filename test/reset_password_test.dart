import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:learnloop/src/auth.dart';
import 'package:learnloop/src/signin.dart';

/// An online-style account system that remembers what it was asked.
class FakeCloud implements AuthApi {
  final sent = <String>[];
  String? usedCode, usedPw, updatedPw;
  String goodCode = '123456';
  @override
  Account? get current => null;
  @override
  bool get hasGuest => false;
  @override
  bool get canReset => true;
  @override
  Future<Account> signUp(String n, String e, String p) async => Account('1', e, n);
  @override
  Future<Account> signIn(String e, String p) async => Account('1', e, 'A');
  @override
  Future<Account> guest() => throw 'no';
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendReset(String email) async {
    if (!email.contains('@')) throw 'Enter a valid email address.';
    sent.add(email);
  }
  @override
  Future<Account> resetWithCode(String email, String code, String pw) async {
    final bad = passwordProblem(pw);
    if (bad != null) throw bad;
    if (code.trim() != goodCode) throw 'Token has expired or is invalid';
    usedCode = code; usedPw = pw;
    return Account('1', email, 'A');
  }
  @override
  Future<Account> updatePassword(String pw) async { updatedPw = pw; return Account('1', 'a@b.co', 'A'); }
  @override
  Stream<void> get recovery => const Stream.empty();
}

void main() {
  testWidgets('forgot password: send email, enter code and new password, land signed in', (t) async {
    final auth = FakeCloud();
    Account? got;
    await t.pumpWidget(MaterialApp(home: SignIn(auth, (a) => got = a)));
    await t.enterText(find.byType(TextField).first, 'sam@example.com');
    await t.tap(find.text('Forgot your password?'));
    await t.pumpAndSettle();
    expect(find.text('Reset your password'), findsOneWidget);
    expect(find.text('Set new password'), findsNothing, reason: 'the code step only appears after the email is sent');

    await t.tap(find.text('Send reset email'));
    await t.pumpAndSettle();
    expect(auth.sent, ['sam@example.com'], reason: 'the address typed on the sign-in screen is carried over');
    expect(find.text('Set new password'), findsOneWidget);

    // Wrong code: stays put and says why.
    await t.enterText(find.widgetWithText(TextField, 'The code'), '000000');
    await t.enterText(find.widgetWithText(TextField, 'At least 8 characters'), 'newpassword1');
    await t.tap(find.text('Set new password'));
    await t.pumpAndSettle();
    expect(find.textContaining('expired or is invalid'), findsOneWidget);
    expect(got, isNull);

    // Short password is refused before it reaches the server.
    await t.enterText(find.widgetWithText(TextField, 'The code'), '123456');
    await t.enterText(find.widgetWithText(TextField, 'At least 8 characters'), 'short');
    await t.tap(find.text('Set new password'));
    await t.pumpAndSettle();
    expect(find.textContaining('at least 8'), findsWidgets);
    expect(auth.usedPw, isNull);

    await t.enterText(find.widgetWithText(TextField, 'At least 8 characters'), 'newpassword1');
    await t.tap(find.text('Set new password'));
    await t.pumpAndSettle();
    expect(auth.usedPw, 'newpassword1');
    expect(got?.email, 'sam@example.com');
    expect(find.text('Reset your password'), findsNothing, reason: 'the reset screen closes once done');
  });

  testWidgets('an invalid email is rejected with a message', (t) async {
    final auth = FakeCloud();
    await t.pumpWidget(MaterialApp(home: ResetPassword(auth, (_) {})));
    await t.enterText(find.byType(TextField).first, 'nope');
    await t.tap(find.text('Send reset email'));
    await t.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(auth.sent, isEmpty);
  });

  testWidgets('new password screen (after the email link) saves and finishes', (t) async {
    final auth = FakeCloud();
    Account? got;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => NewPassword(auth, (a) => got = a))), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'brandnewpw');
    await t.tap(find.text('Save password'));
    await t.pumpAndSettle();
    expect(auth.updatedPw, 'brandnewpw');
    expect(got, isNotNull);
  });

  testWidgets('local accounts do not offer a reset, and refuse it if asked', (t) async {
    Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
    final box = (await t.runAsync(() => Hive.openBox<String>('r${DateTime.now().microsecondsSinceEpoch}')))!;
    final auth = Auth(box);
    expect(auth.canReset, false);
    await expectLater(auth.sendReset('a@b.co'), throwsA(contains('no email')));
    await t.pumpWidget(MaterialApp(home: SignIn(auth, (_) {})));
    expect(find.text('Forgot your password?'), findsNothing);
  });
}
