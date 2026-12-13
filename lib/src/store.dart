import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'services.dart';

/// The seeded concept path, in learning order.
const conceptPath = ['Functions', 'Derivatives', 'Composition', 'Chain rule', 'Computational graphs', 'Backpropagation', 'Gradient descent'];
const levelNames = ['NEXT', 'EXPOSED', 'FAMILIAR', 'UNDERSTOOD', 'APPLIED'];

class Store extends ChangeNotifier {
  Store(this._p, this._db, this.userId) {
    cfg = AiConfig(
      provider: _p.getString('provider') ?? 'Groq',
      key: _p.getString('key') ?? '',
      model: _p.getString('model') ?? '',
      baseUrl: _p.getString('baseUrl') ?? '',
      visionModel: _p.getString('visionModel') ?? '',
    );
    nudge = _p.getInt('nudge') ?? 1;
    palm = _p.getBool('palm') ?? false;
    for (final a in agentNames) { agents[a] = _p.getBool('agent_$a') ?? a != 'Recall'; }
    try {
      final d = jsonDecode(_db.get('data:$userId') ?? '{}') as Map;
      notebooks = [for (final n in (d['notebooks'] as List? ?? [])) Notebook.fromJson(n)];
      evidence = [for (final e in (d['evidence'] as List? ?? [])) Evidence.fromJson(e)];
      course = [for (final c in (d['course'] as List? ?? [])) CourseItem.fromJson(c)];
      courseGoal = d['goal'] ?? '';
    } catch (_) {}
  }
  final SharedPreferences _p;
  final Box<String> _db; // notebooks, evidence and course live here, one record per account
  final String userId;
  static const agentNames = ['Spotter', 'Coach', 'Visualizer', 'Wonder', 'Recall', 'Sources'];
  late AiConfig cfg;
  late int nudge; // 0 quiet, 1 normal, 2 eager
  late bool palm;
  bool get consent => cfg.url.isNotEmpty && _p.getString('consent:$userId') == cfg.url;
  final Map<String, bool> agents = {};
  List<Notebook> notebooks = [];
  List<Evidence> evidence = [];
  List<CourseItem> course = [];
  String courseGoal = '';
  Timer? _t;

  bool get seenSetup => _p.getBool('seenSetup') ?? false;
  Future<void> markSetupSeen() => _p.setBool('seenSetup', true);
  Duration get pause => Duration(milliseconds: const [5000, 2500, 1200][nudge]);

  Future<void> saveConfig(AiConfig c) async {
    cfg = c;
    await _p.setString('provider', c.provider);
    await _p.setString('key', c.key.trim());
    await _p.setString('model', c.model.trim());
    await _p.setString('baseUrl', c.baseUrl.trim());
    await _p.setString('visionModel', c.visionModel.trim());
    await markSetupSeen();
    notifyListeners();
  }

  Future<void> setPref(String k, Object v) async {
    if (k == 'nudge') { nudge = v as int; await _p.setInt(k, v); }
    if (k == 'palm') { palm = v as bool; await _p.setBool(k, v); }
    if (k == 'consent') {
      if (v == true && cfg.url.isNotEmpty) {
        await _p.setString('consent:$userId', cfg.url);
      } else {
        await _p.remove('consent:$userId');
      }
    }
    if (k.startsWith('agent_')) { agents[k.substring(6)] = v as bool; await _p.setBool(k, v); }
    notifyListeners();
  }

  Notebook add(String title, String subject) {
    final n = Notebook(id: newId('nb'), title: title, subject: subject, concept: title, color: notebooks.length % 5);
    notebooks.insert(0, n);
    changed();
    return n;
  }

  /// A ready-made notebook so the app can be shown without typing or an API key.
  Notebook loadDemo() {
    final n = Notebook(id: newId('nb'), title: 'Backpropagation', subject: 'Machine learning', concept: 'Chain rule', color: 1, sources: [
      Paper(id: newId('s'), title: 'Primer: the chain rule', kind: 'note', abstract: 'The chain rule says that the derivative of a composition f(g(x)) is f prime of g(x) multiplied by g prime of x. The derivative of the inner function must always be multiplied in. For example the derivative of sin(x squared) is cos(x squared) times 2x, not just cos(x squared).'),
      Paper(id: newId('s'), title: 'Primer: backpropagation', kind: 'note', abstract: 'Backpropagation computes the gradient of the loss with respect to every weight by applying the chain rule backwards through a computational graph. Each node multiplies the gradient arriving from above by its own local derivative. Gradient descent then moves each weight a small step against its gradient.'),
    ], pages: [
      NbPage(id: newId('pg'), template: 'ruled', text: "Chain rule: d/dx f(g(x)) = f'(g(x)) * g'(x)\nSo d/dx sin(x^2) = cos(x^2)\nBackprop sends gradients backwards through the graph.", flags: [
        Flag(id: newId('fl'), message: 'The inner function x^2 also has a derivative. Is it used here?', pattern: 'Forgets inner derivative', concept: 'Chain rule', quote: 'cos(x^2)', y: 70, h: 44),
      ]),
    ]);
    notebooks.insert(0, n);
    log('slip', 'Chain rule', 'Forgets inner derivative');
    log('fixed', 'Derivatives', 'Power rule');
    log('retest_pass', 'Functions', 'Demo');
    log('page', 'Composition', 'demo');
    changed();
    return n;
  }

