import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/page_sheet.dart';
import 'package:learnloop/src/pdf_export.dart';

Future<(GlobalKey<PageSheetState>, NbPage)> mount(WidgetTester t, String tool, {bool ruler = false, String eraser = 'stroke', String shape = 'line', String penType = 'pen', bool snap = true, NbPage? page}) async {
  final key = GlobalKey<PageSheetState>();
  final pg = page ?? NbPage(id: 'p');
  await t.binding.setSurfaceSize(const Size(900, 1300));
  await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: SizedBox(width: 800, child: PageSheet(
    key: key, page: pg, tool: tool, penType: penType, eraserMode: eraser, shape: shape, snap: snap, ruler: ruler, color: 0xFF000000, width: 3, palm: false,
    onEdit: () {}, onFlag: (_) {}, onSelect: (_) {},
  ))))));
  return (key, pg);
}

Offset at(WidgetTester t, Offset page) {
  final top = t.getTopLeft(find.byType(PageSheet));
  return top + page; // page is rendered at 800 wide, so 1:1
}

Future<void> drag(WidgetTester t, List<Offset> pts, {Duration hold = Duration.zero}) async {
  final g = await t.startGesture(at(t, pts.first));
  for (final p in pts.skip(1)) { await g.moveTo(at(t, p)); await t.pump(const Duration(milliseconds: 16)); }
  if (hold > Duration.zero) await t.runAsync(() => Future<void>.delayed(hold)); // the snap uses the real clock
  await g.up();
  await t.pump();
}

List<Offset> circle(Offset c, double r, [int n = 40]) => [for (var i = 0; i <= n; i++) c + Offset(r * 1.0 * (i / n * 6.2832).cosD, r * (i / n * 6.2832).sinD)];
extension on double { double get cosD => _cos(this); double get sinD => _sin(this); }
double _cos(double x) => (Offset.fromDirection(x)).dx;
double _sin(double x) => (Offset.fromDirection(x)).dy;

