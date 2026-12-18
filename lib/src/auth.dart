import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:hive_ce/hive.dart';

class Account {
  Account(this.id, this.email, this.name);
  final String id, email, name;
}

/// What the app needs from an account system, local or online.
abstract class AuthApi {
  Account? get current;
  bool get hasGuest;
  Future<Account> signUp(String name, String email, String pw);
  Future<Account> signIn(String email, String pw);
  Future<Account> guest();
  Future<void> signOut();

  /// Password reset by email. Local accounts have no email, so they cannot reset.
  bool get canReset;
  Future<void> sendReset(String email);
  /// Checks the code from the email and sets the new password. Signs the person in.
  Future<Account> resetWithCode(String email, String code, String newPassword);
  /// Sets a new password for the signed-in person (after opening the reset link).
  Future<Account> updatePassword(String newPassword);
  /// Fires when the person opened a reset link and must choose a new password.
  Stream<void> get recovery;
}

/// Shared by every account system so the rule is the same everywhere.
String? passwordProblem(String pw) => pw.length < 8 ? 'Use at least 8 characters for the password.' : null;

/// Local accounts for the MVP: salted, stretched password hashes in an on-device Hive box.
/// Replace with a real identity provider (Google/GitHub OAuth) when there is a backend.
class Auth implements AuthApi {
  Auth(this._box);
  @override
  bool get hasGuest => true;
  final Box<String> _box;

  static String _hash(String pw, String salt) {
    List<int> d = utf8.encode('$salt:$pw');
    for (var i = 0; i < 5000; i++) { d = sha256.convert(d).bytes; }
    return base64Encode(d);
  }

  Map<String, dynamic> get _users => jsonDecode(_box.get('users') ?? '{}');

  Account? get current {
    final id = _box.get('session');
    if (id == null) return null;
    final u = _users.values.cast<Map>().where((u) => u['id'] == id);
    return u.isEmpty ? null : Account(u.first['id'], u.first['email'], u.first['name']);
  }

  /// Throws a message fit to show the user.
  Future<Account> signUp(String name, String email, String pw) async {
    final e = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) throw 'Enter a valid email address.';
    if (pw.length < 8) throw 'Use at least 8 characters for the password.';
    final users = _users;
    if (users.containsKey(e)) throw 'That email already has an account. Sign in instead.';
    final salt = base64Encode(List.generate(16, (_) => Random.secure().nextInt(256)));
    final id = 'u${DateTime.now().microsecondsSinceEpoch}';
    users[e] = {'id': id, 'email': e, 'name': name.trim().isEmpty ? e.split('@').first : name.trim(), 'salt': salt, 'hash': _hash(pw, salt)};
    await _box.put('users', jsonEncode(users));
    await _box.put('session', id);
    return current!;
  }

  Future<Account> signIn(String email, String pw) async {
    final u = _users[email.trim().toLowerCase()] as Map?;
    if (u == null || _hash(pw, u['salt']) != u['hash']) throw 'Wrong email or password.';
    await _box.put('session', u['id']);
    return current!;
  }

  /// A throwaway account so a demo can start without typing anything.
  Future<Account> guest() async {
    final users = _users;
    const e = 'guest@local';
    users[e] ??= {'id': 'guest', 'email': e, 'name': 'Guest', 'salt': '', 'hash': ''};
    await _box.put('users', jsonEncode(users));
    await _box.put('session', 'guest');
    return current!;
  }

  Future<void> signOut() => _box.delete('session');

  @override
  bool get canReset => false;
  @override
  Future<void> sendReset(String email) async => throw 'Accounts on this device have no email, so a password cannot be reset.';
  @override
  Future<Account> resetWithCode(String email, String code, String newPassword) async => throw 'Accounts on this device have no email, so a password cannot be reset.';
  @override
  Future<Account> updatePassword(String newPassword) async => throw 'Accounts on this device have no email, so a password cannot be reset.';
  @override
  Stream<void> get recovery => const Stream.empty();
}
