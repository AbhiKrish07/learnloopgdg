import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:learnloop/src/errors.dart';
import 'package:learnloop/src/reporting.dart';

void main() {
  test('scrub removes keys, tokens, emails, addresses with secrets and user folders', () {
    final dirty = 'Failed https://x.co/v1?key=AIza${'Q' * 30}&a=1 for sam.lee@example.com Authorization: Bearer eyJhbGciOiJI.eyJzdWIiOiIx.SflKxwRJSMeKKF2QT4 '
        'at /Users/samlee/Downloads/app/lib/x.dart and token AQ.${'Z' * 30} password=hunter2hunter2';
    final c = scrubReport(dirty);
    for (final bad in ['AIza', 'sam.lee@', 'eyJ', 'samlee', 'AQ.ZZZ', 'hunter2', 'example.com']) { expect(c, isNot(contains(bad)), reason: bad); }
    expect(c, contains('[email]'));
    expect(c, contains('/Users/[user]/Downloads/app/lib/x.dart'), reason: 'the useful part of a path stays');
  });

  test('rows: same error many times becomes one row with a count; sizes are capped; empty ones are skipped', () {
    final entries = [
      for (var i = 0; i < 5; i++) {'id': i, 'at': '2026-12-19T10:00:0$i', 'where': 'flutter', 'msg': 'RenderFlex overflowed by 12 pixels', 'stack': '#0 a\n#1 b'},
      {'id': 9, 'at': '2026-12-19T10:01:00', 'where': 'zone', 'msg': 'x' * 900, 'stack': 'y' * 3000},
      {'id': 10, 'at': 't', 'where': 'zone', 'msg': '   ', 'stack': ''},
    ];
    final rows = buildRows(entries, platform: 'iOS', version: '1.2.3');
    expect(rows.length, 2);
    expect(rows.first['count'], 5);
    expect(rows.first['app_version'], '1.2.3');
    expect(rows.first['platform'], 'iOS');
    expect(rows[1]['message'].length, 600);
    expect(rows[1]['stack'].length, 1500);
  });

  test('rows never exceed the batch limit', () {
    final entries = [for (var i = 0; i < 60; i++) {'id': i, 'at': 't', 'where': 'zone', 'msg': 'distinct error number $i', 'stack': ''}];
    expect(buildRows(entries, max: 20).length, 20);
  });

  group('uploader', () {
    late Box<String> box;
    setUp(() async {
      Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
      box = await Hive.openBox<String>('err${DateTime.now().microsecondsSinceEpoch}');
      ErrorLog.init(box);
      ErrorLog.onRecorded = null;
    });

    test('sends new errors once, scrubbed, and does not resend them', () async {
      final sent = <List<Map<String, dynamic>>>[];
      var signedIn = true, on = true;
      final r = ErrorReporter(sink: (rows) async => sent.add(rows), enabled: () => on, signedIn: () => signedIn, platform: 'web');
      ErrorLog.record('zone', 'Boom for a@b.co with key=AIza${'x' * 30}');
      ErrorLog.record('zone', 'Boom for a@b.co with key=AIza${'x' * 30}');
      expect(await r.flush(), 1);
      expect(sent.single.single['count'], 2);
      expect('${sent.single.single}', allOf(isNot(contains('a@b.co')), isNot(contains('AIza'))));
      expect(await r.flush(), 0, reason: 'already sent');
      expect(sent.length, 1);
      ErrorLog.record('zone', 'A later problem');
      expect(await r.flush(), 1);
      expect(sent.length, 2);
      expect(ErrorLog.entries.length, 3, reason: 'the on-device log is untouched by uploading');
      signedIn = false;
      ErrorLog.record('zone', 'While signed out');
      expect(await r.flush(), 0);
      signedIn = true; on = false;
      expect(await r.flush(), 0, reason: 'turned off in Settings');
      expect(sent.length, 2);
      on = true;
      expect(await r.flush(), 1, reason: 'sent later once allowed');
    });

    test('a failed upload keeps the errors for next time and never throws or records its own failure', () async {
      var fail = true;
      final sent = <int>[];
      final r = ErrorReporter(sink: (rows) async { if (fail) throw Exception('offline'); sent.add(rows.length); }, enabled: () => true, signedIn: () => true, platform: 'web');
      ErrorLog.record('zone', 'Something broke');
      final before = ErrorLog.entries.length;
      expect(await r.flush(), 0);
      expect(ErrorLog.entries.length, before, reason: 'no error loop');
      fail = false;
      expect(await r.flush(), 1);
      expect(sent, [1]);
    });

    test('recording an error can trigger an upload via the hook', () async {
      var pinged = 0;
      ErrorLog.onRecorded = () => pinged++;
      ErrorLog.record('zone', 'hello');
      expect(pinged, 1);
    });
  });
}
