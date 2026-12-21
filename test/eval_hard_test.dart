// Measures the Spotter on the evaluation set.
//   GEMINI_API_KEY=your_key flutter test test/eval_hard_test.dart
// Targets from BETA_PLAN.md: hard set: at most 1 false flag on 20 correct pages and at least 7 of 10 subtle slips caught.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/services.dart';

import 'eval_hard_pages.dart';

/// Free-tier keys allow only a few requests a minute: pace the calls and retry when the service is busy.
Future<List<Flag>?> spotPaced(Coach coach, Notebook nb) async {
  for (var attempt = 0; ; attempt++) {
    await Future.delayed(const Duration(seconds: 7));
    try {
      return await coach.spot(nb.pages.first, nb);
    } on AiException catch (e) {
      if (e.message.contains('valid JSON')) return null;
      if (attempt >= 4 || !e.message.contains('busy')) rethrow;
      await Future.delayed(const Duration(seconds: 30));
    }
  }
}

void main() {
  test('hard evaluation set is well formed', () {
    expect(hardPages.where((p) => !p.wrong).length, 20);
    expect(hardPages.where((p) => p.wrong).length, 10);
    for (final p in hardPages.where((p) => p.wrong)) {
      expect(
        p.text,
        contains(p.slip),
        reason: 'slip text must appear in the page: ${p.slip}',
      );
    }
  });

  final key = Platform.environment['GEMINI_API_KEY'] ?? '';
  test(
    'spotter false alarms and catches (hard set)',
    () async {
      final coach = Coach(Ai(AiConfig(key: key), light: true));
      var falseFlags = 0, caught = 0, errors = 0, i = 0;
      final report = StringBuffer();
      for (final p in hardPages) {
        final nb = Notebook(
          id: 'n${i++}',
          title: p.concept,
          concept: p.concept,
          pages: [NbPage(id: 'p', text: p.text)],
        );
        final flags = await spotPaced(coach, nb);
        if (flags == null) {
          errors++;
          continue;
        }
        if (!p.wrong && flags.isNotEmpty) {
          falseFlags++;
          report.writeln(
            'FALSE ALARM  [${p.concept}] ${p.text.replaceAll('\n', ' | ')}\n    -> ${flags.map((f) => f.message).join(' / ')}',
          );
        }
        if (p.wrong) {
          String n(String t) => t.replaceAll(RegExp(r'\s+'), '');
          final hit = flags.any(
            (f) =>
                f.quote.isNotEmpty &&
                (n(f.quote).contains(n(p.slip)) ||
                    n(p.slip).contains(n(f.quote))),
          );
          if (hit) {
            caught++;
          } else {
            report.writeln(
              'MISSED       [${p.concept}] ${p.text.replaceAll('\n', ' | ')}',
            );
          }
        }
      }
      // ignore: avoid_print
      print(
        '\n=== Spotter evaluation ===\nunusable replies: $errors\nfalse alarms on correct pages: $falseFlags / 20 (target <= 1)\nslips caught: $caught / 10 (target >= 7)\n$report',
      );
      expect(falseFlags, lessThanOrEqualTo(1));
      expect(caught, greaterThanOrEqualTo(7));
    },
    skip: key.isEmpty ? 'set GEMINI_API_KEY to run the evaluation' : null,
    timeout: const Timeout(Duration(minutes: 20)),
  );
}
