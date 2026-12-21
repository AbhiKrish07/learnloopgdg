// Measures the Spotter on handwriting-style PICTURES (no typed text), the way ink pages reach it in the app.
//   python3 test/tools/make_hand_pages.py /tmp/hand
//   GEMINI_API_KEY=your_key HAND_DIR=/tmp/hand flutter test test/eval_hand_test.dart --timeout 40m
// The pictures are handwriting fonts with jitter, not real handwriting: treat the numbers as a floor for difficulty, then repeat on
// real pages. Target: at most 1 false flag per 20 correct pages.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/services.dart';

Future<List<Flag>?> spotPaced(Coach coach, Notebook nb, String png) async {
  for (var attempt = 0; ; attempt++) {
    await Future.delayed(const Duration(seconds: 7));
    try {
      return await coach.spot(nb.pages.first, nb, imagePng: png);
    } on AiException catch (e) {
      if (e.message.contains('valid JSON')) return null;
      if (attempt >= 4 || !e.message.contains('busy')) rethrow;
      await Future.delayed(const Duration(seconds: 30));
    }
  }
}

void main() {
  final key = Platform.environment['GEMINI_API_KEY'] ?? '';
  final dir = Platform.environment['HAND_DIR'] ?? '';
  final limit = int.tryParse(Platform.environment['HAND_LIMIT'] ?? '') ?? 1000;
  test('handwriting false-alarm rate', () async {
    final manifest = (jsonDecode(File('$dir/manifest.json').readAsStringSync()) as List).cast<Map>().take(limit).toList();
    final coach = Coach(Ai(AiConfig(key: key)));
    var falseFlags = 0, correct = 0, caught = 0, wrong = 0, unusable = 0;
    final log = StringBuffer();
    for (final p in manifest) {
      final nb = Notebook(id: 'n', title: p['concept'], concept: p['concept'], pages: [NbPage(id: 'p')]);
      final png = base64Encode(File('$dir/${p['file']}').readAsBytesSync());
      final flags = await spotPaced(coach, nb, png);
      final isWrong = (p['slip'] as String).isNotEmpty;
      if (flags == null) { unusable++; log.writeln('${p['file']} UNUSABLE'); continue; }
      if (isWrong) { wrong++; if (flags.isNotEmpty) caught++; log.writeln('${p['file']} slip -> ${flags.isEmpty ? 'MISSED' : 'caught: ${flags.first.quote}'}'); }
      else { correct++; if (flags.isNotEmpty) { falseFlags++; log.writeln('${p['file']} FALSE ALARM: "${flags.first.quote}" ${flags.first.message}'); } else { log.writeln('${p['file']} ok'); } }
    }
    final report = 'HANDWRITING: false alarms $falseFlags/$correct, caught $caught/$wrong, unusable $unusable\n$log';
    File(Platform.environment['HAND_REPORT'] ?? '$dir/report.txt').writeAsStringSync(report);
    // ignore: avoid_print
    print(report);
  }, skip: key.isEmpty || dir.isEmpty ? 'set GEMINI_API_KEY and HAND_DIR' : false, timeout: const Timeout(Duration(minutes: 60)));
}
