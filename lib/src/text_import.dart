import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'models.dart';

/// Largest text or Markdown file accepted, so a notebook stays quick to open and sync.
const maxTextBytes = 5 * 1024 * 1024;

/// Largest Word file accepted, and the most text it may unpack to (a guard against files built to blow up when opened).
const maxDocxBytes = 10 * 1024 * 1024;
const maxDocxXmlBytes = 40 * 1024 * 1024;

/// File types read as text on this device: plain text, Markdown and Word (.docx).
const textExtensions = ['txt', 'md', 'markdown', 'docx'];

bool isTextFile(String name) => textExtensions.contains(name.split('.').last.toLowerCase());

/// Reads any of the supported text-like files. Throws a message fit to show the person.
Paper importDocument(String fileName, List<int> bytes) {
  final n = fileName.toLowerCase();
  if (n.endsWith('.docx')) return importDocx(fileName, bytes);
  if (n.endsWith('.doc')) throw 'Old Word files (.doc) are not supported. Save it as .docx and try again.';
  return importTextFile(fileName, bytes);
}

/// Reads a Word (.docx) file on this device: paragraphs, headings, lists and table cells, as text. Images, comments and tracked
/// deletions are not read. The first Title or Heading 1 paragraph names the source.
Paper importDocx(String fileName, List<int> bytes) {
  if (bytes.length > maxDocxBytes) throw 'Word files can be up to 10 MB.';
  Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw 'That does not look like a Word (.docx) file. A password-protected file cannot be read.';
  }
  final entry = zip.findFile('word/document.xml');
  if (entry == null) throw 'That does not look like a Word (.docx) file.';
  if (entry.size > maxDocxXmlBytes) throw 'That Word file is too large to read.';
  final xml = utf8.decode(entry.content as List<int>, allowMalformed: true);

  final paras = <String>[];
  String? heading;
  for (final m in RegExp(r'<w:p[ >][\s\S]*?</w:p>').allMatches(xml)) {
    final p = m.group(0)!;
    // Deleted text (tracked changes) is not part of the document.
    final live = p.replaceAll(RegExp(r'<w:del [\s\S]*?</w:del>'), '');
    final b = StringBuffer();
    for (final t in RegExp(r'<w:t(?: [^>]*)?>([\s\S]*?)</w:t>|<w:tab/>|<w:br/>|<w:cr/>').allMatches(live)) {
      final all = t.group(0)!;
      if (all.startsWith('<w:tab')) {
        b.write(' ');
      } else if (all.startsWith('<w:br') || all.startsWith('<w:cr')) {
        b.write('\n');
      } else {
        b.write(_unescapeXml(t.group(1) ?? ''));
      }
    }
    final line = b.toString().trim();
    if (line.isEmpty) continue;
    heading ??= RegExp(r'<w:pStyle w:val="(?:Title|Heading1|heading1)"').hasMatch(p) ? line : null;
    paras.add(line);
  }
  final text = paras.join('\n\n').trim();
  if (text.length < 40) throw 'That file has too little text to use.';
  var title = (heading ?? fileName.replaceAll(RegExp(r'\.docx$', caseSensitive: false), '')).trim();
  if (title.isEmpty) title = 'Word document';
  if (title.length > 120) title = title.substring(0, 120);
  return _source(title, text);
}

String _unescapeXml(String s) => s
    .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)))
    .replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'").replaceAll('&amp;', '&');

Paper _source(String title, String text) {
  final id = 'doc-${sha256.convert(utf8.encode(text.replaceAll(RegExp(r'\s+'), ' ').toLowerCase())).toString().substring(0, 16)}';
  return Paper(id: id, title: title, kind: 'doc', abstract: text.substring(0, text.length < 400 ? text.length : 400).replaceAll(RegExp(r'\s+'), ' '), passages: sectionsOf(text));
}

