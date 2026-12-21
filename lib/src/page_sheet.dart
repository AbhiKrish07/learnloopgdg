import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'models.dart';
import 'theme.dart';

const pageW = 800.0, pageH = 1100.0;
const penColors = [0xFF0B0B0B, 0xFF0284C7, 0xFFB23A24, 0xFF3E8E62, 0xFFC98A00, 0xFFE07A1F, 0xFF0E9AA7, 0xFFD6336C];
const paperColors = {'white': Color(0xFFFFFFFF), 'cream': Color(0xFFFFF7DD), 'gray': Color(0xFFEDEDE8)};
const penTypes = {'pen': 'Ballpoint', 'fountain': 'Fountain', 'pencil': 'Pencil'};
const shapeTypes = {'line': 'Line', 'arrow': 'Arrow', 'rect': 'Rectangle', 'ellipse': 'Ellipse', 'triangle': 'Triangle'};

/// The ink strokes of a page drawn into a white 800×1100 PNG, for the handwriting reader.
Future<String> renderInk(List<Stroke> strokes) async {
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, pageW, pageH));
  canvas.drawRect(const Rect.fromLTWH(0, 0, pageW, pageH), Paint()..color = Colors.white);
  InkPainter(strokes, null, forExport: true).paint(canvas, const Size(pageW, pageH));
  final img = await rec.endRecording().toImage(pageW.toInt(), pageH.toInt());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  return base64Encode(bytes!.buffer.asUint8List());
}

// ───────────────────────── geometry helpers ─────────────────────────

double _segDist(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final l2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (l2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / l2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

/// Adds points so that no gap is longer than [gap]. Lets lines and shapes be erased and selected like handwriting.
List<double> densify(List<double> p, double gap) {
  if (p.length < 4) return p;
  final out = <double>[p[0], p[1]];
  for (var i = 2; i + 1 < p.length; i += 2) {
    final dx = p[i] - p[i - 2], dy = p[i + 1] - p[i - 1];
    final n = (math.sqrt(dx * dx + dy * dy) / gap).ceil();
    for (var k = 1; k <= n; k++) { out..add(p[i - 2] + dx * k / n)..add(p[i - 1] + dy * k / n); }
  }
  return out;
}

Rect strokeBounds(Stroke s) {
  var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
  for (var i = 0; i + 1 < s.pts.length; i += 2) {
    l = math.min(l, s.pts[i]); r = math.max(r, s.pts[i]);
    t = math.min(t, s.pts[i + 1]); b = math.max(b, s.pts[i + 1]);
  }
  return Rect.fromLTRB(l, t, r, b);
}

bool _inPoly(List<Offset> poly, Offset p) {
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i], b = poly[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) && p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) inside = !inside;
  }
  return inside;
}

/// Points of a shape dragged from [a] to [b].
/// Snaps the line from [a] to [b] to the nearest 15 degrees, keeping its length.
List<double> rulerEnd(Offset a, Offset b) {
  final d = b - a;
  if (d.distance < 1) return [b.dx, b.dy];
  const step = math.pi / 12;
  final ang = (d.direction / step).round() * step;
  final e = a + Offset.fromDirection(ang, d.distance);
  return [e.dx, e.dy];
}

List<double> shapePoints(String type, Offset a, Offset b) {
  final l = math.min(a.dx, b.dx), r = math.max(a.dx, b.dx), t = math.min(a.dy, b.dy), bt = math.max(a.dy, b.dy);
  List<double> poly(List<Offset> o) => [for (final p in o) ...[p.dx, p.dy]];
  switch (type) {
    case 'rect':
      return densify(poly([Offset(l, t), Offset(r, t), Offset(r, bt), Offset(l, bt), Offset(l, t)]), 6);
    case 'triangle':
      return densify(poly([Offset((l + r) / 2, t), Offset(r, bt), Offset(l, bt), Offset((l + r) / 2, t)]), 6);
    case 'ellipse':
      final cx = (l + r) / 2, cy = (t + bt) / 2, rx = (r - l) / 2, ry = (bt - t) / 2;
      return [for (var i = 0; i <= 72; i++) ...[cx + rx * math.cos(i * math.pi / 36), cy + ry * math.sin(i * math.pi / 36)]];
    case 'arrow':
      final d = b - a, len = d.distance;
      if (len < 1) return [a.dx, a.dy, b.dx, b.dy];
      final u = d / len, n = Offset(-u.dy, u.dx), h = math.min(26.0, len * .4);
      final h1 = b - u * h + n * h * .5, h2 = b - u * h - n * h * .5;
      return densify(poly([a, b, h1, b, h2]), 6);
    default:
      return densify([a.dx, a.dy, b.dx, b.dy], 6);
  }
}

