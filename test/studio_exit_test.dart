import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/store.dart';
import 'package:learnloop/src/studio.dart';

void main() {
  testWidgets('an open feed or quiz can always be closed: pinned back button, close button, and the system back gesture', (t) async {
    final s = (await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
      return Store(await SharedPreferences.getInstance(), await Hive.openBox<String>('x${DateTime.now().microsecondsSinceEpoch}'), 'u');
    }))!;
    final nb = Notebook(id: 'n', title: 'Calc', artifacts: [
      Artifact(id: 'f', kind: 'feed', title: 'Study feed', data: {'cards': [for (var i = 0; i < 6; i++) {'type': 'fact', 'title': 'Idea $i', 'text': 'Text $i'}]}),
      Artifact(id: 'q', kind: 'quiz', title: 'Quiz', data: {'questions': [for (var i = 0; i < 8; i++) {'q': 'Q$i', 'options': ['a', 'b'], 'answer': 0, 'why': ''}]}),
    ]);
    await t.binding.setSurfaceSize(const Size(420, 800));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StudioView(s, nb))));
    await t.scrollUntilVisible(find.text('Study feed').last, 400, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Study feed').last);
    await t.pumpAndSettle();
    expect(find.text('Back to studio'), findsOneWidget);
    // Swiping inside the feed must not be able to hide the back button.
    await t.drag(find.byKey(const ValueKey('feed0')), const Offset(0, -400));
    await t.pumpAndSettle();
    expect(find.text('Back to studio'), findsOneWidget);
    await t.tap(find.text('Back to studio'));
    await t.pumpAndSettle();
    expect(find.text('Back to studio'), findsNothing);

    // A long quiz: scroll to the bottom, the pinned close button is still there.
    await t.scrollUntilVisible(find.text('Quiz').last, 400, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Quiz').last);
    await t.pumpAndSettle();
    await t.drag(find.text('Q0'), const Offset(0, -1500));
    await t.pumpAndSettle();
    expect(find.byTooltip('Close'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    expect(find.text('Back to studio'), findsNothing);

    // The system back gesture closes the open item and stays in the studio.
    await t.scrollUntilVisible(find.text('Study feed').last, 400, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Study feed').last);
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Back to studio'), findsNothing);
    expect(find.text('Sources'), findsWidgets);
    await t.binding.setSurfaceSize(null);
  });
}
