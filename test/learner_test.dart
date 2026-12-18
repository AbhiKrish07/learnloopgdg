// The learner model must reach the Coach: history in, history in the prompt.
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hive_ce/hive.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';
import 'package:learnloop/src/store.dart';

Future<Store> store() async {
  SharedPreferences.setMockInitialValues({});
  Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
  final box = await Hive.openBox<String>('t${DateTime.now().microsecondsSinceEpoch}');
  return Store(await SharedPreferences.getInstance(), box, 'u');
}

void main() {
  test('profile is empty without history and summarises slips, level and retests with it', () async {
    final s = await store();
    expect(s.learnerProfile('Chain rule'), '');
    final nb = Notebook(id: 'n', title: 'Calc', concept: 'Chain rule', pages: [
      NbPage(id: 'p1', flags: [
        Flag(id: 'a', message: 'm', pattern: 'Forgets the inner derivative', concept: 'Chain rule', status: 'fixed'),
        Flag(id: 'b', message: 'm', pattern: 'Forgets the inner derivative', concept: 'Chain rule'),
        Flag(id: 'c', message: 'm', pattern: 'Sign slip', concept: 'Derivatives'),
        Flag(id: 'd', message: 'm', pattern: 'Ignored', concept: 'Chain rule', status: 'dismissed'),
      ]),
    ]);
    s.notebooks = [nb];
    s.evidence = [Evidence('retest_fail', 'Chain rule', 'x'), Evidence('retest_pass', 'Chain rule', 'y')];
    final p = s.learnerProfile('chain RULE');
    expect(p, contains('Forgets the inner derivative" x2 (not fixed yet)'));
    expect(p, contains('Retests: 1 passed, 1 failed'));
    expect(p, contains('Level on'));
    expect(p, isNot(contains('Sign slip')));
    expect(p, isNot(contains('Ignored')));
  });

  test('the spotter sends the history to the model only when there is some', () async {
    final bodies = <String>[];
    Ai ai() => Ai(AiConfig(key: 'k'), client: MockClient((r) async {
          bodies.add(r.body);
          return http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode({'flags': []})}}]}), 200);
        }));
    final nb = Notebook(id: 'n', title: 'Calc', concept: 'Chain rule', pages: [NbPage(id: 'p', text: 'd/dx sin(x^2) = cos(x^2)')]);
    await Coach(ai()).spot(nb.pages.first, nb);
    expect(bodies.last, isNot(contains('<history>')));
    await Coach(ai()).spot(nb.pages.first, nb, profile: 'Slips seen before: "Forgets the inner derivative" x3 (not fixed yet).');
    expect(bodies.last, contains('<history>'));
    expect(bodies.last, contains('Forgets the inner derivative'));
    expect(bodies.last, contains('reuse that exact pattern label'));
  });
}