/// If a held stroke is nearly straight, a rectangle or an ellipse, returns the clean shape instead.
List<double>? snapShape(List<double> p) {
  if (p.length < 16) return null;
  final first = Offset(p[0], p[1]), last = Offset(p[p.length - 2], p[p.length - 1]);
  final s = Stroke('pen', 0, 1, p);
  final bb = strokeBounds(s);
  final diag = bb.size.shortestSide < 1 && bb.size.longestSide < 1 ? 0.0 : Offset(bb.width, bb.height).distance;
  if (diag < 40) return null;
  final pts = [for (var i = 0; i + 1 < p.length; i += 2) Offset(p[i], p[i + 1])];
  // straight line
  final len = (last - first).distance;
  if (len > 40 && pts.every((q) => _segDist(q, first, last) < len * .06)) return densify([first.dx, first.dy, last.dx, last.dy], 6);
  final closed = (last - first).distance < diag * .3;
  if (!closed || bb.width < 30 || bb.height < 30) return null;
  // rectangle: points hug the bounding box edges
  final edge = pts.map((q) => [(q.dx - bb.left).abs(), (q.dx - bb.right).abs(), (q.dy - bb.top).abs(), (q.dy - bb.bottom).abs()].reduce(math.min)).reduce((a, b) => a + b) / pts.length;
  // A rectangle also has real corners; a circle hugs the box edges too but never reaches its corners.
  final corners = [bb.topLeft, bb.topRight, bb.bottomLeft, bb.bottomRight];
  final cornered = corners.every((c) => pts.any((q) => (q - c).distance < diag * .1));
  if (edge < bb.size.shortestSide * .06 && cornered) return shapePoints('rect', bb.topLeft, bb.bottomRight);
  // ellipse: points sit at a constant normalised radius
  final c = bb.center, a = bb.width / 2, b = bb.height / 2;
  final dev = pts.map((q) => ((math.sqrt(math.pow((q.dx - c.dx) / a, 2) + math.pow((q.dy - c.dy) / b, 2)) - 1)).abs()).reduce((x, y) => x + y) / pts.length;
  if (dev < .13) return shapePoints('ellipse', bb.topLeft, bb.bottomRight);
  return null;
}

// ───────────────────────── painting ─────────────────────────

Path _smooth(List<double> p) {
  final path = Path()..moveTo(p[0], p[1]);
  if (p.length < 6) {
    for (var i = 2; i + 1 < p.length; i += 2) { path.lineTo(p[i], p[i + 1]); }
    return path;
  }
  for (var i = 2; i + 3 < p.length; i += 2) {
    path.quadraticBezierTo(p[i], p[i + 1], (p[i] + p[i + 2]) / 2, (p[i + 1] + p[i + 3]) / 2);
  }
  path.lineTo(p[p.length - 2], p[p.length - 1]);
  return path;
}

void paintStroke(Canvas canvas, Stroke s, {bool forExport = false}) {
  final p = s.pts;
  if (p.length < 2) return;
  final marker = s.tool == 'marker', pencil = s.tool == 'pencil', fountain = s.tool == 'fountain';
  // Handwriting is read as dark ink on white; light pen colours would vanish in the export.
  final color = forExport && !marker ? Colors.black : Color(s.color);
  final width = marker ? s.width * 4 : pencil ? s.width * .8 : s.width;
  final paint = Paint()
    ..color = marker ? color.withValues(alpha: .38) : pencil ? color.withValues(alpha: .78) : color
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = marker ? StrokeCap.butt : StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  if (p.length == 2) {
    canvas.drawCircle(Offset(p[0], p[1]), width / 2, paint..style = PaintingStyle.fill);
    return;
  }
  if (fountain) {
    // Width follows speed: slow strokes are thick, fast flicks are thin, like a real nib.
    var w = s.width * 1.2;
    for (var i = 2; i + 1 < p.length; i += 2) {
      final dx = p[i] - p[i - 2], dy = p[i + 1] - p[i - 1];
      final len = math.sqrt(dx * dx + dy * dy);
      w = w * .7 + s.width * (1.9 - (len / 16).clamp(0.0, 1.0) * 1.2) * .3;
      canvas.drawLine(Offset(p[i - 2], p[i - 1]), Offset(p[i], p[i + 1]), paint..strokeWidth = w);
    }
    return;
  }
  canvas.drawPath(_smooth(p), paint);
}

class InkPainter extends CustomPainter {
  InkPainter(this.strokes, this.live, {this.forExport = false});
  final List<Stroke> strokes;
  final Stroke? live;
  final bool forExport;
  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) { paintStroke(canvas, s, forExport: forExport); }
    if (live != null) paintStroke(canvas, live!, forExport: forExport);
  }

  @override
  bool shouldRepaint(covariant InkPainter old) => true;
}

