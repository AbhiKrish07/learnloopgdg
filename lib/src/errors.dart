import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';

/// Keeps the last crashes on the device so a tester can send a report. Never stores notes, keys or PDF text.
class ErrorLog {
  static Box<String>? _box;
  static const _key = 'errors';

  static void init(Box<String> box) {
    _box = box;
    FlutterError.onError = (d) { record('flutter', d.exceptionAsString(), d.stack); };
    PlatformDispatcher.instance.onError = (e, st) { record('platform', '$e', st); return true; };
  }

  static List<Map<String, dynamic>> get entries {
    try { return [for (final e in jsonDecode(_box?.get(_key) ?? '[]')) Map<String, dynamic>.from(e)]; } catch (_) { return []; }
  }

  static void record(String where, String message, [StackTrace? stack]) {
    final list = entries;
    list.add({
      'id': DateTime.now().microsecondsSinceEpoch,
      'at': DateTime.now().toIso8601String(),
      'where': where,
      'msg': message.length > 300 ? message.substring(0, 300) : message,
      'stack': (stack?.toString().split('\n').take(6).join('\n')) ?? '',
    });
    _box?.put(_key, jsonEncode(list.length > 40 ? list.sublist(list.length - 40) : list));
    onRecorded?.call();
  }

  /// Set by the app so a new error can trigger an upload.
  static void Function()? onRecorded;

  static int get _sentUpTo => int.tryParse(_box?.get('errors_sent') ?? '') ?? 0;

  /// Errors not yet uploaded.
  static List<Map<String, dynamic>> unsent() => [for (final e in entries) if (((e['id'] as int?) ?? 0) > _sentUpTo) e];

  static Future<void> markSent(List<Map<String, dynamic>> sent) async {
    final top = sent.fold<int>(_sentUpTo, (a, e) => ((e['id'] as int?) ?? 0) > a ? e['id'] as int : a);
    await _box?.put('errors_sent', '$top');
  }

  static Future<void> clear() async { await _box?.delete(_key); }

  /// Plain text a tester can paste into a message.
  static String report({required String app, required int notebooks, required int callsToday}) {
    final b = StringBuffer('LearnLoop report\n$app · ${kIsWeb ? 'web' : defaultTargetPlatform.name} · $notebooks notebooks · $callsToday AI calls today\n');
    final e = entries;
    b.writeln('${e.length} recorded errors\n');
    for (final x in e.reversed.take(15)) { b.writeln('${x['at']} [${x['where']}] ${x['msg']}\n${x['stack']}\n'); }
    return b.toString();
  }
}
