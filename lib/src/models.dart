import 'dart:math';

String newId(String p) => '$p-${Random().nextInt(0xFFFFFF).toRadixString(16)}${DateTime.now().microsecondsSinceEpoch % 0xFFFFF}';

List<T> _list<T>(dynamic v, T Function(Map) f) => [for (final e in (v as List? ?? [])) f(e as Map)];

/// A source: a paper from OpenAlex, or a note/text the user pasted.
class Paper {
  Paper({required this.id, required this.title, this.authors = const [], this.year, this.venue = '', this.abstract = '', this.url = '', this.doi = '', this.kind = 'paper', this.passages = const [], this.vecs});
  final String id, title, venue, abstract, url, doi, kind;
  final List<Map<String, dynamic>> passages; // PDFs: [{page, text}]
  List<List<int>>? vecs; // one small embedding (int8) per passage chunk, used for meaning-based search; null until indexed
  final List<String> authors;
  final int? year;

  String get authorLine => authors.isEmpty ? '' : (authors.length > 3 ? '${authors.take(3).join(', ')} et al.' : authors.join(', '));
  bool get hasPassages => kind == 'pdf' || kind == 'doc';
  String get meta => kind == 'note' ? 'Pasted text' : kind == 'doc' ? 'Document · ${passages.length} ${passages.length == 1 ? 'section' : 'sections'}' : kind == 'pdf' ? 'PDF · ${passages.isEmpty ? 0 : passages.last['page']} pages' : [if (authorLine.isNotEmpty) authorLine, if (year != null) '$year', if (venue.isNotEmpty) venue].join(' · ');
  String get apa {
    if (kind == 'note') return '$title. Provided by the user.';
    if (kind == 'pdf' || kind == 'doc' || kind == 'passage') return title;
    final who = authors.isEmpty ? 'Unknown author' : (authors.length > 6 ? '${authors.take(6).join(', ')}, et al.' : authors.join(', '));
    final link = doi.isNotEmpty ? doi : url;
    return '$who (${year ?? 'n.d.'}). $title.${venue.isNotEmpty ? ' $venue.' : ''}${link.isNotEmpty ? ' $link' : ''}';
  }

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'authors': authors, 'year': year, 'venue': venue, 'abstract': abstract, 'url': url, 'doi': doi, 'kind': kind, 'passages': passages, if (vecs != null) 'vecs': vecs};
  factory Paper.fromJson(Map j) => Paper(
        id: j['id'], title: j['title'], authors: List<String>.from(j['authors'] ?? []), year: j['year'], venue: j['venue'] ?? '',
        abstract: j['abstract'] ?? '', url: j['url'] ?? '', doi: j['doi'] ?? '', kind: j['kind'] ?? 'paper', passages: [for (final x in (j['passages'] as List? ?? [])) Map<String, dynamic>.from(x)],
        vecs: j['vecs'] == null ? null : [for (final v in (j['vecs'] as List)) List<int>.from(v)]);
}

/// A picture placed on a page. Kept small: images over about 1.2 MB are refused so notebooks stay quick to save and sync.
class PageImage {
  PageImage({required this.id, required this.b64, required this.x, required this.y, required this.w, required this.h, this.locked = false});
  final String id, b64;
  double x, y, w, h;
  final bool locked; // a PDF page background: drawn under the ink and never picked up by the lasso
  PageImage copy() => PageImage(id: newId('im'), b64: b64, x: x, y: y, w: w, h: h, locked: locked);
  Map<String, dynamic> toJson() => {'id': id, 'b': b64, 'x': x, 'y': y, 'w': w, 'h': h, if (locked) 'lk': true};
  factory PageImage.fromJson(Map j) => PageImage(id: j['id'], b64: j['b'], x: (j['x'] as num).toDouble(), y: (j['y'] as num).toDouble(), w: (j['w'] as num).toDouble(), h: (j['h'] as num).toDouble(), locked: j['lk'] == true);
}

/// A piece of text placed anywhere on a page. Height follows the text.
class TextBox {
  TextBox({required this.id, required this.x, required this.y, this.w = 320, this.text = '', this.size = 26, this.color = 0xFF0B0B0B});
  final String id;
  double x, y, w, size;
  String text;
  int color;
  TextBox copy() => TextBox(id: newId('tb'), x: x, y: y, w: w, text: text, size: size, color: color);
  Map<String, dynamic> toJson() => {'id': id, 'x': x, 'y': y, 'w': w, 't': text, 's': size, 'c': color};
  factory TextBox.fromJson(Map j) => TextBox(id: j['id'], x: (j['x'] as num).toDouble(), y: (j['y'] as num).toDouble(), w: (j['w'] as num? ?? 320).toDouble(), text: j['t'] ?? '', size: (j['s'] as num? ?? 26).toDouble(), color: j['c'] ?? 0xFF0B0B0B);
}