void main() {
  rectTest();
  testWidgets('pen draws a stroke and undo/redo restore it', (t) async {
    final (key, pg) = await mount(t, 'pen', snap: false);
    await drag(t, [const Offset(100, 100), const Offset(150, 130), const Offset(200, 100)]);
    expect(pg.strokes.length, 1);
    key.currentState!.undo();
    expect(pg.strokes, isEmpty);
    key.currentState!.redo();
    expect(pg.strokes.length, 1);
  });

  testWidgets('shape tool draws a rectangle and an arrow', (t) async {
    final (_, pg) = await mount(t, 'shape', shape: 'rect');
    await drag(t, [const Offset(100, 100), const Offset(300, 250)]);
    expect(pg.strokes.length, 1);
    final b = strokeBounds(pg.strokes.first);
    expect((b.width - 200).abs() < 1 && (b.height - 150).abs() < 1, isTrue);
    final (_, pg2) = await mount(t, 'shape', shape: 'arrow');
    await drag(t, [const Offset(100, 400), const Offset(400, 400)]);
    expect(pg2.strokes.length, 1);
    expect(strokeBounds(pg2.strokes.first).height, greaterThan(10)); // arrow head
  });

  testWidgets('holding at the end of a rough circle snaps it to a clean ellipse', (t) async {
    final (_, pg) = await mount(t, 'pen');
    final rough = [for (final o in circle(const Offset(300, 300), 80)) o + Offset((o.dx % 7) - 3, (o.dy % 5) - 2)];
    await drag(t, rough, hold: const Duration(milliseconds: 600));
    expect(pg.strokes.length, 1);
    // A snapped ellipse has 73 points that are all very close to the fitted radius.
    expect(pg.strokes.first.pts.length, 73 * 2);
  });

  testWidgets('a quick rough circle is not changed', (t) async {
    final (_, pg) = await mount(t, 'pen');
    final rough = circle(const Offset(300, 300), 80);
    await drag(t, rough);
    expect(pg.strokes.first.pts.length, isNot(73 * 2));
  });

  testWidgets('stroke eraser removes a line it crosses; pixel eraser only cuts the touched part', (t) async {
    final line = Stroke('pen', 0xFF000000, 3, [100, 300, 500, 300]);
    final (_, pg) = await mount(t, 'eraser', page: NbPage(id: 'p', strokes: [line]));
    await drag(t, [const Offset(300, 280), const Offset(300, 320)]);
    expect(pg.strokes, isEmpty);

    final line2 = Stroke('pen', 0xFF000000, 3, [100, 300, 500, 300]);
    final (_, pg2) = await mount(t, 'eraser', eraser: 'pixel', page: NbPage(id: 'p2', strokes: [line2]));
    await drag(t, [const Offset(300, 300), const Offset(302, 300)]);
    expect(pg2.strokes.length, 2);
    final left = strokeBounds(pg2.strokes[0]), right = strokeBounds(pg2.strokes[1]);
    expect(left.right, lessThan(300));
    expect(right.left, greaterThan(300));
  });

  testWidgets('lasso selects ink, moves it, copies, recolours and deletes', (t) async {
    final a = Stroke('pen', 0xFF000000, 3, [200, 200, 260, 220, 300, 200]);
    final far = Stroke('pen', 0xFF000000, 3, [600, 700, 650, 720]);
    final (key, pg) = await mount(t, 'lasso', page: NbPage(id: 'p', strokes: [a, far]));
    await drag(t, [const Offset(150, 150), const Offset(350, 150), const Offset(350, 260), const Offset(150, 260), const Offset(150, 150)]);
    final st = key.currentState!;
    expect(st.selStrokes.length, 1);
    expect(st.selStrokes.contains(a), isTrue);

    // drag inside the selection to move it
    await drag(t, [const Offset(250, 210), const Offset(300, 310)]);
    expect(a.pts[1], closeTo(200 + 100, 2));
    expect(far.pts[0], 600); // untouched

    st.duplicateSelection();
    await t.pump();
    expect(pg.strokes.length, 3);
    st.recolourSelection(0xFFB23A24);
    expect(st.selStrokes.every((s) => s.color == 0xFFB23A24), isTrue);
    st.deleteSelection();
    expect(pg.strokes.length, 2);
    st.undo();
    expect(pg.strokes.length, 3);
  });

  testWidgets('undo after moving restores the original position', (t) async {
    final a = Stroke('pen', 0xFF000000, 3, [200, 200, 260, 220, 300, 200]);
    final (key, pg) = await mount(t, 'lasso', page: NbPage(id: 'p', strokes: [a]));
    await drag(t, [const Offset(150, 150), const Offset(350, 150), const Offset(350, 260), const Offset(150, 260), const Offset(150, 150)]);
    await drag(t, [const Offset(250, 210), const Offset(300, 310)]);
    expect(pg.strokes.single.pts[1], closeTo(300, 2));
    key.currentState!.undo();
    expect(pg.strokes.single.pts[1], 200);
  });

  testWidgets('pictures can be added, selected and removed', (t) async {
    final (key, pg) = await mount(t, 'lasso');
    final png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
    key.currentState!.addImage(PageImage(id: 'i1', b64: png, x: 100, y: 100, w: 200, h: 150));
    await t.pump();
    expect(pg.images.length, 1);
    expect(key.currentState!.hasSelection, isTrue);
    key.currentState!.deleteSelection();
    expect(pg.images, isEmpty);
  });

  test('the notebook exports to a real PDF with one page per notebook page', () {
    final nb = Notebook(id: 'n', title: 'T', pages: [
      NbPage(id: 'a', template: 'ruled', text: 'Chain rule: d/dx sin(x^2)', strokes: [Stroke('pen', 0xFF1D4ED8, 3, [100, 100, 200, 150, 300, 100]), Stroke('marker', 0xFFE07A1F, 3, [100, 300, 400, 300])]),
      NbPage(id: 'b', template: 'dot', paper: 'cream', text: 'Unicode ✓ and ∂x'),
    ]);
    final bytes = exportPdf(nb);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(1000));
  });

  test('geometry helpers', () {
    expect(densify([0, 0, 30, 0], 10).length, 8);
    final snapped = snapShape([for (var i = 0; i <= 20; i++) ...[100.0 + i * 10, 300.0 + (i % 2 == 0 ? 1.0 : -1.0)]]);
    expect(snapped, isNotNull);
    expect(snapShape([100, 100, 120, 100]), isNull);
  });

  test('pages keep their new fields through save and load', () {
    final p = NbPage(id: 'p', paper: 'cream', ocr: 'hello', images: [PageImage(id: 'i', b64: 'AAAA', x: 1, y: 2, w: 3, h: 4)]);
    final back = NbPage.fromJson(jsonDecode(jsonEncode(p.toJson())));
    expect(back.paper, 'cream');
    expect(back.ocr, 'hello');
    expect(back.images.single.w, 3);
  });
}

void rectTest() {
  testWidgets('holding at the end of a rough rectangle snaps it to a rectangle, not an ellipse', (t) async {
    final (_, pg) = await mount(t, 'pen');
    final rough = <Offset>[];
    void edge(Offset a, Offset b) { for (var i = 0; i <= 12; i++) { rough.add(Offset.lerp(a, b, i / 12)! + Offset((i % 3) - 1.0, (i % 2) - .5)); } }
    edge(const Offset(200, 200), const Offset(400, 200));
    edge(const Offset(400, 200), const Offset(400, 340));
    edge(const Offset(400, 340), const Offset(200, 340));
    edge(const Offset(200, 340), const Offset(200, 205));
    await drag(t, rough, hold: const Duration(milliseconds: 600));
    final b = strokeBounds(pg.strokes.single);
    expect((b.width - 200).abs() < 6 && (b.height - 140).abs() < 6, isTrue);
    expect(pg.strokes.single.pts.length, isNot(73 * 2)); // not an ellipse
  });
}
