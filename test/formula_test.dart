import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/page_sheet.dart';

void main() {
  test('only text wrapped in dollar signs is a formula', () {
    expect(formulaOf(r'$x^2 + 1$'), 'x^2 + 1');
    expect(formulaOf(r'$$\frac{a}{b}$$'), r'\frac{a}{b}');
    expect(formulaOf(r'  $e^{i\pi}$  '), r'e^{i\pi}');
    expect(formulaOf('It costs 5'), isNull);
    expect(formulaOf(r'It costs $5'), isNull);
    expect(formulaOf(r'$5 and $6'), isNull);
    expect(formulaOf(r'$$'), isNull);
    expect(formulaOf(r'$ $'), isNull);
    expect(formulaOf(''), isNull);
  });
  testWidgets('a formula box draws as maths; plain and broken ones fall back to text', (t) async {
    Widget box(String text) => MaterialApp(home: Scaffold(body: BoxText(TextBox(id: 'a', x: 0, y: 0, text: text))));
    await t.pumpWidget(box(r'$\frac{a}{b}$'));
    expect(find.byType(Math), findsOneWidget);
    await t.pumpWidget(box('plain words'));
    expect(find.byType(Math), findsNothing);
    expect(find.text('plain words'), findsOneWidget);
    await t.pumpWidget(box(r'$\frac{a$'));
    expect(find.byType(Math), findsOneWidget);
    expect(tester(t), isNull);
  });
}

Object? tester(WidgetTester t) => t.takeException(); // a broken formula must show as text, not crash