/// Details of a voice recording kept with a notebook. The sound itself stays on the device that made it (see audio.dart).
class Recording {
  Recording({required this.id, required this.title, required this.secs, DateTime? at}) : at = at ?? DateTime.now();
  final String id;
  String title;
  final int secs;
  final DateTime at;
  Map<String, dynamic> toJson() => {'id': id, 't': title, 's': secs, 'at': at.toIso8601String()};
  factory Recording.fromJson(Map j) => Recording(id: j['id'], title: j['t'] ?? 'Recording', secs: (j['s'] as num? ?? 0).toInt(), at: DateTime.tryParse(j['at'] ?? ''));
}

class Stroke {
  Stroke(this.tool, this.color, this.width, this.pts);
  final String tool; // pen | marker
  final int color;
  final double width;
  final List<double> pts; // x0,y0,x1,y1…
  Stroke copy() => Stroke(tool, color, width, List.of(pts));
  Stroke recoloured(int c) => Stroke(tool, c, width, List.of(pts));
  Map<String, dynamic> toJson() => {'t': tool, 'c': color, 'w': width, 'p': pts.map((e) => (e * 10).round() / 10).toList()};
  factory Stroke.fromJson(Map j) => Stroke(j['t'], j['c'], (j['w'] as num).toDouble(), [for (final e in j['p']) (e as num).toDouble()]);
}

/// A possible mistake the Spotter found. `y` is in page coordinates (page is 800×1100).
class Flag {
  Flag({required this.id, required this.message, this.pattern = '', this.concept = '', this.quote = '', this.y = 100, this.h = 44, this.status = 'open', List<String>? hints}) : hints = hints ?? [];
  final String id, message, pattern, concept, quote;
  double y, h;
  String status; // open | fixed | disputed | dismissed | confirmed
  final List<String> hints;
  Map<String, dynamic> toJson() => {'id': id, 'm': message, 'p': pattern, 'c': concept, 'q': quote, 'y': y, 'h': h, 's': status, 'hints': hints};
  factory Flag.fromJson(Map j) => Flag(id: j['id'], message: j['m'], pattern: j['p'] ?? '', concept: j['c'] ?? '', quote: j['q'] ?? '', y: (j['y'] as num).toDouble(), h: (j['h'] as num).toDouble(), status: j['s'] ?? 'open', hints: List<String>.from(j['hints'] ?? []));
}

class Param {
  Param(this.name, this.min, this.max, this.value);
  final String name;
  final double min, max;
  double value;
  Map<String, dynamic> toJson() => {'name': name, 'min': min, 'max': max, 'value': value};
  factory Param.fromJson(Map j) => Param(j['name'], (j['min'] as num).toDouble(), (j['max'] as num).toDouble(), (j['value'] as num).toDouble());
}

/// A plotted function with sliders, pinned to a page or kept as an artifact.
class Sim {
  Sim({required this.title, required this.expr, this.xmin = -5, this.xmax = 5, this.params = const [], this.note = ''});
  final String title, expr, note;
  final double xmin, xmax;
  final List<Param> params;
  Map<String, dynamic> toJson() => {'title': title, 'expr': expr, 'xmin': xmin, 'xmax': xmax, 'note': note, 'params': params.map((p) => p.toJson()).toList()};
  factory Sim.fromJson(Map j) => Sim(title: j['title'] ?? 'Simulation', expr: j['expr'], xmin: (j['xmin'] as num? ?? -5).toDouble(), xmax: (j['xmax'] as num? ?? 5).toDouble(), note: j['note'] ?? '', params: _list(j['params'], Param.fromJson));
}

class Node {
  Node({required this.id, required this.x, required this.y, this.w = 190, this.h = 110, this.title = '', this.body = '', this.section = false, this.ref = ''});
  final String id;
  double x, y, w, h;
  String title, body, ref; // ref: source/artifact/page this card points to
  final bool section;
  Map<String, dynamic> toJson() => {'id': id, 'x': x, 'y': y, 'w': w, 'h': h, 't': title, 'b': body, 's': section, 'r': ref};
  factory Node.fromJson(Map j) => Node(id: j['id'], x: (j['x'] as num).toDouble(), y: (j['y'] as num).toDouble(), w: (j['w'] as num).toDouble(), h: (j['h'] as num).toDouble(), title: j['t'] ?? '', body: j['b'] ?? '', section: j['s'] ?? false, ref: j['r'] ?? '');
}