/// Page background: lines, grid, dots or Cornell layout on a coloured sheet.
class PaperPainter extends CustomPainter {
  PaperPainter(this.template, this.paper);
  final String template, paper;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paperColors[paper] ?? paperColors['white']!);
    final p = Paint()..color = C.grid..strokeWidth = 1;
    switch (template) {
      case 'grid':
        for (var x = 0.0; x <= size.width; x += 28) { canvas.drawLine(Offset(x, 0), Offset(x, size.height), p); }
        for (var y = 0.0; y <= size.height; y += 28) { canvas.drawLine(Offset(0, y), Offset(size.width, y), p); }
      case 'ruled': case 'problems':
        for (var y = 28.0 + 14; y <= size.height; y += 42) { canvas.drawLine(Offset(0, y), Offset(size.width, y), p); }
      case 'dot':
        final d = Paint()..color = const Color(0xFFA8A58F);
        for (var x = 14.0; x < size.width; x += 28) { for (var y = 14.0; y < size.height; y += 28) { canvas.drawCircle(Offset(x, y), 1.3, d); } }
      case 'cornell':
        for (var y = 28.0 + 14; y <= size.height - 200; y += 42) { canvas.drawLine(Offset(0, y), Offset(size.width, y), p); }
        final r = Paint()..color = const Color(0xFF9AA6BD)..strokeWidth = 1.5;
        canvas.drawLine(Offset(size.width * .3, 0), Offset(size.width * .3, size.height - 200), r);
        canvas.drawLine(Offset(0, size.height - 200), Offset(size.width, size.height - 200), r);
    }
  }

  @override
  bool shouldRepaint(covariant PaperPainter old) => old.template != template || old.paper != paper;
}

/// A small, non-interactive view of a page, used by the page manager.
class PageThumb extends StatelessWidget {
  const PageThumb(this.page, {super.key});
  final NbPage page;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: pageW / pageH,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: pageW, height: pageH,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: PaperPainter(page.isTyped || page.isCanvas ? 'blank' : page.template, page.paper))),
              for (final im in page.images) Positioned(left: im.x, top: im.y, width: im.w, height: im.h, child: Image.memory(_imageBytes(im), fit: BoxFit.fill)),
              for (final b in page.boxes) Positioned(left: b.x, top: b.y, width: b.w, child: BoxText(b)),
              if (page.text.trim().isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(48, 28, 48, 0), child: Text(page.text, maxLines: 18, overflow: TextOverflow.clip, style: const TextStyle(fontSize: 30, height: 1.4, color: C.ink))),
              Positioned.fill(child: CustomPaint(painter: InkPainter(page.strokes, null))),
            ]),
          ),
        ),
      );
}

/// A text box whose whole text is wrapped in dollar signs, like $\frac{a}{b}$ or $$x^2+y^2=r^2$$, is drawn as a formula.
String? formulaOf(String text) {
  final t = text.trim();
  final m = RegExp(r'^\$\$?([\s\S]+?)\$?\$$').firstMatch(t);
  if (!t.startsWith(r'$') || !t.endsWith(r'$') || t.length < 3 || m == null) return null;
  final inner = m.group(1)!.trim();
  return inner.isEmpty ? null : inner;
}

class BoxText extends StatelessWidget {
  const BoxText(this.b, {super.key});
  final TextBox b;
  @override
  Widget build(BuildContext context) {
    final f = formulaOf(b.text);
    if (f == null) return Text(b.text, style: _boxStyle(b));
    return Math.tex(f, textStyle: TextStyle(fontSize: b.size, color: Color(b.color)), onErrorFallback: (_) => Text(b.text, style: _boxStyle(b)));
  }
}

TextStyle _boxStyle(TextBox b) => TextStyle(fontSize: b.size, height: 1.3, color: Color(b.color));

/// Where a text box sits on the page, worked out from its text.
Rect boxRect(TextBox b) {
  final tp = TextPainter(text: TextSpan(text: b.text.isEmpty ? ' ' : b.text, style: _boxStyle(b)), textDirection: TextDirection.ltr)..layout(maxWidth: b.w);
  return Rect.fromLTWH(b.x, b.y, b.w, math.max(tp.height, b.size * 1.3));
}

final _imgCache = <String, Uint8List>{};
Uint8List _imageBytes(PageImage im) => _imgCache.putIfAbsent(im.id, () => base64Decode(im.b64));

class _Dashed extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = C.warn..style = PaintingStyle.stroke..strokeWidth = 2.5;
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8));
    final path = Path()..addRRect(rr);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 14) { canvas.drawPath(m.extractPath(d, (d + 8).clamp(0, m.length)), p); }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Overlay extends CustomPainter {
  _Overlay(this.lasso, this.sel, this.laser);
  final List<Offset> lasso;
  final Rect? sel;
  final List<(Offset, int)> laser;
  @override
  void paint(Canvas canvas, Size size) {
    final dash = Paint()..color = const Color(0xFF1D4ED8)..style = PaintingStyle.stroke..strokeWidth = 2;
    void dashed(Path path) {
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 12) { canvas.drawPath(m.extractPath(d, (d + 6).clamp(0, m.length)), dash); }
      }
    }
    if (lasso.length > 1) dashed(Path()..addPolygon(lasso, false));
    if (sel != null) {
      canvas.drawRect(sel!, Paint()..color = const Color(0xFF1D4ED8).withValues(alpha: .07));
      dashed(Path()..addRect(sel!));
      canvas.drawCircle(sel!.bottomRight, 11, Paint()..color = Colors.white);
      canvas.drawCircle(sel!.bottomRight, 11, dash..strokeWidth = 3);
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < laser.length; i++) {
      final age = now - laser[i].$2;
      final a = (1 - age / 900).clamp(0.0, 1.0);
      if (i > 0 && a > 0) {
        canvas.drawLine(laser[i - 1].$1, laser[i].$1, Paint()..color = const Color(0xFFFF2D2D).withValues(alpha: a)..strokeWidth = 9 * a + 2..strokeCap = StrokeCap.round);
      }
    }
    if (laser.isNotEmpty) canvas.drawCircle(laser.last.$1, 9, Paint()..color = const Color(0xFFFF2D2D).withValues(alpha: .85));
  }

  @override
  bool shouldRepaint(covariant _Overlay old) => true;
}

