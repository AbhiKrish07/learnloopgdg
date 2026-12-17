import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'models.dart';
import 'page_sheet.dart';

const maxPdfPages = 40;

/// Where a rendered PDF page sits on a notebook page: fitted inside 800×1100 and centred.
Rect fitPdfPage(double w, double h) {
  if (w <= 0 || h <= 0) return const Rect.fromLTWH(0, 0, pageW, pageH);
  final k = (pageW / w) < (pageH / h) ? pageW / w : pageH / h;
  final fw = w * k, fh = h * k;
  return Rect.fromLTWH((pageW - fw) / 2, (pageH - fh) / 2, fw, fh);
}

/// How many pages a PDF has.
int pdfPageCount(Uint8List bytes) {
  final d = PdfDocument(inputBytes: bytes);
  try { return d.pages.count; } finally { d.dispose(); }
}

/// Turns each PDF page into a notebook page with the PDF page as a locked picture behind the ink,
/// so pen, highlighter, shapes and text boxes all work on top of it. Made on this device.
Future<List<NbPage>> pdfToPages(Uint8List bytes, {int maxPages = maxPdfPages, void Function(int done, int total)? onProgress}) async {
  final total = pdfPageCount(bytes).clamp(1, maxPages);
  final out = <NbPage>[];
  await for (final r in Printing.raster(bytes, pages: [for (var i = 0; i < total; i++) i], dpi: 96)) {
    final png = await r.toPng();
    final box = fitPdfPage(r.width.toDouble(), r.height.toDouble());
    out.add(NbPage(
      id: newId('pg'), template: 'blank', paper: 'white',
      images: [PageImage(id: newId('im'), b64: base64Encode(png), x: box.left, y: box.top, w: box.width, h: box.height, locked: true)],
    ));
    onProgress?.call(out.length, total);
  }
  return out;
}