class NbPage {
  NbPage({required this.id, this.template = 'grid', this.text = '', List<Stroke>? strokes, List<Flag>? flags, List<Sim>? sims, List<Node>? nodes, List<List<String>>? edges, this.checkedHash = 0, this.paper = 'white', this.ocr = '', List<PageImage>? images, List<TextBox>? boxes})
      : boxes = boxes ?? [], images = images ?? [], strokes = strokes ?? [], flags = flags ?? [], sims = sims ?? [], nodes = nodes ?? [], edges = edges ?? [];
  final String id;
  String template; // blank grid ruled dot cornell typed canvas problems
  String text;
  String paper; // white cream gray
  String ocr; // handwriting turned into text by the AI, kept so it can be searched
  final List<PageImage> images;
  final List<TextBox> boxes;
  final List<Stroke> strokes;
  final List<Flag> flags;
  final List<Sim> sims;
  final List<Node> nodes;
  final List<List<String>> edges;
  int checkedHash; // content the Spotter last looked at
  String lastText = ''; // what the Spotter last saw (not saved)
  int lastStrokes = 0, autoChecks = 0;
  bool get isCanvas => template == 'canvas';
  bool get isTyped => template == 'typed';
  Map<String, dynamic> toJson() => {'id': id, 'tpl': template, 'text': text, 'strokes': strokes.map((s) => s.toJson()).toList(), 'flags': flags.map((f) => f.toJson()).toList(),
        'sims': sims.map((s) => s.toJson()).toList(), 'nodes': nodes.map((n) => n.toJson()).toList(), 'edges': edges, 'ch': checkedHash, 'pp': paper, 'ocr': ocr, 'imgs': images.map((i) => i.toJson()).toList(), if (boxes.isNotEmpty) 'boxes': boxes.map((b) => b.toJson()).toList()};
  factory NbPage.fromJson(Map j) => NbPage(id: j['id'], template: j['tpl'] ?? 'grid', text: j['text'] ?? '', strokes: _list(j['strokes'], Stroke.fromJson), flags: _list(j['flags'], Flag.fromJson),
        sims: _list(j['sims'], Sim.fromJson), nodes: _list(j['nodes'], Node.fromJson), edges: [for (final e in (j['edges'] as List? ?? [])) List<String>.from(e)], checkedHash: j['ch'] ?? 0, paper: j['pp'] ?? 'white', ocr: j['ocr'] ?? '', images: _list(j['imgs'], PageImage.fromJson), boxes: _list(j['boxes'], TextBox.fromJson));
  /// Everything typed on the page: the main text plus any text boxes.
  String get allText => [text.trim(), ...boxes.map((b) => b.text.trim())].where((t) => t.isNotEmpty).join('\n');
}

class Artifact {
  Artifact({required this.id, required this.kind, required this.title, required this.data, DateTime? at}) : at = at ?? DateTime.now();
  final String id, kind; // briefing guide faq review flashcards quiz mindmap sim
  String title;
  final Map<String, dynamic> data;
  final DateTime at;
  Map<String, dynamic> toJson() => {'id': id, 'k': kind, 't': title, 'd': data, 'at': at.toIso8601String()};
  factory Artifact.fromJson(Map j) => Artifact(id: j['id'], kind: j['k'], title: j['t'], data: Map<String, dynamic>.from(j['d']), at: DateTime.tryParse(j['at'] ?? ''));
}

class Msg {
  Msg(this.role, this.text, {this.refs = const []});
  final String role;
  final String text;
  final List<Paper> refs;
  Map<String, dynamic> toJson() => {'role': role, 'text': text, 'refs': refs.map((p) => p.toJson()).toList()};
  factory Msg.fromJson(Map j) => Msg(j['role'], j['text'], refs: _list(j['refs'], Paper.fromJson));
}

class Notebook {
  Notebook({required this.id, required this.title, this.subject = '', this.concept = '', this.color = 0, List<NbPage>? pages, List<Paper>? sources, List<Artifact>? artifacts, List<Msg>? chat, this.folder = '', this.shareId = '', this.favorite = false, List<Recording>? recordings, DateTime? created, DateTime? updated})
      : pages = pages ?? [NbPage(id: newId('pg'))], sources = sources ?? [], artifacts = artifacts ?? [], chat = chat ?? [], recordings = recordings ?? [], created = created ?? DateTime.now(), updated = updated ?? DateTime.now();
  final String id;
  String title, subject, concept;
  int color;
  final List<NbPage> pages;
  final List<Paper> sources;
  final List<Artifact> artifacts;
  final List<Msg> chat;
  final List<Recording> recordings;
  bool favorite;
  String folder; // '' = not in a folder
  String shareId; // id of the online snapshot, '' = not shared
  final DateTime created;
  DateTime updated;