class _Snap {
  _Snap(this.strokes, this.images, this.boxes);
  final List<Stroke> strokes;
  final List<PageImage> images;
  final List<TextBox> boxes;
}

// ───────────────────────── the page ─────────────────────────

class PageSheet extends StatefulWidget {
  const PageSheet({
    super.key, required this.page, required this.tool, required this.color, required this.width, required this.palm, required this.onEdit, required this.onFlag, required this.onSelect,
    this.penType = 'pen', this.eraserMode = 'stroke', this.shape = 'line', this.snap = true, this.ruler = false, this.zoom = 1, this.onZoom, this.onDrawing,
  });
  final NbPage page;
  final String tool; // pen marker eraser lasso shape laser hand text
  final String penType, eraserMode, shape; // pen|fountain|pencil, stroke|pixel, line|arrow|rect|ellipse|triangle
  final bool ruler; // pen and highlighter draw straight lines at 15 degree steps
  final bool snap; // hold at the end of a stroke to turn it into a clean line or shape
  final double zoom;
  final int color;
  final double width;
  final bool palm;
  final VoidCallback onEdit;
  final void Function(Flag) onFlag;
  final void Function(String) onSelect;
  final void Function(double)? onZoom;
  final void Function(bool)? onDrawing; // true while a stroke is in progress, so the page does not scroll under the pen
  @override
  State<PageSheet> createState() => PageSheetState();
}

class PageSheetState extends State<PageSheet> {
  late final text = TextEditingController(text: widget.page.text);
  final focus = FocusNode();
  Stroke? live;
  final undoStack = <_Snap>[];
  final redoStack = <_Snap>[];
  final selStrokes = <Stroke>{};
  final selImages = <PageImage>{};
  List<Offset> lasso = [];
  final laser = <(Offset, int)>[];
  Timer? _laserTimer;
  final _ptrs = <int, Offset>{};
  bool _pinching = false;
  double _pinch0 = 1, _zoom0 = 1;
  String _mode = ''; // draw shape erase lasso move scale laser
  Offset _start = Offset.zero, _prev = Offset.zero;
  DateTime _lastMove = DateTime.now();
  Rect _origBounds = Rect.zero;
  List<List<double>> _origPts = [];
  List<Rect> _origImgs = [];
  TextBox? _boxHit;
  bool _boxMoved = false;
  static List<Stroke> _clipS = [];
  static List<PageImage> _clipI = [];

  NbPage get pg => widget.page;
  bool get hasSelection => selStrokes.isNotEmpty || selImages.isNotEmpty;
  bool get canPaste => _clipS.isNotEmpty || _clipI.isNotEmpty;

  @override
  void initState() {
    super.initState();
    text.addListener(() {
      final s = text.selection;
      widget.onSelect(s.isValid && !s.isCollapsed ? s.textInside(text.text) : '');
    });
  }

  @override
  void didUpdateWidget(covariant PageSheet oldWidget) {
    final old = oldWidget;
    super.didUpdateWidget(oldWidget);
    if (old.tool != widget.tool && widget.tool != 'lasso') _clearSel();
    if (old.page.id != widget.page.id) _clearSel();
  }

  @override
  void dispose() { _laserTimer?.cancel(); text.dispose(); focus.dispose(); super.dispose(); }

  // ── undo ──
  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;
  _Snap _now() => _Snap([for (final s in pg.strokes) s.copy()], [for (final i in pg.images) PageImage(id: i.id, b64: i.b64, x: i.x, y: i.y, w: i.w, h: i.h, locked: i.locked)], [for (final b in pg.boxes) TextBox(id: b.id, x: b.x, y: b.y, w: b.w, text: b.text, size: b.size, color: b.color)]);
  void _snapshot() { undoStack.add(_now()); redoStack.clear(); if (undoStack.length > 40) undoStack.removeAt(0); }
  void _restore(_Snap s) {
    pg.strokes..clear()..addAll(s.strokes);
    pg.images..clear()..addAll(s.images);
    pg.boxes..clear()..addAll(s.boxes);
    _clearSel();
  }

  void undo() {
    if (!canUndo) return;
    redoStack.add(_now());
    _restore(undoStack.removeLast());
    setState(() {});
    widget.onEdit();
  }

  void redo() {
    if (!canRedo) return;
    undoStack.add(_now());
    _restore(redoStack.removeLast());
    setState(() {});
    widget.onEdit();
  }

