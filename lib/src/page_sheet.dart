import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'models.dart';
import 'theme.dart';

const pageW = 800.0, pageH = 1100.0;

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

class InkPainter extends CustomPainter {
  InkPainter(this.strokes, this.live, {this.forExport = false});
  final List<Stroke> strokes;
  final Stroke? live;
  final bool forExport;
  @override
  void paint(Canvas canvas, Size size) {
    for (final s in [...strokes, if (live != null) live!]) {
      if (s.pts.length < 2) continue;
      final marker = s.tool == 'marker';
      // Handwriting is read as dark ink on white; light pen colours would vanish in the export.
      final color = forExport && !marker ? Colors.black : Color(s.color);
      final paint = Paint()
        ..color = marker ? color.withValues(alpha: .38) : color
        ..strokeWidth = marker ? s.width * 4 : s.width
        ..style = PaintingStyle.stroke
        ..strokeCap = marker ? StrokeCap.butt : StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      if (s.pts.length == 2) {
        canvas.drawCircle(Offset(s.pts[0], s.pts[1]), paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(s.pts[0], s.pts[1]);
      for (var i = 2; i + 1 < s.pts.length; i += 2) {
        path.lineTo(s.pts[i], s.pts[i + 1]);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant InkPainter old) => true;
}

class _Paper extends CustomPainter {
  _Paper(this.template);
  final String template;
  @override
  void paint(Canvas canvas, Size size) {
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
  bool shouldRepaint(covariant _Paper old) => old.template != template;
}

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

class PageSheet extends StatefulWidget {
  const PageSheet({super.key, required this.page, required this.tool, required this.color, required this.width, required this.palm, required this.onEdit, required this.onFlag, required this.onSelect});
  final NbPage page;
  final String tool; // pen marker eraser text
  final int color;
  final double width;
  final bool palm;
  final VoidCallback onEdit;
  final void Function(Flag) onFlag;
  final void Function(String) onSelect;
  @override
  State<PageSheet> createState() => PageSheetState();
}

class PageSheetState extends State<PageSheet> {
  late final text = TextEditingController(text: widget.page.text);
  final focus = FocusNode();
  Stroke? live;
  final undoStack = <List<Stroke>>[];
  final redoStack = <List<Stroke>>[];

  @override
  void initState() {
    super.initState();
    text.addListener(() {
      final s = text.selection;
      widget.onSelect(s.isValid && !s.isCollapsed ? s.textInside(text.text) : '');
    });
  }

  @override
  void dispose() { text.dispose(); focus.dispose(); super.dispose(); }

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  void _snapshot() { undoStack.add(List.of(widget.page.strokes)); redoStack.clear(); if (undoStack.length > 60) undoStack.removeAt(0); }

  void undo() {
    if (!canUndo) return;
    redoStack.add(List.of(widget.page.strokes));
    widget.page.strokes..clear()..addAll(undoStack.removeLast());
    setState(() {});
    widget.onEdit();
  }

  void redo() {
    if (!canRedo) return;
    undoStack.add(List.of(widget.page.strokes));
    widget.page.strokes..clear()..addAll(redoStack.removeLast());
    setState(() {});
    widget.onEdit();
  }

  bool _skip(PointerEvent e) => widget.palm && e.kind == PointerDeviceKind.touch;

  void _down(PointerDownEvent e) {
    if (_skip(e)) return;
    if (widget.tool == 'eraser') { _snapshot(); _erase(e.localPosition); return; }
    live = Stroke(widget.tool, widget.color, widget.width, [e.localPosition.dx, e.localPosition.dy]);
    setState(() {});
  }

  void _move(PointerMoveEvent e) {
    if (_skip(e)) return;
    if (widget.tool == 'eraser') { _erase(e.localPosition); return; }
    live?.pts.addAll([e.localPosition.dx, e.localPosition.dy]);
    setState(() {});
  }

  void _up(PointerUpEvent e) {
    if (live == null) { widget.onEdit(); return; }
    _snapshot();
    widget.page.strokes.add(live!);
    live = null;
    setState(() {});
    widget.onEdit();
  }

  void _erase(Offset p) {
    final before = widget.page.strokes.length;
    widget.page.strokes.removeWhere((s) {
      for (var i = 0; i + 1 < s.pts.length; i += 2) {
        if ((Offset(s.pts[i], s.pts[i + 1]) - p).distance < 16) return true;
      }
      return false;
    });
    if (widget.page.strokes.length != before) { setState(() {}); widget.onEdit(); }
  }

  @override
  Widget build(BuildContext context) {
    final pg = widget.page;
    final typed = pg.isTyped;
    final inkMode = widget.tool != 'text';
    final style = typed ? const TextStyle(fontSize: 20, height: 2.1, color: C.ink) : hand(30).copyWith(height: 1.4);
    return FittedBox(
      fit: BoxFit.fitWidth,
      alignment: Alignment.topCenter,
      child: Container(
        width: pageW, height: pageH,
        decoration: BoxDecoration(color: C.panel, border: Border.all(color: C.ink, width: 2), borderRadius: BorderRadius.circular(12)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _Paper(typed ? 'blank' : pg.template))),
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
                  decoration: InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: pg.text.isEmpty && pg.strokes.isEmpty ? (typed ? 'Start typing…' : 'Write or type here. Use the pen to draw.') : null, hintStyle: style.copyWith(color: const Color(0xFFB8B5A2))),
                  onChanged: (v) { pg.text = v; widget.onEdit(); },
                  readOnly: inkMode,
                  showCursor: !inkMode,
                  enableInteractiveSelection: !inkMode,
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !inkMode,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down, onPointerMove: _move, onPointerUp: _up,
                  child: CustomPaint(painter: InkPainter(pg.strokes, live)),
                ),
              ),
            ),
            for (final f in pg.flags.where((f) => f.status == 'open')) ...[
              Positioned(left: 18, right: 18, top: f.y, height: f.h, child: IgnorePointer(child: Container(decoration: BoxDecoration(color: C.warn.withValues(alpha: .12), borderRadius: BorderRadius.circular(8)), child: CustomPaint(painter: _Dashed())))),
              Positioned(
                left: pageW - 62, top: f.y + f.h / 2 - 20,
                child: GestureDetector(
                  onTap: () => widget.onFlag(f),
                  child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: C.marker, shape: BoxShape.circle, border: Border.all(color: C.ink, width: 2)), child: const Text('!', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800))),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
