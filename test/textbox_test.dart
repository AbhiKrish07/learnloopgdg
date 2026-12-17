import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/page_sheet.dart';
import 'package:learnloop/src/pdf_export.dart';
import 'package:learnloop/src/pdf_import.dart';
import 'ink_test.dart' show mount, drag, at;

void main() {
  testWidgets('tap with the text box tool opens the editor and adds a box', (t) async {
    final (key, pg) = await mount(t, 'box');
    final g = await t.startGesture(at(t, const Offset(200, 300)));
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('New text box'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Mitochondria');
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(pg.boxes.length, 1);
    expect(pg.boxes.first.text, 'Mitochondria');
    expect(pg.boxes.first.x, closeTo(200, 4));
    expect(find.text('Mitochondria'), findsOneWidget);
    key.currentState!.undo();
    expect(pg.boxes, isEmpty);
  });

  testWidgets('dragging a text box moves it, and tapping edits or deletes it', (t) async {
    final box = TextBox(id: 'b', x: 100, y: 200, text: 'Hello');
    final (_, pg) = await mount(t, 'box', page: NbPage(id: 'p', boxes: [box]));
    await drag(t, [const Offset(120, 215), const Offset(200, 260), const Offset(300, 300)]);
    expect(box.x, greaterThan(200));
    expect(box.y, greaterThan(270));
    final g = await t.startGesture(at(t, Offset(box.x + 20, box.y + 15)));
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('Edit text box'), findsOneWidget);
    await t.tap(find.text('Delete'));
    await t.pumpAndSettle();
    expect(pg.boxes, isEmpty);
  });

  test('text boxes save, load and count as page text', () {
    final p = NbPage(id: 'p', text: 'main', boxes: [TextBox(id: 'b', x: 1, y: 2, text: 'note', size: 30, color: 0xFFFF0000)]);
    final back = NbPage.fromJson(jsonDecode(jsonEncode(p.toJson())));
    expect(back.boxes.single.text, 'note');
    expect(back.boxes.single.size, 30);
    expect(back.allText, 'main\nnote');
    expect(NbPage.fromJson({'id': 'x'}).boxes, isEmpty); // old data
  });

  test('locked PDF background survives a round trip and exports in the PDF', () {
    final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');
    final im = PageImage(id: 'i', b64: base64Encode(png), x: 0, y: 0, w: 800, h: 1035, locked: true);
    final p = NbPage(id: 'p', template: 'blank', images: [im], boxes: [TextBox(id: 'b', x: 50, y: 50, text: 'typed on a PDF')]);
    final back = NbPage.fromJson(jsonDecode(jsonEncode(p.toJson())));
    expect(back.images.single.locked, isTrue);
    expect(back.images.single.copy().locked, isTrue);
    final nb = Notebook(id: 'n', title: 'T', pages: [p]);
    expect(String.fromCharCodes(exportPdf(nb).take(5)), '%PDF-');
  });

  testWidgets('the lasso ignores a locked PDF picture', (t) async {
    final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');
    final im = PageImage(id: 'i', b64: base64Encode(png), x: 0, y: 0, w: 800, h: 1035, locked: true);
    final (key, _) = await mount(t, 'lasso', page: NbPage(id: 'p', images: [im]));
    await drag(t, [const Offset(300, 400), const Offset(500, 400), const Offset(500, 600), const Offset(300, 600), const Offset(300, 400)]);
    expect(key.currentState!.hasSelection, isFalse);
  });

  test('PDF pages are fitted inside the notebook page', () {
    final letter = fitPdfPage(816, 1056);
    expect(letter.width, closeTo(800, 1));
    expect(letter.top, greaterThanOrEqualTo(0));
    final wide = fitPdfPage(1600, 900);
    expect(wide.width, 800);
    expect(wide.top, greaterThan(100));
    final tall = fitPdfPage(500, 2000);
    expect(tall.height, 1100);
    expect(tall.left, greaterThan(0));
  });

  testWidgets('ruler makes the pen draw a straight line at a neat angle', (t) async {
    final (_, pg) = await mount(t, 'pen', ruler: true, snap: false);
    await drag(t, [const Offset(100, 100), const Offset(180, 112), const Offset(300, 118), const Offset(400, 135)]);
    expect(pg.strokes.length, 1);
    final pts = pg.strokes.single.pts;
    expect(pts.length, 4); // a single straight segment
    expect((pts[3] - pts[1]).abs(), lessThan(1)); // 15 degree steps: a shallow drag snaps to flat
  });

  test('ruler end snaps to 15 degrees and keeps length', () {
    final e = rulerEnd(Offset.zero, const Offset(100, 20));
    expect(e[1], closeTo(100 * 0.2588 * 1.0, 5)); // about 15 degrees
    expect(Offset(e[0], e[1]).distance, closeTo(const Offset(100, 20).distance, .1));
  });

  testWidgets('a sticker is added as a movable text box and can be undone', (t) async {
    final (key, pg) = await mount(t, 'box');
    key.currentState!.addSticker('⭐');
    expect(pg.boxes.single.text, '⭐');
    expect(pg.boxes.single.size, greaterThan(40));
    expect(String.fromCharCodes(exportPdf(Notebook(id: 'n', title: 'T', pages: [pg])).take(5)), '%PDF-'); // emoji do not break export
    key.currentState!.undo();
    expect(pg.boxes, isEmpty);
  });
}
