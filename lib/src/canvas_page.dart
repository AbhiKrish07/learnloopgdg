import 'package:flutter/material.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart';

/// Free canvas: drag cards around, connect two cards, add sections, pull in sources and artifacts.
class CanvasPage extends StatefulWidget {
  const CanvasPage({super.key, required this.page, required this.nb, required this.store, required this.onEdit});
  final NbPage page;
  final Notebook nb;
  final Store store;
  final VoidCallback onEdit;
  @override
  State<CanvasPage> createState() => _CanvasPageState();
}

class _CanvasPageState extends State<CanvasPage> {
  String? linkFrom;
  NbPage get p => widget.page;

  void _add({bool section = false, String title = '', String body = '', String ref = ''}) {
    p.nodes.add(Node(id: newId('nd'), x: 60.0 + p.nodes.length * 24, y: 60.0 + p.nodes.length * 24, w: section ? 360 : 240, h: section ? 220 : 130, title: title.isEmpty ? (section ? 'Section' : 'Idea') : title, body: body, section: section, ref: ref));
    widget.onEdit();
    setState(() {});
  }

  Future<void> _edit(Node n) async {
    final t = TextEditingController(text: n.title), b = TextEditingController(text: n.body);
    final r = await showDialog<String>(context: context, builder: (c) => AlertDialog(
      title: const Text('Edit card'),
      content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [NbField(controller: t, hint: 'Title'), const SizedBox(height: 10), NbField(controller: b, hint: 'Notes', lines: 3)])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, 'del'), child: const Text('Delete')), TextButton(onPressed: () => Navigator.pop(c, 'ok'), child: const Text('Save'))],
    ));
    if (r == 'del') { p.nodes.remove(n); p.edges.removeWhere((e) => e.contains(n.id)); }
    if (r == 'ok') { n.title = t.text; n.body = b.text; }
    widget.onEdit();
    if (mounted) setState(() {});
  }

  void _pull() => showModalBottomSheet(context: context, backgroundColor: C.panel, builder: (c) => ListView(padding: const EdgeInsets.all(20), children: [
        Text('Add from this notebook', style: serif(24)),
        const SizedBox(height: 10),
        if (widget.nb.sources.isEmpty && widget.nb.artifacts.isEmpty) const Text('No sources or artifacts yet. Add some in the Studio tab.', style: TextStyle(color: C.mute)),
        for (final s in widget.nb.sources) ListTile(title: Text(s.title, maxLines: 2), subtitle: const Text('Source'), onTap: () { Navigator.pop(c); _add(title: s.title, body: s.meta, ref: 'source'); }),
        for (final a in widget.nb.artifacts) ListTile(title: Text(a.title), subtitle: Text(a.kind), onTap: () { Navigator.pop(c); _add(title: a.title, body: a.kind, ref: 'artifact'); }),
      ]));

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 8, runSpacing: 8, children: [
          NbBtn('+ Card', small: true, onTap: () => _add()),
          NbBtn('+ Section', small: true, primary: false, onTap: () => _add(section: true)),
          NbBtn('Add source or artifact', small: true, primary: false, onTap: _pull),
          if (linkFrom != null) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Tap another card to connect')),
        ])),
        Expanded(
          child: ClipRect(
            child: InteractiveViewer(
              constrained: false, minScale: .4, maxScale: 2, boundaryMargin: const EdgeInsets.all(400),
              child: Container(
                width: 2400, height: 1600, color: C.bg,
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: _Edges(p))),
                  for (final n in p.nodes.where((n) => n.section)) _node(n),
                  for (final n in p.nodes.where((n) => !n.section)) _node(n),
                ]),
              ),
            ),
          ),
        ),
      ]);

  Widget _node(Node n) => Positioned(
        left: n.x, top: n.y, width: n.w, height: n.h,
        child: GestureDetector(
          onPanUpdate: (d) { setState(() { n.x += d.delta.dx; n.y += d.delta.dy; }); },
          onPanEnd: (_) => widget.onEdit(),
          onDoubleTap: () => _edit(n),
          onLongPress: () => setState(() => linkFrom = n.id),
          onTap: () {
            if (linkFrom != null && linkFrom != n.id) { p.edges.add([linkFrom!, n.id]); linkFrom = null; widget.onEdit(); setState(() {}); }
            else if (linkFrom == n.id) { setState(() => linkFrom = null); }
          },
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: n.section ? C.slip.withValues(alpha: .5) : C.panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: linkFrom == n.id ? C.accent : C.ink, width: 2.5), boxShadow: n.section ? null : const [BoxShadow(color: C.ink, offset: Offset(4, 4))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              if (n.body.isNotEmpty) Expanded(child: Text(n.body, overflow: TextOverflow.fade, style: const TextStyle(color: C.mute, fontSize: 13, height: 1.35))),
            ]),
          ),
        ),
      );
}

class _Edges extends CustomPainter {
  _Edges(this.p);
  final NbPage p;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = C.ink..strokeWidth = 2.5..style = PaintingStyle.stroke;
    for (final e in p.edges) {
      final a = p.nodes.where((n) => n.id == e[0]), b = p.nodes.where((n) => n.id == e[1]);
      if (a.isEmpty || b.isEmpty) continue;
      canvas.drawLine(Offset(a.first.x + a.first.w / 2, a.first.y + a.first.h / 2), Offset(b.first.x + b.first.w / 2, b.first.y + b.first.h / 2), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _Edges old) => true;
}
