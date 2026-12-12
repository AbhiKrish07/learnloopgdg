import 'package:flutter/material.dart';
import 'models.dart';
import 'services.dart';
import 'theme.dart';

/// A plotted function with one slider per parameter, as in the design's simulation card.
class SimCard extends StatefulWidget {
  const SimCard(this.sim, {super.key, this.badge = 'Run by Visualizer', this.onPin, this.onRerun, this.onChanged});
  final Sim sim;
  final String badge;
  final VoidCallback? onPin, onRerun, onChanged;
  @override
  State<SimCard> createState() => _SimCardState();
}

class _SimCardState extends State<SimCard> {
  @override
  Widget build(BuildContext context) {
    final s = widget.sim;
    return NbCard(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Lb('Simulation · ${s.title}'),
          if (widget.badge.isNotEmpty)
            Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), decoration: BoxDecoration(color: const Color(0xFF14312B), borderRadius: BorderRadius.circular(99)), child: Text(widget.badge, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF7BE8C8)))),
          if (widget.onRerun != null) NbBtn('Re-run', primary: false, small: true, onTap: widget.onRerun),
          if (widget.onPin != null) NbBtn('Pin to page', small: true, onTap: widget.onPin),
        ]),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final plot = AspectRatio(aspectRatio: 2.4, child: CustomPaint(painter: _Plot(s)));
          final sliders = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final p in s.params) ...[
              Text('${p.name} = ${p.value.toStringAsFixed(2)}', style: const TextStyle(fontSize: 14)),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(activeTrackColor: C.green, thumbColor: C.green, inactiveTrackColor: C.track, overlayColor: C.green.withValues(alpha: .15)),
                child: Slider(value: p.value, min: p.min, max: p.max, onChanged: (v) { setState(() => p.value = v); widget.onChanged?.call(); }),
              ),
            ],
            if (s.note.isNotEmpty) Text(s.note, style: const TextStyle(fontWeight: FontWeight.w700, color: C.green, height: 1.4)),
          ]);
          return c.maxWidth > 560
              ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [Expanded(child: plot), const SizedBox(width: 20), SizedBox(width: 220, child: sliders)])
              : Column(children: [plot, const SizedBox(height: 8), sliders]);
        }),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('y = ${s.expr}', style: const TextStyle(fontSize: 12, color: C.mute))),
      ]),
    );
  }
}

class _Plot extends CustomPainter {
  _Plot(this.s);
  final Sim s;
  @override
  void paint(Canvas canvas, Size size) {
    final vars = {for (final p in s.params) p.name: p.value};
    final e = Expr(s.expr);
    const n = 160;
    final pts = <Offset?>[];
    var lo = double.infinity, hi = -double.infinity;
    final ys = <double?>[];
    for (var i = 0; i <= n; i++) {
      final x = s.xmin + (s.xmax - s.xmin) * i / n;
      double? y;
      try { y = e.eval({...vars, 'x': x}); } catch (_) { y = null; }
      if (y != null && (y.isNaN || y.isInfinite || y.abs() > 1e6)) y = null;
      ys.add(y);
      if (y != null) { lo = y < lo ? y : lo; hi = y > hi ? y : hi; }
    }
    if (lo == double.infinity) { lo = -1; hi = 1; }
    if (hi - lo < 1e-6) { lo -= 1; hi += 1; }
    final pad = (hi - lo) * .12;
    lo -= pad; hi += pad;
    final axis = Paint()..color = C.mute..strokeWidth = 1.5;
    final zeroY = size.height * (1 - (0 - lo) / (hi - lo));
    if (zeroY >= 0 && zeroY <= size.height) canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), axis);
    final zeroX = size.width * (0 - s.xmin) / (s.xmax - s.xmin);
    if (zeroX >= 0 && zeroX <= size.width) canvas.drawLine(Offset(zeroX, 0), Offset(zeroX, size.height), axis);
    for (var i = 0; i <= n; i++) {
      pts.add(ys[i] == null ? null : Offset(size.width * i / n, size.height * (1 - (ys[i]! - lo) / (hi - lo))));
    }
    final line = Paint()..color = C.ink..strokeWidth = 3..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    final path = Path();
    var pen = false;
    for (final p in pts) {
      if (p == null) { pen = false; continue; }
      if (!pen) { path.moveTo(p.dx, p.dy); pen = true; } else { path.lineTo(p.dx, p.dy); }
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _Plot old) => true;
}
