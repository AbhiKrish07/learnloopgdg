import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wrenote/src/home.dart';
import 'package:wrenote/src/ontology.dart';
import 'package:wrenote/src/placement.dart';
import 'package:wrenote/src/store.dart';

void main() {
  testWidgets('placement quiz: six adaptive questions, wrong answers name the mistake, results land in Growth with a next step', (t) async {
    final s = (await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
      return Store(await SharedPreferences.getInstance(), await Hive.openBox<String>('p${DateTime.now().microsecondsSinceEpoch}'), 'u');
    }))!;
    await t.binding.setSurfaceSize(const Size(500, 900));
    await t.pumpWidget(MaterialApp(home: PlacementQuiz(s)));
    var sawMistake = false;
    for (var q = 0; q < 6; q++) {
      expect(find.textContaining('Question ${q + 1} of 6'), findsOneWidget);
      // Always pick the first wrong option, so every answer should name a specific mistake.
      final stem = (t.widget<Text>(find.byWidgetPredicate((w) => w is Text && Ontology.instance.concepts.any((c) => c.items.any((i) => i.stem == w.data)))).data)!;
      final item = Ontology.instance.concepts.expand((c) => c.items).firstWhere((i) => i.stem == stem);
      await t.tap(find.text(item.options.firstWhere((o) => !o.correct).text));
      await t.pump();
      if (find.textContaining('This usually means').evaluate().isNotEmpty) sawMistake = true;
      await t.tap(find.text(q == 5 ? 'See result' : 'Next'));
      await t.pump();
    }
    expect(sawMistake, true);
    expect(find.text('0 of 6 right'), findsOneWidget);
    expect(find.textContaining('Mistakes to work on'), findsOneWidget);
    expect(s.evidence.where((e) => e.kind == 'calib_wrong').length, 6);
    // Growth now has evidence, so it shows a next step.
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Growth(s))));
    await t.pump();
    expect(find.textContaining('Go back to'), findsWidgets);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 800)));
    await t.pump(const Duration(seconds: 1));
  });
}