  // ── selection actions (used by the selection bar) ──
  void _clearSel() { selStrokes.clear(); selImages.clear(); lasso = []; }
  Rect? get selBounds {
    Rect? r;
    for (final s in selStrokes) { final b = strokeBounds(s); r = r == null ? b : r.expandToInclude(b); }
    for (final i in selImages) { final b = Rect.fromLTWH(i.x, i.y, i.w, i.h); r = r == null ? b : r.expandToInclude(b); }
    return r?.inflate(8);
  }

  void deleteSelection() {
    if (!hasSelection) return;
    _snapshot();
    pg.strokes.removeWhere(selStrokes.contains);
    pg.images.removeWhere(selImages.contains);
    _clearSel();
    setState(() {});
    widget.onEdit();
  }

  /// Removes all ink on the page as one undoable step.
  void selectAllForDelete() {
    if (pg.strokes.isEmpty) return;
    _snapshot();
    pg.strokes.clear();
    _clearSel();
    setState(() {});
    widget.onEdit();
  }

  void copySelection() {
    _clipS = [for (final s in selStrokes) s.copy()];
    _clipI = [for (final i in selImages) i.copy()];
    setState(() {});
  }

  void cutSelection() { copySelection(); deleteSelection(); }

  void paste({double offset = 28}) {
    if (!canPaste) return;
    _snapshot();
    _clearSel();
    for (final s in _clipS) {
      final c = s.copy();
      for (var i = 0; i + 1 < c.pts.length; i += 2) { c.pts[i] += offset; c.pts[i + 1] += offset; }
      pg.strokes.add(c);
      selStrokes.add(c);
    }
    for (final i in _clipI) {
      final c = i.copy()..x += offset..y += offset;
      pg.images.add(c);
      selImages.add(c);
    }
    setState(() {});
    widget.onEdit();
  }

  void duplicateSelection() { copySelection(); paste(); }

  void recolourSelection(int c) {
    if (selStrokes.isEmpty) return;
    _snapshot();
    final updated = <Stroke>{};
    for (var i = 0; i < pg.strokes.length; i++) {
      if (selStrokes.contains(pg.strokes[i])) { final n = pg.strokes[i].recoloured(c); pg.strokes[i] = n; updated.add(n); }
    }
    selStrokes..clear()..addAll(updated);
    setState(() {});
    widget.onEdit();
  }

  void addImage(PageImage im) {
    _snapshot();
    pg.images.add(im);
    _clearSel();
    selImages.add(im);
    setState(() {});
    widget.onEdit();
  }

  // ── pointer handling ──
  bool _skip(PointerEvent e) => widget.palm && e.kind == PointerDeviceKind.touch;

  void _cancelGesture() {
    live = null; lasso = []; _mode = '';
    widget.onDrawing?.call(false);
  }

  void _down(PointerDownEvent e) {
    _ptrs[e.pointer] = e.position;
    if (_ptrs.length == 2) {
      _cancelGesture();
      _pinching = true;
      final a = _ptrs.values.first, b = _ptrs.values.last;
      _pinch0 = math.max((a - b).distance, 1);
      _zoom0 = widget.zoom;
      setState(() {});
      return;
    }
    if (_ptrs.length > 2 || _skip(e)) return;
    final pos = e.localPosition;
    _start = _prev = pos;
    _lastMove = DateTime.now();
    switch (widget.tool) {
      case 'eraser':
        _snapshot(); _mode = 'erase'; _erase(pos);
      case 'lasso':
        final b = selBounds;
        if (hasSelection && b != null && Rect.fromCircle(center: b.bottomRight, radius: 26).contains(pos)) {
          _mode = 'scale'; _beginTransform(b);
        } else if (hasSelection && b != null && b.inflate(6).contains(pos)) {
          _mode = 'move'; _beginTransform(b);
        } else {
          _clearSel(); _mode = 'lasso'; lasso = [pos];
        }
      case 'box':
        _boxHit = null; _boxMoved = false;
        for (final b in pg.boxes.reversed) { if (boxRect(b).inflate(8).contains(pos)) { _boxHit = b; break; } }
        _mode = 'box';
      case 'laser':
        _mode = 'laser'; laser.add((pos, DateTime.now().millisecondsSinceEpoch));
        _laserTimer ??= Timer.periodic(const Duration(milliseconds: 40), (_) {
          final cut = DateTime.now().millisecondsSinceEpoch - 900;
          laser.removeWhere((p) => p.$2 < cut);
          if (laser.isEmpty && _mode != 'laser') { _laserTimer?.cancel(); _laserTimer = null; }
          if (mounted) setState(() {});
        });
      case 'shape':
        _mode = 'shape';
        live = Stroke(widget.penType == 'pencil' ? 'pencil' : 'pen', widget.color, widget.width, [pos.dx, pos.dy, pos.dx, pos.dy]);
      default:
        if (widget.ruler && (widget.tool == 'pen' || widget.tool == 'marker')) {
          _mode = 'ruler';
          live = Stroke(widget.tool == 'marker' ? 'marker' : widget.penType, widget.color, widget.width, [pos.dx, pos.dy, pos.dx, pos.dy]);
          break;
        }
        _mode = 'draw';
        live = Stroke(widget.tool == 'marker' ? 'marker' : widget.penType, widget.color, widget.width, [pos.dx, pos.dy]);
    }
    widget.onDrawing?.call(true);
    setState(() {});
  }

