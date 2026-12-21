import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wrenote/src/home.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/store.dart';

void main() {
  testWidgets('library search finds a notebook by the text of its sources and the titles of its study material', (t) async {
    final s = (await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
      final st = Store(await SharedPreferences.getInstance(), await Hive.openBox<String>('s${DateTime.now().microsecondsSinceEpoch}'), 'u');
      st.notebooks
        ..add(Notebook(id: 'a', title: 'Alpha notes', sources: [Paper(id: 'p', title: 'Reader', kind: 'doc', passages: [{'page': 1, 'text': 'Mitochondria produce ATP.'}])]))
        ..add(Notebook(id: 'b', title: 'Beta notes', artifacts: [Artifact(id: 'x', kind: 'quiz', title: 'Photosynthesis quiz', data: {})]))
        ..add(Notebook(id: 'c', title: 'Gamma notes'));
      return st;
    }))!;
    await t.binding.setSurfaceSize(const Size(900, 900));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Library(s))));
    await t.pump();
    expect(find.text('Gamma notes'), findsWidgets);
    await t.enterText(find.byType(TextField).first, 'mitochondria');
    await t.pump();
    expect(find.text('Alpha notes'), findsWidgets);
    expect(find.text('Gamma notes'), findsNothing);
    await t.enterText(find.byType(TextField).first, 'photosynthesis');
    await t.pump();
    expect(find.text('Beta notes'), findsWidgets);
    expect(find.text('Alpha notes'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => Future.delayed(const Duration(milliseconds: 800)));
    await t.pump(const Duration(seconds: 1));
  });
}
