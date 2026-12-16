import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth.dart';
import 'services.dart';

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
