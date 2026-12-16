import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/buddy.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  petTests();
  testWidgets('the buddy draws in every mood without errors', (t) async {
    for (final m in Mood.values) {
      await t.pumpWidget(MaterialApp(home: Center(child: Buddy(size: 80, mood: m, shadow: true))));
      await t.pump(const Duration(milliseconds: 900));
    }
    expect(find.byType(Buddy), findsOneWidget);
  });

  test('notebook folders survive save and load; old data loads with no folder', () {
    final n = Notebook(id: 'n', title: 'T', folder: 'Semester 2');
    expect(Notebook.fromJson(jsonDecode(jsonEncode(n.toJson()))).folder, 'Semester 2');
    final old = n.toJson()..remove('folder');
    expect(Notebook.fromJson(old).folder, '');
  });

  test('study tools refuse empty notes and return the text', () async {
    final c = Coach(Ai(AiConfig(key: 'AIzaTest'), client: MockClient((r) async => http.Response(jsonEncode({'choices': [{'message': {'content': '{"text":"- point one"}'}}]}), 200))));
    expect(() => c.study('summary', 'hi'), throwsA(isA<AiException>()));
    expect(await c.study('summary', 'Backprop sends gradients backwards through the graph using the chain rule.'), '- point one');
  });
}

void petTests() {
  testWidgets('every pet draws in every mood', (t) async {
    for (final p in Pet.values) {
      petChoice.value = p;
      for (final m in Mood.values) {
        await t.pumpWidget(MaterialApp(home: Center(child: Buddy(size: 80, mood: m, shadow: true))));
        await t.pump(const Duration(milliseconds: 500));
      }
    }
    petChoice.value = Pet.ghost;
  });
}
