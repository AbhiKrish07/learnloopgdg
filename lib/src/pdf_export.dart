import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Color, Offset, Rect, Size;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'models.dart';
import 'page_sheet.dart';

String _latin(String t) => t.replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E\xA0-\xFF]'), '?');

/// A PDF of the whole notebook: paper, pictures, typed text and ink as vector lines. Made on this device.
Uint8List exportPdf(Notebook nb) {
  final doc = PdfDocument();
  doc.pageSettings.margins.all = 0;
  doc.pageSettings.size = const Size(pageW, pageH);
  try {
    for (final p in nb.pages) {
      final g = doc.pages.add().graphics;
      final paper = paperColors[p.paper] ?? paperColors['white']!;
      g.drawRectangle(brush: PdfSolidBrush(PdfColor((paper.r * 255).round(), (paper.g * 255).round(), (paper.b * 255).round())), bounds: const Rect.fromLTWH(0, 0, pageW, pageH));
      _template(g, p);
      for (final im in p.images) {
        try { g.drawImage(PdfBitmap(base64Decode(im.b64)), Rect.fromLTWH(im.x, im.y, im.w, im.h)); } catch (_) {}
      }
      final text = _latin(p.isCanvas ? p.nodes.map((n) => '${n.title}${n.body.isEmpty ? '' : '\n${n.body}'}').join('\n\n') : p.text);
      if (text.trim().isNotEmpty) {
        g.drawString(text, PdfStandardFont(PdfFontFamily.helvetica, 20), brush: PdfSolidBrush(PdfColor(11, 11, 11)), bounds: const Rect.fromLTWH(48, 28, pageW - 96, pageH - 56));
      }
      for (final b in p.boxes) {
        final t = b.text.replaceAll(RegExp(r'[^\x09\x0A\x0D\x20-\x7E\xA0-\xFF]'), ''); // stickers (emoji) cannot be written with the built-in font, so they are left out of the PDF
        if (t.trim().isEmpty) continue;
        final c = Color(b.color);
        g.drawString(t, PdfStandardFont(PdfFontFamily.helvetica, b.size * .8), brush: PdfSolidBrush(PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round())), bounds: Rect.fromLTWH(b.x, b.y, b.w, pageH - b.y));
      }
      for (final s in p.strokes) { _stroke(g, s); }
    }
    if (nb.pages.isEmpty) doc.pages.add();
    return Uint8List.fromList(doc.saveSync());
  } finally {
    doc.dispose();
  }
}

void _template(PdfGraphics g, NbPage p) {
  final pen = PdfPen(PdfColor(214, 213, 196), width: 1);
  const w = pageW, h = pageH;
  switch (p.isTyped || p.isCanvas ? 'blank' : p.template) {
    case 'grid':
      for (var x = 0.0; x <= w; x += 28) { g.drawLine(pen, Offset(x, 0), Offset(x, h)); }
      for (var y = 0.0; y <= h; y += 28) { g.drawLine(pen, Offset(0, y), Offset(w, y)); }
    case 'ruled' || 'problems':
      for (var y = 42.0; y <= h; y += 42) { g.drawLine(pen, Offset(0, y), Offset(w, y)); }
    case 'dot':
      final b = PdfSolidBrush(PdfColor(168, 165, 143));
      for (var x = 14.0; x < w; x += 28) { for (var y = 14.0; y < h; y += 28) { g.drawEllipse(Rect.fromLTWH(x - 1, y - 1, 2, 2), brush: b); } }
    case 'cornell':
      for (var y = 42.0; y <= h - 200; y += 42) { g.drawLine(pen, Offset(0, y), Offset(w, y)); }
      final r = PdfPen(PdfColor(154, 166, 189), width: 1.5);
      g.drawLine(r, Offset(w * .3, 0), Offset(w * .3, h - 200));
      g.drawLine(r, Offset(0, h - 200), Offset(w, h - 200));
  }
}

void _stroke(PdfGraphics g, Stroke s) {
  final q = s.pts;
  if (q.length < 2) return;
  final marker = s.tool == 'marker';
  final c = s.color;
  final pen = PdfPen(PdfColor((c >> 16) & 255, (c >> 8) & 255, c & 255), width: marker ? s.width * 4 : (s.tool == 'pencil' ? s.width * .8 : s.width))
    ..lineCap = marker ? PdfLineCap.flat : PdfLineCap.round
    ..lineJoin = PdfLineJoin.round;
  g.save();
  g.setTransparency(marker ? .38 : (s.tool == 'pencil' ? .78 : 1));
  if (q.length == 2) {
    g.drawEllipse(Rect.fromCenter(center: Offset(q[0], q[1]), width: pen.width, height: pen.width), brush: PdfSolidBrush(pen.color));
  } else {
    for (var i = 2; i + 1 < q.length; i += 2) { g.drawLine(pen, Offset(q[i - 2], q[i - 1]), Offset(q[i], q[i + 1])); }
  }
  g.restore();
}
