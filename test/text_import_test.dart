import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/services.dart';
import 'package:learnloop/src/text_import.dart';

List<int> u(String s) => utf8.encode(s);
final lorem = List.generate(40, (i) => 'Sentence number $i explains the chain rule in a little more detail for the reader.').join(' ');

void main() {
  test('plain text becomes a source with sections and a title from the file name', () {
    final p = importTextFile('Lecture 3 notes.txt', u('First paragraph about gradients.\n\nSecond paragraph about learning rates and why they matter.'));
    expect(p.kind, 'doc');
    expect(p.title, 'Lecture 3 notes');
    expect(p.passages, isNotEmpty);
    expect(p.passages.first['page'], 1);
    expect(p.hasPassages, true);
    expect(p.meta, startsWith('Text file'));
  });

  test('markdown: title from the first heading, markup removed, words kept', () {
    final md = '---\ntags: [x]\n---\n# Backpropagation\n\nSome **bold** idea with a [link](https://example.com/a) and `code`.\n\n- item one\n- item two\n\n![diagram](img.png)\n\n> a quoted line that adds length to the file so it passes the minimum.';
    final p = importTextFile('bp.md', u(md));
    expect(p.title, 'Backpropagation');
    final all = p.passages.map((x) => x['text']).join(' ');
    expect(all, contains('Some bold idea with a link and code.'));
    expect(all, contains('item one'));
    expect(all, contains('diagram'));
    expect(all, isNot(contains('https://')));
    expect(all, isNot(contains('tags:')));
    expect(all, isNot(contains('**')));
  });

  test('long text is cut into several numbered sections', () {
    final text = List.generate(12, (i) => '$lorem Paragraph $i.').join('\n\n');
    final p = importTextFile('long.txt', u(text));
    expect(p.passages.length, greaterThan(3));
    expect([for (final s in p.passages) s['page']], [for (var i = 1; i <= p.passages.length; i++) i]);
    for (final s in p.passages) { expect((s['text'] as String).length, lessThan(3200)); }
  });

  test('one enormous paragraph is still split', () {
    final p = importTextFile('wall.txt', u(List.filled(6, lorem).join(' ')));
    expect(p.passages.length, greaterThan(2));
  });

  test('the same content gives the same id, so a duplicate can be spotted; different content does not', () {
    final a = importTextFile('a.txt', u(lorem));
    final b = importTextFile('renamed copy.txt', u('  $lorem\n\n'));
    final c = importTextFile('c.txt', u('$lorem And one more sentence that changes the content.'));
    expect(b.id, a.id);
    expect(c.id, isNot(a.id));
  });

  test('refuses binary files, huge files, empty files and files renamed to .txt', () {
    expect(() => importTextFile('x.txt', Uint8List.fromList([80, 75, 3, 4, 0, 0, 1, 2, ...List.filled(60, 65)])), throwsA(contains('does not look like a text file')));
    expect(() => importTextFile('x.txt', Uint8List.fromList(List.filled(maxTextBytes + 1, 65))), throwsA(contains('5 MB')));
    expect(() => importTextFile('x.txt', u('hi')), throwsA(contains('too little text')));
    expect(() => importTextFile('x.md', u('# \n\n')), throwsA(contains('too little text')));
    expect(() => importTextFile('x.txt', Uint8List.fromList(List.filled(300, 0xC3))), throwsA(contains('does not look like a text file')));
  });

  test('a byte-order mark and Windows line endings are handled, and non-English text survives', () {
    final p = importTextFile('w.txt', [0xEF, 0xBB, 0xBF, ...u('Première ligne sur la dérivée.\r\n\r\nSeconde ligne: 微分は変化率です。 Long enough to pass the limit.')]);
    final all = p.passages.map((x) => x['text']).join(' ');
    expect(all, startsWith('Première'));
    expect(all, contains('微分は変化率です'));
  });

  test('file types: only text, md and markdown are read as text', () {
    expect(isTextFile('a.TXT'), true);
    expect(isTextFile('a.md'), true);
    expect(isTextFile('a.markdown'), true);
    expect(isTextFile('a.pdf'), false);
    expect(isTextFile('noext'), false);
  });

  test('the AI can read and cite an imported file like a PDF', () {
    final p = importTextFile('Chain rule.md', u('# Chain rule\n\nThe derivative of a composition multiplies the outer derivative by the inner derivative. $lorem'));
    final nb = Notebook(id: 'n', title: 'Calc', sources: [p]);
    final ev = evidenceFor(nb, query: 'derivative of a composition inner');
    expect(ev, isNotEmpty);
    expect(ev.first.title, contains('Chain rule, section 1'));
    expect(ev.first.abstract, contains('inner derivative'));
    expect(Paper.fromJson(p.toJson()).passages.length, p.passages.length, reason: 'survives saving and reloading');
  });
}
