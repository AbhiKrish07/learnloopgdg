import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/store.dart';
import 'package:wrenote/src/trash.dart';

void main() {
  test('trash window keeps 30 days and counts days left', () {
    final now = DateTime(2026, 12, 22);
    final a = TrashItem(Notebook(id: 'a', title: 'A'), now.subtract(const Duration(days: 5)));
    final b = TrashItem(Notebook(id: 'b', title: 'B'), now.subtract(const Duration(days: 31)));
    expect(keepRecent([a, b], now: now).map((t) => t.nb.id), ['a']);
    expect(daysLeft(a, now: now), 25);
    expect(daysLeft(b, now: now), 0);
  });

  test('delete goes to trash, restore brings it back with its pages, and it survives a restart', () async {
    SharedPreferences.setMockInitialValues({});
    Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
    final p = await SharedPreferences.getInstance();
    final box = await Hive.openBox<String>('t${DateTime.now().microsecondsSinceEpoch}');
    final s = Store(p, box, 'u')..add('Chain rule', 'Calculus');
    final nb = s.notebooks.single;
    final pages = nb.pages.length;
    s.remove(nb);
    expect(s.notebooks, isEmpty);
    expect(s.trash.length, 1);
    await s.flush();
    final again = Store(p, box, 'u');
    expect(again.notebooks, isEmpty);
    expect(again.trash.single.nb.title, 'Chain rule');
    again.restore(again.trash.single);
    expect(again.notebooks.single.pages.length, pages);
    expect(again.trash, isEmpty);
    again.remove(again.notebooks.single);
    again.deleteForever(again.trash.single);
    expect(again.trash, isEmpty);
    await again.flush();
    expect(Store(p, box, 'u').trash, isEmpty);
    // A different account never sees this account's trash.
    s.remove(Store(p, box, 'u').notebooks.isEmpty ? (s..add('X', '')).notebooks.first : s.notebooks.first);
    await s.flush();
    expect(Store(p, box, 'other').trash, isEmpty);
  });
}
