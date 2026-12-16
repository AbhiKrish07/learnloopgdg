import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';

void main() {
  test('a paraphrased question finds the right passage through meaning, not shared words', () {
    final nb = Notebook(id: 'n', title: 't', sources: [
      Paper(id: 'a', title: 'Doc', kind: 'pdf', passages: [
        {'page': 1, 'text': List.filled(20, 'apples oranges bananas fruit market').join(' ')},
        {'page': 2, 'text': List.filled(20, 'gradients flow backwards through layers').join(' ')},
      ], vecs: [
        [127, 0, 0],
        [0, 127, 0],
      ]),
    ], pages: [NbPage(id: 'p', text: '')]);
    // No word in the question appears in either passage, so keyword search alone cannot tell them apart.
    final ev = evidenceFor(nb, query: 'how does error propagate', k: 1, queryVec: [0, 120, 10]);
    expect(ev.single.title, contains('p. 2'));
  });

  test('embeddings are requested in batches and stored as small integers', () async {
    var calls = 0;
    final client = MockClient((r) async {
      calls++;
      final n = (jsonDecode(r.body)['input'] as List).length;
      return http.Response(jsonEncode({'data': [for (var i = 0; i < n; i++) {'embedding': List.generate(300, (j) => j == 0 ? 1.0 : 0.0)}]}), 200);
    });
    final v = await Ai(AiConfig(key: 'AIzaTest'), client: client).embed(List.generate(150, (i) => 'text $i'));
    expect(calls, 2);
    expect(v.length, 150);
    expect(v.first.length, 256);
    expect(v.first.first, 127);
  });

  test('a scanned PDF is read page by page and capped', () async {
    final client = MockClient((r) async {
      expect(r.headers['x-goog-api-key'], 'AIzaTest');
      expect(jsonDecode(r.body)['contents'][0]['parts'][0]['inline_data']['mime_type'], 'application/pdf');
      final pages = {'pages': [for (var i = 1; i <= 25; i++) {'page': i, 'text': 'Page $i text about derivatives and limits.'}]};
      return http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'text': jsonEncode(pages)}]}}]}), 200);
    });
    final out = await Ai(AiConfig(key: 'AIzaTest'), client: client).ocrPdf(List.filled(500, 1));
    expect(out.length, 20);
    expect(out.first['page'], 1);
    expect(out.first['text'], contains('derivatives'));
  });

  test('embeddings survive saving and loading a source', () {
    final p = Paper(id: 'a', title: 'T', kind: 'pdf', passages: [{'page': 1, 'text': 'x'}], vecs: [[1, -2, 3]]);
    final back = Paper.fromJson(jsonDecode(jsonEncode(p.toJson())));
    expect(back.vecs, [[1, -2, 3]]);
  });
}