  void remove(Notebook n) { notebooks.remove(n); changed(); }

  void log(String kind, String concept, String text) {
    evidence.insert(0, Evidence(kind, concept.isEmpty ? 'General' : concept, text));
    changed();
  }

  Future<void> saveMemory(Notebook nb, String text) async {
    if (!notebooks.contains(nb)) throw StateError('Notebook unavailable');
    final previous = nb.memory;
    nb.memory = text.trim();
    try {
      await flush();
    } catch (_) {
      nb.memory = previous;
      rethrow;
    }
    notifyListeners();
  }

  Future<void> clearChat(Notebook nb) async {
    if (asking(nb) || !notebooks.contains(nb)) return;
    final previous = nb.chat.toList();
    nb.chat.clear();
    try {
      await flush();
    } catch (_) {
      nb.chat.insertAll(0, previous);
      rethrow;
    }
    notifyListeners();
  }

  final _pending = <Notebook>{};
  bool asking(Notebook nb) => _pending.contains(nb);

  /// Both interfaces use the same history. Commit a complete turn only after
  /// the provider answers so the current question is never sent twice.
  Future<bool> askNotebook(Notebook nb, String question, {Set<String>? only}) async {
    final text = question.trim();
    if (!consent || !cfg.ready || !notebooks.contains(nb) ||
        text.isEmpty || !_pending.add(nb)) {
      return false;
    }
    notifyListeners();
    try {
      final answer = await Coach(Ai(cfg)).ask(nb, text, only: only);
      if (!notebooks.contains(nb)) return false;
      nb.chat.addAll([Msg('user', text), answer]);
      try {
        await flush();
      } catch (_) {
        nb.chat.removeRange(nb.chat.length - 2, nb.chat.length);
        rethrow;
      }
      return true;
    } finally {
      _pending.remove(nb);
      notifyListeners();
    }
  }

  /// Debounced save so typing and drawing stay smooth.
  void changed() {
    notifyListeners();
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 500), flush);
  }

  Future<void> flush() {
    _t?.cancel();
    return _db.put('data:$userId', jsonEncode({
        'notebooks': notebooks.map((n) => n.toJson()).toList(),
        'evidence': evidence.take(500).map((e) => e.toJson()).toList(),
        'course': course.map((c) => c.toJson()).toList(),
        'goal': courseGoal,
      }));
  }

  Future<void> wipe() async {
    notebooks = []; evidence = []; course = []; courseGoal = '';
    await flush();
    notifyListeners();
  }

  // ── Mastery: from what was proved, never from time spent ──
  double points(String concept) {
    final c = concept.toLowerCase();
    var s = 0.0;
    final pages = <String>{};
    for (final e in evidence) {
      if (e.concept.toLowerCase() != c) continue;
      switch (e.kind) {
        case 'retest_pass': s += 2;
        case 'fixed': s += 1;
        case 'retest_fail': s += .3;
        case 'slip': s += .2;
        case 'page': if (pages.add(e.text) && pages.length <= 4) s += .5;
      }
    }
    return s;
  }

  int level(String concept) {
    final p = points(concept);
    if (p <= 0) return 0;
    return p >= 6 ? 4 : p >= 3.5 ? 3 : p >= 1.5 ? 2 : 1;
  }

  List<String> get concepts {
    final seen = [...conceptPath];
    for (final e in evidence) { if (!seen.any((s) => s.toLowerCase() == e.concept.toLowerCase())) seen.add(e.concept); }
    for (final n in notebooks) { if (n.concept.isNotEmpty && !seen.any((s) => s.toLowerCase() == n.concept.toLowerCase())) seen.add(n.concept); }
    return seen;
  }

  Map<String, int> get patterns {
    final m = <String, int>{};
    for (final n in notebooks) {
      for (final p in n.pages) { for (final f in p.flags) { if (f.pattern.isNotEmpty && f.status != 'dismissed' && f.status != 'disputed') m[f.pattern] = (m[f.pattern] ?? 0) + 1; } }
    }
    return m;
  }
}
