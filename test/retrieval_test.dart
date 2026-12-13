import 'dart:ui' show Rect;
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  test('PDF text is extracted per page and chunked with page numbers', () {
    final doc = PdfDocument();
    doc.pages.add().graphics.drawString('Backpropagation applies the chain rule backwards.', PdfStandardFont(PdfFontFamily.helvetica, 12), bounds: const Rect.fromLTWH(0, 0, 400, 50));
    doc.pages.add().graphics.drawString('Gradient descent updates weights.', PdfStandardFont(PdfFontFamily.helvetica, 12), bounds: const Rect.fromLTWH(0, 0, 400, 50));
    final pages = extractPdf(doc.saveSync());
    doc.dispose();
    expect(pages.length, 2);
    expect(pages[1]['text'], contains('Gradient'));
    expect(chunkPages(pages).map((c) => c['page']), [1, 2]);
  });

  test('AI evidence includes the student notes and the best PDF passages, and cites pages', () async {
    final words = List.generate(500, (i) => i < 250 ? 'filler$i' : 'gradient$i').join(' ');
    final nb = Notebook(id: 'n', title: 'T', pages: [NbPage(id: 'p', text: 'My idea: backprop reuses gradients.')], sources: [
      Paper(id: 's1', title: 'Book', kind: 'pdf', passages: [{'page': 1, 'text': 'apples oranges bananas ' * 40}, {'page': 7, 'text': 'The chain rule multiplies local derivatives. ' * 30}, {'page': 9, 'text': words}]),
    ]);
    final ev = evidenceFor(nb, query: 'chain rule derivatives', k: 4);
    expect(ev.any((e) => e.kind == 'note'), isTrue);
    expect(ev.any((e) => e.title == 'Book, p. 7'), isTrue);
    final ai = Ai(AiConfig(key: "k"), client: MockClient((_) async => http.Response(jsonEncode({'choices': [{'message': {'content': jsonEncode({'answer': 'It multiplies derivatives [E2].'})}}]}), 200)));
    final m = await Coach(ai).ask(nb, 'what is the chain rule?');
    expect(m.refs.single.title, contains('p.'));
  });

  test('scanned PDF with no text is detected', () {
    final doc = PdfDocument()..pages.add();
    final pages = extractPdf(doc.saveSync());
    doc.dispose();
    expect(pages.map((p) => p['text']).join().trim(), isEmpty);
  });
}