/// Turns a .txt, .md or .markdown file into a source whose passages are searched and cited like PDF pages.
/// Throws a message fit to show the person. The id comes from the content, so adding the same file twice is detectable.
Paper importTextFile(String fileName, List<int> bytes) {
  if (bytes.length > maxTextBytes) throw 'Text files can be up to 5 MB.';
  if (bytes.contains(0)) throw 'That does not look like a text file.';
  var raw = utf8.decode(bytes, allowMalformed: true);
  if (raw.startsWith('﻿')) raw = raw.substring(1);
  // A file that is mostly broken characters is something else (an image, a spreadsheet) renamed.
  if (raw.isNotEmpty && '�'.allMatches(raw).length > raw.length * 0.02) throw 'That does not look like a text file.';

  final isMd = fileName.toLowerCase().endsWith('.md') || fileName.toLowerCase().endsWith('.markdown');
  final text = (isMd ? markdownToText(raw) : raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n')).trim();
  if (text.length < 40) throw 'That file has too little text to use.';

  var title = fileName.replaceAll(RegExp(r'\.(txt|md|markdown)$', caseSensitive: false), '').trim();
  if (isMd) {
    final h = RegExp(r'^\s*#{1,2}\s+(.+?)\s*#*\s*$', multiLine: true).firstMatch(raw);
    if (h != null && h.group(1)!.trim().isNotEmpty) title = h.group(1)!.trim();
  }
  if (title.isEmpty) title = 'Text file';
  if (title.length > 120) title = title.substring(0, 120);

  return _source(title, text);
}

/// Splits text into numbered sections of about 1800 characters, breaking at blank lines where it can.
/// The number plays the part of a page number when the AI cites the source.
List<Map<String, dynamic>> sectionsOf(String text, {int target = 1800}) {
  final out = <Map<String, dynamic>>[];
  var cur = StringBuffer();
  void flush() {
    final t = cur.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isNotEmpty) out.add({'page': out.length + 1, 'text': t});
    cur = StringBuffer();
  }

  // Cut any enormous paragraph into pieces at sentence ends first, then pack every piece the same way.
  final pieces = <String>[];
  for (final para in text.split(RegExp(r'\n\s*\n'))) {
    var p = para.trim();
    while (p.length > target * 1.5) {
      var cut = p.lastIndexOf(RegExp(r'[.!?]\s'), target);
      if (cut < target ~/ 2) cut = target;
      pieces.add(p.substring(0, cut + 1).trim());
      p = p.substring(cut + 1).trim();
    }
    if (p.isNotEmpty) pieces.add(p);
  }
  for (final p in pieces) {
    if (cur.length + p.length > target && cur.isNotEmpty) flush();
    cur.write('$p\n\n');
  }
  flush();
  return out;
}

/// Keeps the words of Markdown and drops the markup that would only add noise to a search or a summary.
String markdownToText(String md) {
  var s = md.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  s = s.replaceFirst(RegExp(r'^---\n[\s\S]*?\n---\n'), ''); // front matter
  s = s.replaceAllMapped(RegExp(r'```[^\n]*\n([\s\S]*?)```'), (m) => m.group(1)!); // code fences: keep the code text
  s = s.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!); // images: keep the alt text
  s = s.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m.group(1)!); // links: keep the label
  s = s.replaceAll(RegExp(r'^\s{0,3}#{1,6}\s+', multiLine: true), ''); // heading marks
  s = s.replaceAll(RegExp(r'^\s{0,3}>\s?', multiLine: true), ''); // quote marks
  s = s.replaceAll(RegExp(r'^\s*[-*+]\s+(?=\S)', multiLine: true), ''); // bullets
  s = s.replaceAllMapped(RegExp(r'(\*\*|__)(.+?)\1'), (m) => m.group(2)!);
  s = s.replaceAllMapped(RegExp(r'(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])'), (m) => m.group(1)!);
  s = s.replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1)!);
  s = s.replaceAll(RegExp(r'<[^>]+>'), '');
  return s;
}
