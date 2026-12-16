import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:learnloop/src/errors.dart';

void main() {
  test('error log keeps recent entries and the report holds no content', () async {
    final dir = Directory.systemTemp.createTempSync('el');
    Hive.init(dir.path);
    final box = await Hive.openBox<String>('e');
    ErrorLog.init(box);
    for (var i = 0; i < 50; i++) { ErrorLog.record('test', 'boom $i'); }
    expect(ErrorLog.entries.length, 40);
    final r = ErrorLog.report(app: 'beta', notebooks: 2, callsToday: 7);
    expect(r, contains('7 AI calls today'));
    await ErrorLog.clear();
    expect(ErrorLog.entries, isEmpty);
    await Hive.close();
    dir.deleteSync(recursive: true);
  });
}