  void _beginTransform(Rect b) {
    _snapshot();
    _origBounds = b;
    _origPts = [for (final s in selStrokes) List.of(s.pts)];
    _origImgs = [for (final i in selImages) Rect.fromLTWH(i.x, i.y, i.w, i.h)];
  }

  void _move(PointerMoveEvent e) {
    if (_ptrs.containsKey(e.pointer)) _ptrs[e.pointer] = e.position;
    if (_pinching) {
      if (_ptrs.length >= 2) {
        final a = _ptrs.values.first, b = _ptrs.values.last;
        widget.onZoom?.call((_zoom0 * (a - b).distance / _pinch0).clamp(.6, 3.0).toDouble());
      }
      return;
    }
    if (_mode.isEmpty || _skip(e)) return;
    final pos = e.localPosition;
    if ((pos - _prev).distance >= 1.5) _lastMove = DateTime.now();
    switch (_mode) {
      case 'erase':
        _eraseSweep(_prev, pos);
      case 'lasso':
        lasso.add(pos);
      case 'laser':
        laser.add((pos, DateTime.now().millisecondsSinceEpoch));
      case 'shape':
        live = Stroke(live!.tool, live!.color, live!.width, shapePoints(widget.shape, _start, pos));
      case 'ruler':
        live = Stroke(live!.tool, live!.color, live!.width, [_start.dx, _start.dy, ..._rulerEnd(_start, pos)]);
      case 'box':
        if (!_boxMoved && (pos - _start).distance > 8) { _boxMoved = true; if (_boxHit != null) _snapshot(); }
        if (_boxMoved && _boxHit != null) { _boxHit!.x += pos.dx - _prev.dx; _boxHit!.y += pos.dy - _prev.dy; }
      case 'move':
        _translate(pos - _prev);
      case 'scale':
        final o = _origBounds.topLeft;
        final f = (((pos.dx - o.dx) / _origBounds.width + (pos.dy - o.dy) / _origBounds.height) / 2).clamp(.2, 5.0).toDouble();
        _scaleSel(o, f);
      default:
        live?.pts.addAll([pos.dx, pos.dy]);
    }
    _prev = pos;
    setState(() {});
  }

  /// End of a ruler line: the pointer position, with the angle rounded to the nearest 15 degrees.
  List<double> _rulerEnd(Offset a, Offset b) => rulerEnd(a, b);

  /// Puts a sticker (a big emoji text box) in the middle of the visible part of the page.
  void addSticker(String e) {
    _snapshot();
    pg.boxes.add(TextBox(id: newId('tb'), x: 300, y: 380 + (pg.boxes.length % 5) * 30, w: 140, text: e, size: 64));
    setState(() {});
    widget.onEdit();
  }

  void _translate(Offset d) {
    for (final s in selStrokes) { for (var i = 0; i + 1 < s.pts.length; i += 2) { s.pts[i] += d.dx; s.pts[i + 1] += d.dy; } }
    for (final i in selImages) { i.x += d.dx; i.y += d.dy; }
  }

  void _scaleSel(Offset o, double f) {
    var k = 0;
    for (final s in selStrokes) {
      final src = _origPts[k++];
      for (var i = 0; i + 1 < s.pts.length; i += 2) { s.pts[i] = o.dx + (src[i] - o.dx) * f; s.pts[i + 1] = o.dy + (src[i + 1] - o.dy) * f; }
    }
    k = 0;
    for (final i in selImages) {
      final r = _origImgs[k++];
      i.x = o.dx + (r.left - o.dx) * f; i.y = o.dy + (r.top - o.dy) * f; i.w = r.width * f; i.h = r.height * f;
    }
  }

  void _up(PointerUpEvent e) {
    _ptrs.remove(e.pointer);
    if (_pinching) { if (_ptrs.length < 2) _pinching = false; widget.onDrawing?.call(false); return; }
    final held = DateTime.now().difference(_lastMove) >= const Duration(milliseconds: 450);
    switch (_mode) {
      case 'draw':
        if (live != null) {
          _snapshot();
          if (widget.snap && held) {
            final snapped = snapShape(live!.pts);
            if (snapped != null) live = Stroke(live!.tool, live!.color, live!.width, snapped);
          }
          pg.strokes.add(live!);
        }
      case 'shape' || 'ruler':
        if (live != null && strokeBounds(live!).size.longestSide > 6) { _snapshot(); pg.strokes.add(live!); }
      case 'lasso':
        _finishLasso();
      case 'box':
        if (!_boxMoved) {
          final hit = _boxHit;
          if (hit != null) { _editBox(hit, isNew: false); } else { _editBox(TextBox(id: newId('tb'), x: (_start.dx).clamp(10, pageW - 340).toDouble(), y: _start.dy.clamp(10, pageH - 60).toDouble(), color: widget.color == penColors.first || widget.color == 0 ? 0xFF0B0B0B : widget.color), isNew: true); }
        }
      case 'move' || 'scale':
        break;
    }
    final edited = _mode == 'draw' || (_mode == 'box' && _boxMoved) || _mode == 'shape' || _mode == 'ruler' || _mode == 'erase' || _mode == 'move' || _mode == 'scale';
    _mode = _mode == 'laser' ? 'laser' : '';
    if (_mode == 'laser') _mode = '';
    live = null;
    widget.onDrawing?.call(false);
    setState(() {});
    if (edited) widget.onEdit();
  }

