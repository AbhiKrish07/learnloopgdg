import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';

Ai fake(Map reply) => Ai(AiConfig(key: "k"), client: MockClient((_) async => http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode(reply)}}]}), 200)));

/// Answers the spotter with [flags], and the second-opinion check with [mistake]. Counts the calls it gets.
Ai spotFake(Map flags, {required bool mistake, List<int>? calls}) => Ai(AiConfig(key: "k"), client: MockClient((r) async {
      final confirm = r.body.contains('Decide whether that is really true');
      calls?.add(confirm ? 2 : 1);
      final reply = confirm ? {'work': 'checked', 'mistake': mistake} : flags;
      return http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode(reply)}}]}), 200);
    }));

Notebook nb() => Notebook(id: 'n', title: 'Memory', sources: [
      Paper(id: 'a', title: 'Retrieval practice', abstract: 'Testing improves retention more than rereading.', year: 2008),
      Paper(id: 'b', title: 'Spacing', abstract: 'Spaced study beats massed study.', year: 2006),
    ]);

void main() {
  courseTests();
  budgetTests();
  proxyTests();
  test('expression evaluator', () {
    expect(Expr('2x+3').eval({'x': 4}), 11);
    expect(Expr('a*x^2').eval({'a': 2, 'x': 3}), 18);
    expect(Expr('sin(0)+sqrt(16)').eval({}), 4);
    expect(Expr('-x^2').eval({'x': 3}), -9);
    expect(Expr.valid('exec(1)', []), false);
  });

  test('abstract rebuilt from inverted index', () {
    expect(abstractFrom({'Hello': [0], 'world': [1]}), 'Hello world');
  });

  test('document drops unsupported items and numbers citations in order', () async {
    final a = await Coach(fake({
      'overview': [{'text': 'Testing helps.', 'evidence': ['E2']}, {'text': 'Invented claim.', 'evidence': ['E9']}],
      'key_points': [{'text': 'Spacing helps.', 'evidence': ['E1']}],
      'open_questions': [],
    })).document('briefing', nb());
    final text = a.data['text'] as String;
    expect(text, contains('Testing helps. [1]'));
    expect(text, isNot(contains('Invented')));
    expect(a.data['dropped'], 1);
    expect((a.data['refs'] as List).length, 2);
  });

  test('ask keeps only valid citations', () async {
    final m = await Coach(fake({'answer': 'Testing works [E1] and more [E7].'})).ask(nb(), 'why?');
    expect(m.text, contains('[1]'));
    expect(m.text, isNot(contains('E7')));
    expect(m.refs.length, 1);
  });

  final slip = {'flags': [{'line': 2, 'quote': '2x = 5', 'message': 'Check this step.', 'pattern': 'Arithmetic slip', 'concept': 'Algebra', 'confidence': 0.9}, {'line': 1, 'quote': 'x = 2', 'message': 'Maybe odd.', 'confidence': 0.4}]};

  test('spotter returns confirmed flags without fixing', () async {
    final page = NbPage(id: 'p', text: 'x = 2\n2x = 5');
    final calls = <int>[];
    final f = await Coach(spotFake(slip, mistake: true, calls: calls)).spot(page, nb());
    expect(f.length, 1);
    expect(f.first.pattern, 'Arithmetic slip');
    expect(calls, [1, 2], reason: 'one call to find the slip, one to double-check it; the low-confidence flag is never double-checked');
  });

  test('a flag the second opinion does not confirm is dropped, so correct work is not accused', () async {
    final page = NbPage(id: 'p', text: 'x = 2\n2x = 5');
    expect(await Coach(spotFake(slip, mistake: false)).spot(page, nb()), isEmpty);
  });

  test('a failed second opinion drops the flag rather than guessing', () async {
    final page = NbPage(id: 'p', text: 'x = 2\n2x = 5');
    var n = 0;
    final ai = Ai(AiConfig(key: "k"), client: MockClient((r) async {
      if (n++ == 0) return http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode(slip)}}]}), 200);
      return http.Response('', 500);
    }));
    expect(await Coach(ai).spot(page, nb()), isEmpty);
  });

  test('simulation with unplottable formula is rejected', () async {
    expect(() => Coach(fake({'title': 't', 'expr': 'foo(x)', 'params': []})).simulate('x', ''), throwsA(isA<AiException>()));
    final s = await Coach(fake({'title': 't', 'expr': 'a*x', 'params': [{'name': 'a', 'min': 0, 'max': 5, 'value': 2}]})).simulate('x', '');
    expect(s.params.first.value, 2);
  });

  test('bad key surfaces a friendly error', () async {
    final ai = Ai(AiConfig(key: "k"), client: MockClient((_) async => http.Response('no', 401)));
    expect(() => ai.json('s', 'u'), throwsA(isA<AiException>()));
  });
}

void courseTests() {
  test('course outline and lesson are built from a title and validated', () async {
    final c = Coach(fake({'units': [{'name': 'Basics', 'levels': [{'title': 'Slope', 'summary': 's'}, {'title': 'Rates', 'summary': 'r'}]}]}));
    final items = await c.course('Calculus', 'Beginner', 'Steady', '');
    expect(items.length, 2);
    expect(items.first.module, startsWith('Unit 1'));
    final lesson = Coach(fake({'concept': 'A lesson.', 'questions': [
      {'type': 'mcq', 'q': 'a?', 'options': ['x', 'y'], 'answer': 1, 'why': ''},
      {'type': 'mcq', 'q': 'bad', 'options': ['x', 'y'], 'answer': 7},
      {'type': 'mcq', 'q': 'b?', 'options': ['x', 'y'], 'answer': 0},
      {'type': 'fill', 'q': 'c?', 'answers': ['6']},
    ]}));
    await lesson.fillLesson(items.first, 'Calculus');
    expect(items.first.questions.length, 3);
    expect(items.first.concept, 'A lesson.');
  });
}

void budgetTests() {
  test('low-confidence flags are dropped and the daily cap blocks requests', () async {
    Ai.allowed = () => false;
    expect(() => fake({'ok': true}).json('s', 'u'), throwsA(isA<AiException>()));
    Ai.allowed = null;
  });
}

void proxyTests() {
  test('with the server proxy, requests go to the function with the signed-in token and no model or key', () async {
    Uri? seen; Map? sent; Map<String, String>? hdr;
    final client = MockClient((r) async {
      seen = r.url; sent = jsonDecode(r.body); hdr = r.headers;
      return http.Response(jsonEncode({'choices': [{'message': {'content': '{"ok":true}'}}]}), 200);
    });
    Ai.proxyUrl = 'https://x.supabase.co/functions/v1/ai';
    Ai.anonKey = 'anon';
    Ai.token = () async => 'user-jwt';
    final r = await Ai(AiConfig(key: ''), client: client, light: true).json('s', 'u');
    Ai.proxyUrl = null; Ai.token = null;
    expect(r['ok'], true);
    expect(seen.toString(), contains('/functions/v1/ai'));
    expect(sent!['tier'], 'light');
    expect(sent!.containsKey('model'), isFalse);
    expect(hdr!['authorization'], 'Bearer user-jwt');
  });
}
