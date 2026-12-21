import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/services.dart';

/// First reviewer flags the handwriting; the strict ink check answers with [check].
Ai inkFake(Map check, {List<int>? calls}) => Ai(AiConfig(key: 'k'), client: MockClient((r) async {
      final ink = r.body.contains('Handwriting is easy to misread');
      calls?.add(ink ? 2 : 1);
      final reply = ink
          ? check
          : {'flags': [{'line': 0, 'quote': '2^3 * 2^4 = 2^12', 'message': 'Check the exponent rule.', 'pattern': 'Multiplies exponents', 'concept': 'Exponents', 'y': 300, 'confidence': .95}]};
      return http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode(reply)}}]}), 200);
    }));

Future<List<Flag>> run(Map check) {
  final nb = Notebook(id: 'n', title: 'Exp', pages: [NbPage(id: 'p')]);
  return Coach(inkFake(check)).spot(nb.pages.first, nb, imagePng: 'AAAA');
}

void main() {
  refusalTests();
  test('a handwriting flag survives only when the line is legible, the copy matches, and the maths fails', () async {
    expect(Coach.strictInk, true);
    expect((await run({'transcription': '2^3 * 2^4 = 2^12', 'legible': true, 'work': 'should be 2^7', 'mistake': true})).length, 1);
  });
  test('an unclear character drops the flag, even if the reviewer thinks it is a mistake', () async {
    expect(await run({'transcription': '2^3 * 2^4 = 2^12', 'legible': false, 'work': '', 'mistake': true}), isEmpty);
  });
  test('a different reading of the line drops the flag (the first reviewer misread)', () async {
    expect(await run({'transcription': '2^3 * 2^4 = 2^7', 'legible': true, 'work': 'correct', 'mistake': true}), isEmpty);
  });
  test('legible and right means no flag; an empty reply means no flag', () async {
    expect(await run({'transcription': '2^3 * 2^4 = 2^12', 'legible': true, 'work': '', 'mistake': false}), isEmpty);
    expect(await run({}), isEmpty);
  });
  test('line comparison ignores spaces, case, and multiplication signs', () {
    expect(Coach.sameLine('2^3 × 2^4 = 2^12', '2^3*2^4=2^12'), true);
    expect(Coach.sameLine('x = 5', 'X=5'), true);
    expect(Coach.sameLine('x = 5', 'x = 6'), false);
    expect(Coach.sameLine('', 'x'), false);
  });
}

void refusalTests() {
  test('a refused key says what to do about it', () {
    expect(aiRefusal(403, 'The Gemini API free tier is not available for this project. Please set up billing'), contains('billing'));
    expect(aiRefusal(403, 'Gemini API has not been used in project 1 before or it is disabled'), contains('not enabled'));
    expect(aiRefusal(403, 'User location is not supported'), contains('region'));
    expect(aiRefusal(403, 'something odd'), contains('403'));
  });
}
