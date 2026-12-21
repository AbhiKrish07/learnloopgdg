import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/services.dart';

http.Response ok(Map j) => http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode(j)}}]}), 200);

void main() {
  tearDown(() { Ai.localUrl = ''; Ai.localModel = ''; });

  test('hosted AI down: the local model answers, and only text is sent to it', () async {
    Ai.localUrl = 'http://localhost:11434/v1/';
    Ai.localModel = 'llama3.1';
    final hosts = <String>[];
    Map? sent;
    final ai = Ai(AiConfig(key: 'k'), client: MockClient((r) async {
      hosts.add(r.url.host);
      if (r.url.host == 'localhost') { sent = jsonDecode(r.body) as Map; return ok({'from': 'local'}); }
      return http.Response('down', 503);
    }));
    final r = await ai.json('sys', 'hello');
    expect(r['from'], 'local');
    expect(sent!['model'], 'llama3.1');
    expect(hosts.where((h) => h == 'localhost').length, 1);
    expect(hosts.contains('generativelanguage.googleapis.com'), true);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('no local model set: the hosted error is shown as before', () async {
    final ai = Ai(AiConfig(key: 'k'), client: MockClient((r) async => http.Response('down', 503)));
    await expectLater(ai.json('s', 'u'), throwsA(isA<AiException>()));
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('hosted works: the local model is never contacted', () async {
    Ai.localUrl = 'http://localhost:11434/v1';
    Ai.localModel = 'llama3.1';
    final hosts = <String>[];
    final ai = Ai(AiConfig(key: 'k'), client: MockClient((r) async { hosts.add(r.url.host); return ok({'from': 'hosted'}); }));
    expect((await ai.json('s', 'u'))['from'], 'hosted');
    expect(hosts, ['generativelanguage.googleapis.com']);
  });

  test('a handwriting image is never sent to the local model', () async {
    Ai.localUrl = 'http://localhost:11434/v1';
    Ai.localModel = 'llama3.1';
    final hosts = <String>[];
    final ai = Ai(AiConfig(key: 'k'), client: MockClient((r) async { hosts.add(r.url.host); return http.Response('down', 503); }));
    await expectLater(ai.json('s', 'u', imagePng: 'AAAA'), throwsA(isA<AiException>()));
    expect(hosts.contains('localhost'), false);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a local model that is not running fails quietly into the hosted error', () async {
    Ai.localUrl = 'http://localhost:11434/v1';
    Ai.localModel = 'llama3.1';
    final ai = Ai(AiConfig(key: 'k'), client: MockClient((r) async {
      if (r.url.host == 'localhost') throw Exception('connection refused');
      return http.Response('down', 503);
    }));
    await expectLater(ai.json('s', 'u'), throwsA(isA<AiException>()));
  }, timeout: const Timeout(Duration(seconds: 30)));
}