  void _cancel(PointerCancelEvent e) {
    _ptrs.remove(e.pointer);
    if (_ptrs.length < 2) _pinching = false;
    _cancelGesture();
    setState(() {});
  }

  void _finishLasso() {
    final poly = lasso;
    lasso = [];
    if (poly.length < 3) return;
    for (final s in pg.strokes) {
      final d = densify(s.pts, 12);
      var inside = 0, n = 0;
      for (var i = 0; i + 1 < d.length; i += 2) { n++; if (_inPoly(poly, Offset(d[i], d[i + 1]))) inside++; }
      if (n > 0 && inside / n >= .5) selStrokes.add(s);
    }
    for (final i in pg.images) {
      if (!i.locked && _inPoly(poly, Offset(i.x + i.w / 2, i.y + i.h / 2))) selImages.add(i);
    }
  }

  // ── text boxes ──
  Future<void> _editBox(TextBox b, {required bool isNew}) async {
    final c = TextEditingController(text: b.text);
    var size = b.size, w = b.w, col = b.color;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => AlertDialog(
        backgroundColor: C.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30), side: const BorderSide(color: C.line, width: 1)),
        title: Text(isNew ? 'New text box' : 'Edit text box', style: serif(22)),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: c, autofocus: true, minLines: 3, maxLines: 8, style: TextStyle(fontSize: 18, color: Color(col)), decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Type here. Wrap a formula in dollar signs: \$x^2 + 1\$')),
            const SizedBox(height: 10),
            Row(children: [const Text('Size'), Expanded(child: Slider(value: size, min: 14, max: 72, onChanged: (v) => set(() => size = v)))]),
            Row(children: [const Text('Width'), Expanded(child: Slider(value: w, min: 120, max: 720, onChanged: (v) => set(() => w = v)))]),
            Wrap(spacing: 8, children: [for (final k in penColors.take(6)) GestureDetector(onTap: () => set(() => col = k), child: Container(width: 28, height: 28, decoration: BoxDecoration(color: Color(k), shape: BoxShape.circle, border: Border.all(color: col == k ? C.blue : C.line, width: col == k ? 3 : 1))))]),
          ]),
        ),
        actions: [
          if (!isNew) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Delete')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('Done')),
        ],
      )),
    );
    final text = c.text; // the controller is left for the garbage collector: the dialog is still animating out
    if (result == null) return;
    _snapshot();
    if (result == 'delete' || text.trim().isEmpty) {
      pg.boxes.remove(b);
    } else {
      b..text = text..size = size..w = w..color = col;
      if (isNew) pg.boxes.add(b);
    }
    if (mounted) setState(() {});
    widget.onEdit();
  }

  // ── erasing ──
  bool _near(Stroke s, Offset p, double r) {
    final q = s.pts;
    if (q.length == 2) return (Offset(q[0], q[1]) - p).distance < r;
    for (var i = 0; i + 3 < q.length; i += 2) {
      if (_segDist(p, Offset(q[i], q[i + 1]), Offset(q[i + 2], q[i + 3])) < r) return true;
    }
    return false;
  }

  /// Erases along the whole path between two pointer positions, so a fast swipe cannot jump over a line.
  void _eraseSweep(Offset from, Offset to) {
    final n = math.max(1, ((to - from).distance / 5).ceil());
    for (var i = 1; i <= n; i++) { _erase(Offset.lerp(from, to, i / n)!); }
  }

  void _erase(Offset p) {
    final pixel = widget.eraserMode == 'pixel';
    final r = pixel ? 11.0 : 14.0;
    var changed = false;
    if (!pixel) {
      final before = pg.strokes.length;
      pg.strokes.removeWhere((s) => _near(s, p, r));
      changed = pg.strokes.length != before;
    } else {
      final out = <Stroke>[];
      for (final s in pg.strokes) {
        if (!_near(s, p, r)) { out.add(s); continue; }
        changed = true;
        final d = densify(s.pts, 4);
        var cur = <double>[];
        for (var i = 0; i + 1 < d.length; i += 2) {
          if ((Offset(d[i], d[i + 1]) - p).distance < r) {
            if (cur.length >= 4) out.add(Stroke(s.tool, s.color, s.width, cur));
            cur = [];
          } else {
            cur..add(d[i])..add(d[i + 1]);
          }
        }
        if (cur.length >= 4) out.add(Stroke(s.tool, s.color, s.width, cur));
      }
      pg.strokes..clear()..addAll(out);
    }
    if (changed) setState(() {});
  }

  // ── build ──
  Widget _selectionBar(double k) {
    final b = selBounds!;
    final w = 330.0;
    final left = (b.left * k).clamp(4.0, math.max(4.0, pageW * k - w)).toDouble();
    final top = b.top * k - 54 < 4 ? (b.bottom * k + 10) : b.top * k - 54;
    Widget btn(IconData i, String tip, VoidCallback f) => IconButton(tooltip: tip, visualDensity: VisualDensity.compact, onPressed: f, icon: Icon(i, size: 20, color: C.ink));
    return Positioned(
      left: left, top: top,
      child: Container(
        decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line, width: 1), boxShadow: softShadow),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          btn(Icons.delete_outline_rounded, 'Delete', deleteSelection),
          btn(Icons.content_cut_rounded, 'Cut', cutSelection),
          btn(Icons.copy_rounded, 'Copy', copySelection),
          btn(Icons.control_point_duplicate_rounded, 'Duplicate', duplicateSelection),
          if (canPaste) btn(Icons.content_paste_rounded, 'Paste', paste),
          if (selStrokes.isNotEmpty)
            PopupMenuButton<int>(
              tooltip: 'Colour',
              icon: const Icon(Icons.palette_outlined, size: 20, color: C.ink),
              onSelected: recolourSelection,
              itemBuilder: (_) => [for (final c in penColors) PopupMenuItem(value: c, child: Row(children: [Container(width: 18, height: 18, decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle, border: Border.all(color: C.ink))), const SizedBox(width: 10), const Text('Change to this')]))],
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final typed = pg.isTyped;
    final inkMode = widget.tool != 'text' && widget.tool != 'hand';
    final style = typed ? const TextStyle(fontSize: 20, height: 2.1, color: C.ink) : hand(30).copyWith(height: 1.4);
    final sel = hasSelection ? selBounds : null;
    return LayoutBuilder(builder: (context, box) {
      final k = box.maxWidth.isFinite ? box.maxWidth / pageW : 1.0;
      return Stack(children: [
        FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          child: Container(
            width: pageW, height: pageH,
            decoration: BoxDecoration(color: C.panel, border: Border.all(color: C.line, width: 1), borderRadius: BorderRadius.circular(12)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(children: [
                Positioned.fill(child: CustomPaint(painter: PaperPainter(typed ? 'blank' : pg.template, pg.paper))),
                for (final im in pg.images) Positioned(left: im.x, top: im.y, width: im.w, height: im.h, child: IgnorePointer(child: Image.memory(_imageBytes(im), fit: BoxFit.fill, gaplessPlayback: true))),
                for (final b in pg.boxes) Positioned(left: b.x, top: b.y, width: b.w, child: IgnorePointer(child: Container(decoration: widget.tool == 'box' ? BoxDecoration(border: Border.all(color: const Color(0xFF1D4ED8).withValues(alpha: .5), width: 1.5)) : null, child: BoxText(b)))),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(typed ? 64 : 40, 28, typed ? 64 : 40, 0),
                    child: TextField(
                      controller: text,
                      focusNode: focus,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: style,
                      cursorColor: C.accent,
                      strutStyle: StrutStyle(fontSize: typed ? 20 : 30, height: typed ? 2.1 : 1.4, forceStrutHeight: true),
                      decoration: InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: pg.text.isEmpty && pg.strokes.isEmpty && !pg.images.any((m) => m.locked) ? (typed ? 'Start typing…' : 'Write or type here. Use the pen to draw.') : null, hintStyle: style.copyWith(color: const Color(0xFFB8B5A2))),
                      onChanged: (v) { pg.text = v; widget.onEdit(); },
                      readOnly: inkMode,
                      showCursor: !inkMode,
                      enableInteractiveSelection: !inkMode,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: !inkMode && !_pinching,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down, onPointerMove: _move, onPointerUp: _up, onPointerCancel: _cancel,
                      child: CustomPaint(painter: InkPainter(pg.strokes, live)),
                    ),
                  ),
                ),
                Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Overlay(lasso, sel, laser)))),
                for (final f in pg.flags.where((f) => f.status == 'open')) ...[
                  Positioned(left: 18, right: 18, top: f.y, height: f.h, child: IgnorePointer(child: Container(decoration: BoxDecoration(color: C.warn.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)), child: CustomPaint(painter: _Dashed())))),
                  Positioned(
                    left: pageW - 62, top: f.y + f.h / 2 - 20,
                    child: GestureDetector(
                      onTap: () => widget.onFlag(f),
                      child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: C.marker, shape: BoxShape.circle, border: Border.all(color: C.line, width: 1)), child: const Text('!', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
        if (sel != null && widget.tool == 'lasso' && _mode != 'move' && _mode != 'scale') _selectionBar(k),
      ]);
    });
  }
}
