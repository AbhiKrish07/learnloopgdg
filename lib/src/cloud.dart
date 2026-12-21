import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth.dart';
import 'models.dart';
import 'services.dart';
import 'share.dart';

/// Supabase project settings. The anon/publishable key is designed to be public; Row Level Security protects the data.
/// Override with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... or run local-only with --dart-define=LOCAL_ONLY=true.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://ysxsxwpncyylmumllmwm.supabase.co');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: 'sb_publishable_ZbUuJkTldFeDry0GG-tclQ_iw9_T5rc');
const localOnly = bool.fromEnvironment('LOCAL_ONLY');

SupabaseClient get _db => Supabase.instance.client;

Future<void> initCloud() async {
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  // Route every AI request through the server function, which holds the Gemini key and the per-user limit.
  Ai.proxyUrl = '$supabaseUrl/functions/v1/ai';
  Ai.anonKey = supabaseAnonKey;
  Ai.token = () async => _db.auth.currentSession?.accessToken;
}

/// Where crash reports go. Adds rows for the signed-in person; the database refuses anything else.
Future<void> sendErrorReports(List<Map<String, dynamic>> rows) async {
  await _db.from('error_reports').insert(rows);
}

/// Accounts on Supabase Auth, with the same shape as the local [Auth].
class CloudAuth implements AuthApi {
  Account _from(User u) => Account(u.id, u.email ?? '', (u.userMetadata?['name'] as String?) ?? (u.email ?? '').split('@').first);

  @override
  Account? get current => _db.auth.currentUser == null ? null : _from(_db.auth.currentUser!);

  @override
  bool get hasGuest => false;

  @override
  Future<Account> signUp(String name, String email, String pw) async {
    if (pw.length < 8) throw 'Use at least 8 characters for the password.';
    try {
      final r = await _db.auth.signUp(email: email.trim(), password: pw, data: {'name': name.trim()});
      if (r.session == null) throw 'Check your email to confirm your account, then sign in.';
      return _from(r.user!);
    } on AuthException catch (e) {
      throw e.message;
    }
  }

  @override
  Future<Account> signIn(String email, String pw) async {
    try {
      final r = await _db.auth.signInWithPassword(email: email.trim(), password: pw);
      return _from(r.user!);
    } on AuthException catch (e) {
      throw e.message;
    }
  }

  @override
  Future<Account> guest() => throw 'Guest mode is not available online.';

  @override
  Future<void> signOut() => _db.auth.signOut();

  @override
  bool get canReset => true;

  @override
  Future<void> sendReset(String email) async {
    final e = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) throw 'Enter a valid email address.';
    try {
      await _db.auth.resetPasswordForEmail(e);
    } on AuthException catch (x) {
      throw x.message;
    }
  }

  @override
  Future<Account> resetWithCode(String email, String code, String newPassword) async {
    final bad = passwordProblem(newPassword);
    if (bad != null) throw bad;
    final c = code.trim();
    if (c.isEmpty) throw 'Enter the code from the email.';
    try {
      await _db.auth.verifyOTP(email: email.trim(), token: c, type: OtpType.recovery);
      return await updatePassword(newPassword);
    } on AuthException catch (x) {
      throw x.message;
    }
  }

  @override
  Future<Account> updatePassword(String newPassword) async {
    final bad = passwordProblem(newPassword);
    if (bad != null) throw bad;
    try {
      final r = await _db.auth.updateUser(UserAttributes(password: newPassword));
      return _from(r.user!);
    } on AuthException catch (x) {
      throw x.message;
    }
  }

  @override
  Stream<void> get recovery => _db.auth.onAuthStateChange.where((s) => s.event == AuthChangeEvent.passwordRecovery).map((_) {});
}

/// One JSON document per user, last write wins. RLS limits each user to their own row.
class CloudSync {
  static Future<({Map<String, dynamic> data, DateTime at})?> pull() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await _db.from('user_data').select('data, updated_at').eq('user_id', uid).maybeSingle();
    if (row == null) return null;
    return (data: Map<String, dynamic>.from(row['data'] as Map), at: DateTime.parse(row['updated_at'] as String));
  }

  static Future<void> push(Map<String, dynamic> data, DateTime at) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    await _db.from('user_data').upsert({'user_id': uid, 'data': jsonDecode(jsonEncode(data)), 'updated_at': at.toUtc().toIso8601String()});
  }
}

/// Read-only share links. The owner publishes a snapshot; anyone with the code can open a copy.
class CloudShare {
  static bool get signedIn => !localOnly && _db.auth.currentUser != null;

  /// Uploads (or updates) the snapshot and returns its share code.
  static Future<String> publish(Notebook nb, Map<String, dynamic> data, {Duration? expiresIn, bool allowComments = false}) async {
    final body = jsonDecode(jsonEncode(data));
    if (utf8.encode(jsonEncode(body)).length > maxShareBytes) throw 'This notebook is too large to share (over 3 MB). Remove big pictures or PDF pages and try again.';
    final now = DateTime.now().toUtc().toIso8601String();
    final rules = {'expires_at': expiresIn == null ? null : DateTime.now().toUtc().add(expiresIn).toIso8601String(), 'allow_comments': allowComments};
    if (nb.shareId.isNotEmpty) {
      final r = await _db.from('shared_notebooks').update({'title': nb.title, 'data': body, 'updated_at': now, ...rules}).eq('id', nb.shareId).select('id');
      if ((r as List).isNotEmpty) return nb.shareId;
    }
    final row = await _db.from('shared_notebooks').insert({'title': nb.title, 'data': body, ...rules}).select('id').single();
    return row['id'] as String;
  }

  static Future<void> unshare(String id) => _db.from('shared_notebooks').delete().eq('id', id);

  /// Opens a shared snapshot as a new private notebook. Revoked and expired codes look the same as codes that never existed.
  static Future<Notebook> open(String code) async {
    final r = await _db.rpc('get_shared_notebook', params: {'p_id': code});
    if (r == null) throw 'No shared notebook found for that code. It may have expired or been turned off.';
    return notebookFromShare(Map<String, dynamic>.from(r as Map));
  }

  /// Whether a live share accepts comments.
  static Future<bool> allowsComments(String code) async {
    final r = await _db.rpc('get_shared_notebook', params: {'p_id': code});
    return r is Map && r['allow_comments'] == true;
  }

  static Future<bool> comment(String code, String author, String text) async => await _db.rpc('add_share_comment', params: {'p_id': code, 'p_author': author, 'p_body': text}) == true;

  /// The owner's view of comments left on a share, oldest first.
  static Future<List<Map<String, dynamic>>> comments(String code) async {
    final r = await _db.from('share_comments').select('author, body, created_at').eq('share_id', code).order('created_at');
    return [for (final x in (r as List)) Map<String, dynamic>.from(x as Map)];
  }
}
