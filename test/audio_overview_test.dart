import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learnloop/src/audio.dart';
import 'package:learnloop/src/docview.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';

Notebook nb() => Notebook(id: 'n', title: 'Calc', sources: [
      Paper(id: 'a', title: 'Chain rule primer', kind: 'note', abstract: 'The derivative of f of g of x is f prime of g of x times g prime of x.', year: 2020),
    ]);

Ai fakeJson(Map reply) => Ai(AiConfig(key: 'k'), client: MockClient((_) async => http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode(reply)}}]}), 200)));

class FakePlayer implements WavPlayer {
  final ctl = StreamController<void>.broadcast();
  int plays = 0, stops = 0;
  @override
  Stream<void> get done => ctl.stream;
  @override
  Future<void> play(Uint8List wav) async => plays++;
  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> dispose() async {}
}

void main() {
  test('audioTurns keeps text, forces the speaker to Alex or Sam, and rejects a script that is too short', () {
    final t = audioTurns([
      {'who': 'Alex', 'text': 'What is the chain rule?'},
      {'who': 'sam', 'text': '  It multiplies   by the inner derivative. '},
      {'who': 'Dr. Who', 'text': 'Why does that matter?'},
      {'who': 'Sam', 'text': 'Because slopes compose.'},
      {'who': 'Sam', 'text': ''},
      'junk',
    ]);
    expect(t.map((e) => e['who']), ['Alex', 'Sam', 'Alex', 'Sam']);
    expect(t[1]['text'], 'It multiplies by the inner derivative.');
    expect(() => audioTurns([{'who': 'Alex', 'text': 'Hi'}]), throwsA(isA<AiException>()));
  });

  test('audioScript builds an audio artifact with the two hosts', () async {
    final a = await Coach(fakeJson({
      'title': 'Chain rule in plain words',
      'turns': [
        {'who': 'Alex', 'text': 'So what is the chain rule?'}, {'who': 'Sam', 'text': 'It handles a function inside a function.'},
        {'who': 'Alex', 'text': 'And how do I use it?'}, {'who': 'Sam', 'text': 'Multiply by the inner derivative.'},
      ],
    })).audioScript(nb());
    expect(a.kind, 'audio');
    expect(a.title, 'Chain rule in plain words');
    expect(a.data['hosts'], ['Alex', 'Sam']);
    expect((a.data['turns'] as List).length, 4);
  });

  test('speak sends two voices, splits long scripts, and joins the sound into one WAV at the speech rate', () async {
    final bodies = <Map>[];
    final pcm = Uint8List(48000); // one second at 24 kHz
    final ai = Ai(AiConfig(key: 'k'), client: MockClient((r) async {
      bodies.add(jsonDecode(r.body));
      return http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'inlineData': {'mimeType': 'audio/L16;codec=pcm;rate=24000', 'data': base64Encode(pcm)}}]}}]}), 200);
    }));
    final turns = [for (var i = 0; i < 8; i++) {'who': i.isEven ? 'Alex' : 'Sam', 'text': 'Turn number $i.'}];
    final wav = await ai.speak(turns, ['Alex', 'Sam']);
    expect(bodies.length, 2, reason: '8 turns are sent as 6 + 2');
    final cfg = bodies.first['generationConfig'] as Map;
    expect(cfg['responseModalities'], ['AUDIO']);
    final voices = (((cfg['speechConfig'] as Map)['multiSpeakerVoiceConfig'] as Map)['speakerVoiceConfigs'] as List);
    expect(voices.map((v) => v['speaker']), ['Alex', 'Sam']);
    expect(voices[0]['voiceConfig']['prebuiltVoiceConfig']['voiceName'], isNot(voices[1]['voiceConfig']['prebuiltVoiceConfig']['voiceName']));
    expect(bodies.first['contents'][0]['parts'][0]['text'], allOf(contains('Alex: Turn number 0.'), contains('Sam: Turn number 1.')));
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(wavSeconds(wav, rate: speechRate), 2);
  });

  test('speak reports a missing speech model and an empty reply as friendly errors', () async {
    final turns = [for (var i = 0; i < 4; i++) {'who': 'Alex', 'text': 'Hello $i'}];
    final gone = Ai(AiConfig(key: 'k'), client: MockClient((_) async => http.Response('', 404)));
    await expectLater(gone.speak(turns, ['Alex', 'Sam']), throwsA(isA<AiException>().having((e) => e.message, 'message', contains('404'))));
    final empty = Ai(AiConfig(key: 'k'), client: MockClient((_) async => http.Response(jsonEncode({'candidates': []}), 200)));
    await expectLater(empty.speak(turns, ['Alex', 'Sam']), throwsA(isA<AiException>().having((e) => e.message, 'message', contains('no audio'))));
  });

  testWidgets('audio view: words always show; without sound it offers to make it; with sound it plays and stops', (t) async {
    final box = await t.runAsync(() async {
      Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
      return Hive.openBox<String>('aud${DateTime.now().microsecondsSinceEpoch}');
    });
    AudioStore.useBox(box!);
    final a = Artifact(id: 'ar1', kind: 'audio', title: 'Chain rule in plain words', data: {
      'hosts': ['Alex', 'Sam'],
      'turns': [{'who': 'Alex', 'text': 'So what is the chain rule?'}, {'who': 'Sam', 'text': 'A function inside a function.'}],
    });
    final fp = FakePlayer();
    var made = 0;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AudioView(a, player: fp, onMake: () async { made++; AudioStore.useBox(box); await t.runAsync(() => AudioStore.put('ar1', wavFromPcm(Uint8List(96000), rate: speechRate))); })))));
    expect(find.text('So what is the chain rule?'), findsOneWidget);
    expect(find.textContaining('No sound on this device yet'), findsOneWidget);
    await t.tap(find.text('Make the audio'));
    await t.pump();
    await t.pump();
    expect(made, 1);
    expect(find.text('Make the audio'), findsNothing);
    expect(find.textContaining('0:02'), findsOneWidget);
    await t.tap(find.byIcon(Icons.play_arrow_rounded));
    await t.pump();
    expect(fp.plays, 1);
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    fp.ctl.add(null);
    await t.pump();
    await t.pump();
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
  });
}