  String get noteText => pages.map((p) => p.allText).where((t) => t.isNotEmpty).join('\n\n');
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'subject': subject, 'concept': concept, 'color': color, 'pages': pages.map((p) => p.toJson()).toList(), 'sources': sources.map((s) => s.toJson()).toList(),
        'artifacts': artifacts.map((a) => a.toJson()).toList(), 'chat': chat.map((m) => m.toJson()).toList(), 'fav': favorite, 'folder': folder, if (shareId.isNotEmpty) 'sh': shareId, if (recordings.isNotEmpty) 'rec': recordings.map((r) => r.toJson()).toList(), 'created': created.toIso8601String(), 'updated': updated.toIso8601String()};
  factory Notebook.fromJson(Map j) => Notebook(id: j['id'], title: j['title'], subject: j['subject'] ?? '', concept: j['concept'] ?? '', color: j['color'] ?? 0, pages: _list(j['pages'], NbPage.fromJson), sources: _list(j['sources'], Paper.fromJson),
        artifacts: _list(j['artifacts'], Artifact.fromJson), chat: _list(j['chat'], Msg.fromJson), favorite: j['fav'] ?? false, folder: j['folder'] ?? '', shareId: j['sh'] ?? '', recordings: _list(j['rec'], Recording.fromJson), created: DateTime.tryParse(j['created'] ?? ''), updated: DateTime.tryParse(j['updated'] ?? ''));
}

/// One thing the learner proved or slipped on. Mastery is derived from these, never from time spent.
class Evidence {
  Evidence(this.kind, this.concept, this.text, [DateTime? at]) : at = at ?? DateTime.now();
  final String kind; // slip fixed retest_pass retest_fail page
  final String concept, text;
  final DateTime at;
  Map<String, dynamic> toJson() => {'k': kind, 'c': concept, 't': text, 'at': at.toIso8601String()};
  factory Evidence.fromJson(Map j) => Evidence(j['k'], j['c'], j['t'], DateTime.tryParse(j['at'] ?? ''));
}

/// One level of a course: it belongs to a unit, teaches one concept, and ends with questions.
class CourseItem {
  CourseItem(this.title, this.module, {this.summary = '', this.concept = '', List<Map<String, dynamic>>? questions, this.score = -1, this.total = 0})
      : questions = questions ?? [];
  final String title, module, summary;
  String concept; // the short lesson text, written when the level is first opened
  final List<Map<String, dynamic>> questions;
  int score, total; // correct answers on the best attempt; -1 means not played yet
  bool get loaded => questions.isNotEmpty;
  bool get done => score >= 0 && total > 0 && score / total >= .6;
  Map<String, dynamic> toJson() => {'t': title, 'm': module, 's': summary, 'c': concept, 'q': questions, 'sc': score, 'n': total};
  factory CourseItem.fromJson(Map j) => CourseItem(j['t'], j['m'] ?? '', summary: j['s'] ?? '', concept: j['c'] ?? '', questions: [for (final q in (j['q'] as List? ?? [])) Map<String, dynamic>.from(q)], score: j['sc'] ?? -1, total: j['n'] ?? 0);
}

/// Google Gemini (through its OpenAI-compatible endpoint) is the only provider. The student supplies the key.
class AiConfig {
  AiConfig({String? key})
      : key = (key == null || key.isEmpty) ? const String.fromEnvironment('GEMINI_API_KEY') : key;
  final String key;
  static const provider = 'Google Gemini';
  /// Tolerates a pasted key with spaces, quotes or a leading "Bearer ".
  String get cleanKey => key.trim().replaceFirst(RegExp('^Bearer ', caseSensitive: false), '').replaceAll('"', '').replaceAll("'", '').trim();
  String get url => 'https://generativelanguage.googleapis.com/v1beta/openai';
  String get modelName => const String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-2.5-flash');
  String get visionName => modelName;
  /// Speech model for audio overviews (two voices in one request).
  String get ttsName => const String.fromEnvironment('GEMINI_TTS_MODEL', defaultValue: 'gemini-2.5-flash-preview-tts');
  /// A cheaper, faster model for the frequent jobs (page checks, hints, cards, formatting).
  String get lightName => const String.fromEnvironment('GEMINI_LIGHT_MODEL', defaultValue: 'gemini-flash-lite-latest');
  /// Ready with a personal key, or when the server proxy is available and someone is signed in.
  bool get ready => cleanKey.isNotEmpty || (cloudReady?.call() ?? false) || (localReady?.call() ?? false);
  static bool Function()? localReady;
  static bool Function()? cloudReady;
}
