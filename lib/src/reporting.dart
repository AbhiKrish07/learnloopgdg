import 'dart:async';
import 'package:flutter/foundation.dart';
import 'errors.dart';

/// Sends the rows to wherever reports are kept. Throws if they could not be delivered.
typedef ReportSink = Future<void> Function(List<Map<String, dynamic>> rows);

const appVersion = String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0+1');

/// Removes anything that looks like a secret or a person before text leaves the device.
String scrubReport(String s) {
  var t = s;
  t = t.replaceAll(RegExp(r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'), '[token]'); // JWTs (Supabase sessions)
  t = t.replaceAll(RegExp(r'\bAIza[0-9A-Za-z_-]{20,}'), '[key]'); // Google API keys
  t = t.replaceAll(RegExp(r'\bAQ\.[0-9A-Za-z_-]{20,}'), '[key]');
  t = t.replaceAll(RegExp(r'\bsk-[0-9A-Za-z_-]{16,}'), '[key]');
  t = t.replaceAll(RegExp(r'\bgsk_[0-9A-Za-z]{16,}'), '[key]');
  t = t.replaceAllMapped(RegExp(r'(key|token|authorization|apikey|password|secret)(["\s:=]+)(bearer\s+)?[^\s,&"}]{6,}', caseSensitive: false), (m) => '${m.group(1)}${m.group(2)}[hidden]');
  t = t.replaceAll(RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'), '[email]');
  t = t.replaceAll(RegExp(r'/Users/[^/\s]+'), '/Users/[user]').replaceAll(RegExp(r'/home/[^/\s]+'), '/home/[user]');
  t = t.replaceAll(RegExp(r'[?&](key|token|apikey|access_token)=[^&\s]+'), '?[hidden]');
  return t;
}

/// Turns the on-device error log into a few anonymous, de-duplicated rows. Same error many times becomes one row with a count.
List<Map<String, dynamic>> buildRows(List<Map<String, dynamic>> entries, {String platform = '', String version = appVersion, int max = 20}) {
  final byKey = <String, Map<String, dynamic>>{};
  for (final e in entries) {
    final msg = scrubReport('${e['msg'] ?? ''}').trim();
    if (msg.isEmpty) continue;
    final stack = scrubReport('${e['stack'] ?? ''}');
    final k = '${e['where']}|${msg.length > 120 ? msg.substring(0, 120) : msg}';
    final row = byKey.putIfAbsent(k, () => {
          'kind': () { final w = '${e['where'] ?? 'error'}'; return w.length > 40 ? w.substring(0, 40) : w; }(),
          'message': msg.length > 600 ? msg.substring(0, 600) : msg,
          'stack': stack.length > 1500 ? stack.substring(0, 1500) : stack,
          'count': 0,
          'occurred_at': e['at'],
          'app_version': version,
          'platform': platform,
        });
    row['count'] = (row['count'] as int) + 1;
  }
  return byKey.values.take(max).toList();
}

/// Uploads new errors when the person is signed in and has not turned reports off. Never throws, never records its own failures
/// (that would be an error loop), and gives up quietly until the next trigger if the network is down.
class ErrorReporter {
  ErrorReporter({required this.sink, required this.enabled, required this.signedIn, this.platform});
  final ReportSink sink;
  final bool Function() enabled, signedIn;
  final String? platform;
  bool _busy = false;
  Timer? _timer;

  /// Call when an error was just recorded: waits a few seconds so a burst is sent as one batch.
  void schedule([Duration after = const Duration(seconds: 8)]) {
    _timer?.cancel();
    _timer = Timer(after, flush);
  }

  void dispose() => _timer?.cancel();

  /// Returns how many rows were sent.
  Future<int> flush() async {
    if (_busy || !enabled() || !signedIn()) return 0;
    _busy = true;
    try {
      final all = ErrorLog.unsent();
      if (all.isEmpty) return 0;
      final rows = buildRows(all, platform: platform ?? (kIsWeb ? 'web' : defaultTargetPlatform.name));
      if (rows.isEmpty) { await ErrorLog.markSent(all); return 0; }
      await sink(rows);
      await ErrorLog.markSent(all);
      return rows.length;
    } catch (_) {
      return 0;
    } finally {
      _busy = false;
    }
  }
}
