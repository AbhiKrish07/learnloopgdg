import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';
import 'package:learnloop/src/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory dir;
  late Box<String> box;
  late SharedPreferences prefs;
  late Store store;
  late Notebook nb;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('notebook_memory');
    Hive.init(dir.path);
    box = await Hive.openBox<String>('memory');
    SharedPreferences.setMockInitialValues({
      'consent': true,
      'key': 'mock-key',
    });
    prefs = await SharedPreferences.getInstance();
    store = Store(prefs, box, 'ada');
    nb = store.add('Physics', 'Mechanics');
    await store.flush();
  });

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  test(
    'memory remains available when PDF passages outnumber retrieval slots',
    () {
      nb.memory = 'Lab constant is 9.8';
      nb.sources.add(
        Paper(
          id: 'book',
          title: 'Book',
          kind: 'pdf',
          passages: [
            for (var i = 1; i <= 14; i++) {'page': i, 'text': 'chapter $i'},
          ],
        ),
      );
      final matches = evidenceFor(nb, query: 'chapter 10', k: 2);
      expect(matches, hasLength(2));
      expect(matches.map((p) => p.id), contains('memory'));
      expect(matches.map((p) => p.title), contains('Book, p. 10'));
    },
  );

  test('legacy notebooks and short typed notes remain usable', () {
    final old = Notebook.fromJson(nb.toJson()..remove('memory'));
    expect(old.memory, isEmpty);
    expect(evidenceFor(old), isEmpty);
    old.pages.first.text = 'F = ma';
    expect(evidenceFor(old).single.abstract, 'F = ma');
  });

  test(
    'memory is editable, removable and scoped by notebook and account',
    () async {
      final other = store.add('Biology', 'Plants');
      await store.saveMemory(nb, '  g = 9.8  ');
      expect(evidenceFor(other), isEmpty);
      expect(Store(prefs, box, 'ben').notebooks, isEmpty);
      Notebook reload() => Store(prefs, box, 'ada').notebooks.last;
      await box.close();
      box = await Hive.openBox<String>('memory');
      store = Store(prefs, box, 'ada');
      nb = store.notebooks.last;
      expect(nb.memory, 'g = 9.8');
      await store.saveMemory(nb, 'g = 10');
      expect(evidenceFor(reload()).single.abstract, 'g = 10');
      await store.saveMemory(nb, ' ');
      expect(evidenceFor(reload()), isEmpty);
    },
  );

  test(
    'legacy device consent does not authorize other accounts or providers',
    () async {
      await store.saveMemory(nb, 'Private note');
      expect(store.consent, isFalse);
      expect(await store.askNotebook(nb, 'Can you see it?'), isFalse);
      await store.setPref('consent', true);
      expect(Store(prefs, box, 'ada').consent, isTrue);
      expect(Store(prefs, box, 'ben').consent, isFalse);
      await store.saveConfig(AiConfig(provider: 'OpenAI', key: 'other-key'));
      expect(store.consent, isFalse);
    },
  );

  test('provider gets only the active memory, recent chat and one copy of the question', () async {
    await store.setPref('consent', true);
    await store.saveMemory(store.add('Other', ''), 'unrelated');
    nb.chat.addAll([
      Msg('user', 'too old'),
      for (var i = 0; i < 6; i++) Msg('user', 'previous $i'),
    ]);
    nb.sources.add(
      Paper(id: 'excluded', title: 'Excluded', abstract: 'hidden source'),
    );
    await store.saveMemory(nb, 'Lab constant is 9.8');
    final restored = Store(prefs, box, 'ada');
    String? prompt;
    final client = MockClient((request) async {
      prompt = jsonDecode(request.body)['messages'].last['content'];
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'content': '{"answer":"9.8 [E1]"}'},
            },
          ],
        }),
        200,
      );
    });
    final saved = await http.runWithClient(
      () => restored.askNotebook(
        restored.notebooks.last,
        'Which constant?',
        only: {'selected'},
      ),
      () => client,
    );
    expect(saved, isTrue);
    expect(prompt, contains('Lab constant is 9.8'));
    expect(prompt, contains('previous 5'));
    expect(prompt, isNot(contains('too old')));
    expect(prompt, isNot(contains('unrelated')));
    expect(prompt, isNot(contains('hidden source')));
    expect(prompt, isNot(contains('mock-key')));
    expect('Which constant?'.allMatches(prompt!), hasLength(1));
    final chat = Store(prefs, box, 'ada').notebooks.last.chat;
    expect(chat[chat.length - 2].text, 'Which constant?');
    expect(chat.last.text, '9.8 [1]');
    expect(chat.last.refs.single.id, 'memory');
    await restored.clearChat(restored.notebooks.last);
    final cleared = Store(prefs, box, 'ada').notebooks.last;
    expect(cleared.chat, isEmpty);
    expect(cleared.memory, 'Lab constant is 9.8');
  });

  test(
    'failed requests leave no partial turn and release the pending state',
    () async {
      await store.setPref('consent', true);
      await store.saveMemory(nb, 'Lab data');
      await expectLater(
        http.runWithClient(
          () => store.askNotebook(nb, 'What?'),
          () => MockClient((_) async => http.Response('error', 401)),
        ),
        throwsA(isA<AiException>()),
      );
      expect(store.asking(nb), isFalse);
      expect(nb.chat, isEmpty);
      expect(Store(prefs, box, 'ada').notebooks.single.chat, isEmpty);
    },
  );
}
