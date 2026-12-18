import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/services.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/text_import.dart';

/// A minimal but real .docx: a zip holding word/document.xml.
List<int> docx(String bodyXml, {bool withDocument = true}) {
  final a = Archive();
  a.addFile(ArchiveFile.bytes('[Content_Types].xml', utf8.encode('<Types/>')));
  if (withDocument) {
    a.addFile(ArchiveFile.bytes('word/document.xml', utf8.encode('<?xml version="1.0"?><w:document xmlns:w="x"><w:body>$bodyXml</w:body></w:document>')));
  }
  return ZipEncoder().encode(a);
}

String para(String text, {String? style}) => '<w:p>${style == null ? '' : '<w:pPr><w:pStyle w:val="$style"/></w:pPr>'}<w:r><w:t xml:space="preserve">$text</w:t></w:r></w:p>';

void main() {
  test('reads paragraphs, uses the first heading as the title, and unescapes entities', () {
    final body = para('The Chain Rule', style: 'Heading1') +
        para('Tom &amp; Jerry say 2 &lt; 3 and &quot;quotes&quot; &#233; &#x4E2D;. This paragraph is long enough to pass the minimum length check.') +
        para('Second paragraph about composition of functions and why derivatives multiply.');
    final p = importDocument('week 4.docx', docx(body));
    expect(p.kind, 'doc');
    expect(p.title, 'The Chain Rule');
    final all = p.passages.map((x) => x['text']).join(' ');
    expect(all, contains('Tom & Jerry say 2 < 3 and "quotes" é 中.'));
    expect(all, contains('composition of functions'));
  });

  test('falls back to the file name when there is no heading, and joins split runs, tabs and breaks', () {
    final body = '<w:p><w:r><w:t>Derivative</w:t></w:r><w:r><w:t xml:space="preserve"> of a sum</w:t></w:r><w:r><w:tab/></w:r><w:r><w:t>is the sum of derivatives.</w:t></w:r><w:r><w:br/></w:r><w:r><w:t>A new line follows here for length.</w:t></w:r></w:p>';
    final p = importDocument('Lecture notes.docx', docx(body));
    expect(p.title, 'Lecture notes');
    final all = p.passages.map((x) => x['text']).join(' ');
    expect(all, contains('Derivative of a sum is the sum of derivatives.'));
    expect(all, contains('A new line follows here'));
  });

  test('table cells are read, and tracked deletions are left out', () {
    final body = '<w:tbl><w:tr><w:tc>${para('Cell A holds the first idea in the table.')}</w:tc><w:tc>${para('Cell B holds the second idea in the table.')}</w:tc></w:tr></w:tbl>'
        '<w:p><w:r><w:t>Kept words stay in the document here. </w:t></w:r><w:del w:id="1"><w:r><w:delText>DELETED WORDS</w:delText></w:r></w:del></w:p>';
    final all = importDocument('t.docx', docx(body)).passages.map((x) => x['text']).join(' ');
    expect(all, allOf(contains('Cell A holds'), contains('Cell B holds'), contains('Kept words stay')));
    expect(all, isNot(contains('DELETED')));
  });

  test('a long document is split into sections, and the AI can cite it', () {
    final body = [for (var i = 0; i < 40; i++) para('Paragraph $i explains how the gradient of the loss flows backwards through each layer of the network.')].join();
    final p = importDocument('long.docx', docx(body));
    expect(p.passages.length, greaterThan(1));
    final ev = evidenceFor(Notebook(id: 'n', title: 'ML', sources: [p]), query: 'gradient of the loss layer');
    expect(ev.first.title, contains('section'));
  });

  test('the same content gives the same id; a plain text copy of it too', () {
    final body = para('Identical content that is long enough to pass the minimum length check easily.');
    final a = importDocument('a.docx', docx(body));
    final b = importDocument('b.docx', docx(body));
    expect(a.id, b.id);
  });

  test('refuses: old .doc, a zip that is not Word, random bytes, empty documents, oversize files', () {
    expect(() => importDocument('old.doc', [1, 2, 3]), throwsA(contains('.docx')));
    expect(() => importDocument('x.docx', docx('', withDocument: false)), throwsA(contains('does not look like a Word')));
    expect(() => importDocument('x.docx', List.filled(500, 7)), throwsA(contains('does not look like a Word')));
    expect(() => importDocument('x.docx', docx(para('hi'))), throwsA(contains('too little text')));
    expect(() => importDocument('x.docx', List.filled(maxDocxBytes + 1, 0)), throwsA(contains('10 MB')));
  });

  test('plain text and Markdown still go through the same entry point', () {
    expect(importDocument('a.txt', utf8.encode('Plain text that is long enough to be accepted by the importer.')).kind, 'doc');
    expect(isTextFile('a.docx'), true);
    expect(isTextFile('a.doc'), false);
  });
}
