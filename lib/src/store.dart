import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_ce/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'progress.dart';
import 'trash.dart';
import 'policy.dart';
import 'ontology.dart';
import 'mastery.dart';
import 'cloud.dart';
import 'services.dart' show Ai;

/// The seeded concept path, in learning order.
const conceptPath = ['Functions', 'Derivatives', 'Composition', 'Chain rule', 'Computational graphs', 'Backpropagation', 'Gradient descent'];
const levelNames = ['NEXT', 'EXPOSED', 'FAMILIAR', 'UNDERSTOOD', 'APPLIED'];

class Store extends ChangeNotifier {
  /// Folder names. A notebook belongs to one folder by name; empty folders are kept here.
  List<String> folders = [];

  Store(this._p, this._db, this.userId, {this.cloud = false}) {
    cfg = AiConfig(key: _p.getString('key')); // a key typed in Settings wins; otherwise GROQ_API_KEY from the build
    nudge = _p.getInt('nudge') ?? 1;
    dailyCap = _p.getInt('dailyCap') ?? 150;
    Ai.allowed = () => callsToday < dailyCap;
    Ai.localUrl = _p.getString('localUrl') ?? '';
    Ai.localModel = _p.getString('localModel') ?? '';
    AiConfig.localReady = () => Ai.hasLocal;
    Ai.onCall = _countCall;
    palm = _p.getBool('palm') ?? false;
    consent = _p.getBool('consent') ?? false;
    reports = _p.getBool('reports') ?? true; // beta: crash reports are on unless the person turns them off in Settings
    for (final a in agentNames) { agents[a] = _p.getBool('agent_$a') ?? a != 'Recall'; }
    try { _apply(jsonDecode(_db.get('data:$userId') ?? '{}') as Map); } catch (_) {}
  }

  void _apply(Map d) {
    notebooks = [for (final n in (d['notebooks'] as List? ?? [])) Notebook.fromJson(n)];
    folders = [for (final f in (d['folders'] as List? ?? [])) '$f'];
    evidence = [for (final e in (d['evidence'] as List? ?? [])) Evidence.fromJson(e)];
    course = [for (final c in (d['course'] as List? ?? [])) CourseItem.fromJson(c)];
    courseGoal = d['goal'] ?? '';
    trash = keepRecent([for (final t in (d['trash'] as List? ?? [])) TrashItem.fromJson(t)]);
    srs = d['srs'] is Map ? Srs.fromJson(d['srs'] as Map) : Srs();
  }

  final SharedPreferences _p;
  SharedPreferences get prefs => _p;
  final Box<String> _db; // notebooks, evidence and course live here, one record per account
  final String userId;
  final bool cloud; // signed in to the online account: notebooks sync and AI goes through the server
  String syncStatus = '';
  bool saving = false; // true between an edit and the write finishing
  Timer? _push;
  static const agentNames = ['Spotter', 'Coach', 'Visualizer', 'Wonder', 'Recall', 'Sources'];
  late AiConfig cfg;
  late int nudge; // 0 quiet, 1 normal, 2 eager
  late int dailyCap; // AI requests allowed per day, to keep usage and cost predictable
  late bool palm, consent, reports;
  final Map<String, bool> agents = {};
  List<Notebook> notebooks = [];
  List<Evidence> evidence = [];
  List<CourseItem> course = [];
  String courseGoal = '';
  Srs srs = Srs();
  List<TrashItem> trash = [];
  Timer? _t;

  Future<void> saveKey(String k) async {
    await _p.setString('key', k.trim());
    cfg = AiConfig(key: k.trim().isEmpty ? null : k.trim());
    notifyListeners();
  }

  bool get onboarded => _p.getBool('onboarded:$userId') ?? false;
  bool get seenSetup => _p.getBool('seenSetup') ?? false;
  Future<void> markSetupSeen() => _p.setBool('seenSetup', true);
  /// How long after the last edit the Spotter waits. Longer than a typing pause on purpose.
  Duration get pause => Duration(milliseconds: const [12000, 6000, 3000][nudge]);
  /// Minimum gap between automatic checks, whatever the pause.
  static const minAutoGap = Duration(seconds: 25);
  static const maxAutoPerPage = 8;

  bool get underCap => callsToday < dailyCap;
  String get _today => DateTime.now().toIso8601String().substring(0, 10);
  int get callsToday => _p.getString('usageDay') == _today ? (_p.getInt('usageCalls') ?? 0) : 0;
  void _countCall() {
    final n = callsToday + 1;
    _p.setString('usageDay', _today);
    _p.setInt('usageCalls', n);
    notifyListeners();
  }
  Future<void> setCap(int v) async { dailyCap = v; await _p.setInt('dailyCap', v); notifyListeners(); }

  Future<void> setLocalModel(String url, String model) async {
    await _p.setString('localUrl', url.trim());
    await _p.setString('localModel', model.trim());
    Ai.localUrl = url.trim();
    Ai.localModel = model.trim();
    notifyListeners();
  }

  Future<void> setPref(String k, Object v) async {
    if (k == 'nudge') { nudge = v as int; await _p.setInt(k, v); }
    if (k == 'palm') { palm = v as bool; await _p.setBool(k, v); }
    if (k == 'onboarded') { await _p.setBool('onboarded:$userId', v as bool); }
    if (k == 'reports') { reports = v as bool; await _p.setBool(k, v); }
    if (k == 'consent') { consent = v as bool; await _p.setBool(k, v); }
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

  /// A sample course whose first levels are already written, so the path can be played without a key.
  void loadDemoCourse() {
    List<Map<String, dynamic>> mcq(List<List<Object>> r) => [for (final e in r) {'type': 'mcq', 'q': e[0], 'options': e[1], 'answer': e[2], 'why': e[3]}];
    courseGoal = 'Calculus basics';
    course = [
      CourseItem('What a derivative measures', 'Unit 1 · Rates of change', summary: 'Slope at a point',
          concept: 'A derivative tells you how fast a quantity is changing at one exact moment. If a car\'s position is f(t), its derivative f\'(t) is its speed. Graphically, the derivative is the slope of the line that just touches the curve at that point. For f(x) = x squared, the slope at x = 3 is 6, so the curve is rising six units for every one unit you move right.',
          questions: [
            ...mcq([
              ['The derivative of a position function gives…', ['Acceleration only', 'Speed (rate of change)', 'Total distance', 'The area under the curve'], 1, 'The derivative is the instantaneous rate of change; for position it is speed.'],
              ['Graphically, f\'(a) is the…', ['Height of the curve at a', 'Area up to a', 'Slope of the tangent at a', 'Length of the curve'], 2, 'The tangent line just touches the curve; its slope is the derivative.'],
              ['If the derivative is negative at a point, the function is…', ['Increasing', 'Decreasing', 'Constant', 'Undefined'], 1, 'A negative slope means the curve is going down.'],
            ]),
            {'type': 'fill', 'q': 'For f(x) = x squared, what is the slope at x = 3?', 'answers': ['6'], 'why': 'f\'(x) = 2x, so f\'(3) = 6.'},
          ], ),
      CourseItem('The power rule', 'Unit 1 · Rates of change', summary: 'Differentiate x to the n',
          concept: 'The power rule says the derivative of x to the n is n times x to the (n minus 1). Bring the exponent down in front, then reduce the exponent by one. So the derivative of x cubed is 3 x squared, and the derivative of x to the 5 is 5 x to the 4. A constant multiplier just comes along: the derivative of 4 x squared is 8 x.',
          questions: [
            ...mcq([
              ['d/dx of x^3 is…', ['x^2', '3x^2', '3x^3', 'x^4 / 4'], 1, 'Bring down 3, lower the exponent to 2.'],
              ['d/dx of 4x^2 is…', ['4x', '8x', '2x', '8x^2'], 1, '4 times 2x equals 8x.'],
              ['d/dx of x^5 is…', ['5x^4', '4x^5', 'x^4', '5x^5'], 0, 'n x^(n-1) with n = 5.'],
            ]),
            {'type': 'fill', 'q': 'What is the derivative of x^4 at x = 1? (a number)', 'answers': ['4'], 'why': '4x^3 at x = 1 is 4.'},
          ]),
      CourseItem('Why the chain rule exists', 'Unit 2 · Compositions', summary: 'Derivatives of nested functions'),
      CourseItem('Using the chain rule', 'Unit 2 · Compositions', summary: 'Outer times inner'),
      CourseItem('Chain rule and backpropagation', 'Unit 2 · Compositions', summary: 'Gradients through a graph'),
    ];
    changed();
  }

  /// Deleting moves a notebook to the trash for 30 days. Nothing is lost until it is deleted from the trash too.
  void remove(Notebook n) {
    if (!notebooks.remove(n)) return;
    trash.insert(0, TrashItem(n));
    changed();
  }

  void restore(TrashItem t) {
    if (!trash.remove(t)) return;
    notebooks.insert(0, t.nb);
    changed();
  }

  /// Gone for good. Recordings and share code go with it.
  void deleteForever(TrashItem t) {
    if (trash.remove(t)) changed();
  }

  void emptyTrash() { trash.clear(); changed(); }

  void log(String kind, String concept, String text) {
    evidence.insert(0, Evidence(kind, concept.isEmpty ? 'General' : concept, text));
    changed();
  }

  /// Debounced save so typing and drawing stay smooth.
  void changed() {
    saving = true;
    notifyListeners();
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 500), flush);
  }

  Map<String, dynamic> _snapshot() => {
        'notebooks': notebooks.map((n) => n.toJson()).toList(),
        'folders': folders,
        'evidence': evidence.take(500).map((e) => e.toJson()).toList(),
        'course': course.map((c) => c.toJson()).toList(),
        'goal': courseGoal,
        'srs': srs.toJson(),
        'trash': trash.map((t) => t.toJson()).toList(),
      };

  Future<void> flush() async {
    await _db.put('data:$userId', jsonEncode(_snapshot()));
    await _p.setInt('localAt:$userId', DateTime.now().millisecondsSinceEpoch);
    saving = false;
    notifyListeners();
    if (cloud) {
      _push?.cancel();
      _push = Timer(const Duration(seconds: 3), _pushNow);
    }
  }

  Future<void> _pushNow() async {
    try {
      await CloudSync.push(_snapshot(), DateTime.fromMillisecondsSinceEpoch(_p.getInt('localAt:$userId') ?? DateTime.now().millisecondsSinceEpoch));
      syncStatus = 'Synced ${DateTime.now().toIso8601String().substring(11, 16)}';
    } catch (_) {
      syncStatus = 'Offline. Will sync when you are back online.';
    }
    notifyListeners();
  }

  /// Newest side wins: pull the account's copy, and push ours if it is newer.
  Future<void> sync() async {
    if (!cloud) return;
    try {
      final remote = await CloudSync.pull();
      final localAt = DateTime.fromMillisecondsSinceEpoch(_p.getInt('localAt:$userId') ?? 0);
      if (remote == null) { await _pushNow(); return; }
      if (remote.at.isAfter(localAt)) {
        _apply(remote.data);
        await _db.put('data:$userId', jsonEncode(_snapshot()));
        await _p.setInt('localAt:$userId', remote.at.millisecondsSinceEpoch);
        syncStatus = 'Synced ${DateTime.now().toIso8601String().substring(11, 16)}';
        notifyListeners();
      } else if (localAt.isAfter(remote.at)) {
        await _pushNow();
      } else {
        syncStatus = 'Up to date';
        notifyListeners();
      }
    } catch (_) {
      syncStatus = 'Offline. Will sync when you are back online.';
      notifyListeners();
    }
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
    if (evidence.any((e) => e.concept.toLowerCase() == concept.toLowerCase() && e.kind.startsWith('calib_'))) return derived(concept).level;
    final p = points(concept);
    if (p <= 0) return 0;
    return p >= 6 ? 4 : p >= 3.5 ? 3 : p >= 1.5 ? 2 : 1;
  }

  /// Mastery of one concept worked out from its evidence with time fading (see mastery.dart).
  Derived derived(String concept) => deriveMastery([for (final e in evidence) if (e.concept.toLowerCase() == concept.toLowerCase()) e]);

  /// The one thing to do next on a concept, with the reason, from the fixed rules in policy.dart.
  NextStep nextFor(String concept) {
    final onto = Ontology.instance;
    final c = concept.toLowerCase();
    final mine = [for (final e in evidence) if (e.concept.toLowerCase() == c) e];
    final d = deriveMastery(mine);
    final prereq = {for (final p in onto.prerequisitesOf(concept)) p.name: derived(p.name)};
    final counts = <String, int>{};
    for (final e in mine) {
      if (e.kind != 'slip' || e.text.isEmpty) continue;
      final label = onto.matchMisconception(concept, e.text)?.nice ?? e.text;
      counts[label] = (counts[label] ?? 0) + 1;
    }
    final tests = [for (final e in mine.reversed) if (e.kind == 'retest_pass' || e.kind == 'retest_fail') e.kind == 'retest_pass' ? 'pass' : 'fail'];
    return nextStep(
      concept: concept,
      state: d,
      prerequisites: prereq,
      recurringSlips: [for (final e in counts.entries) if (e.value >= 3) e.key],
      recentOutcomes: tests,
      practicePasses: mine.where((e) => e.kind == 'retest_pass').length,
      dependents: [for (final x in onto.dependentsOf(concept)) x.name],
    );
  }

  int get xp => xpOf(evidence);
  int get streak => streakDays(evidence);
  /// The name printed on Story cards.
  String get profileName => _p.getString('profileName') ?? '';
  Future<void> setProfileName(String v) async { await _p.setString('profileName', v.trim()); notifyListeners(); }

  /// A flashcard answered in review: updates its schedule and counts as proof.
  void reviewCard(String key, String concept, bool knewIt) {
    srs.review(key, knewIt);
    if (knewIt) log('card_good', concept, key); else changed();
  }

  List<String> get concepts {
    final seen = [...conceptPath];
    for (final e in evidence) { if (!seen.any((s) => s.toLowerCase() == e.concept.toLowerCase())) seen.add(e.concept); }
    for (final n in notebooks) { if (n.concept.isNotEmpty && !seen.any((s) => s.toLowerCase() == n.concept.toLowerCase())) seen.add(n.concept); }
    return seen;
  }

  /// A short plain-text summary of what this student has shown on one concept: level, slips that keep coming back,
  /// and retest results. Empty when there is no history yet. Sent to the AI as context, never as an instruction.
  String learnerProfile(String concept) {
    final c = concept.trim().toLowerCase();
    if (c.isEmpty) return '';
    final seen = <String, int>{}, open = <String, int>{};
    var pass = 0, fail = 0, touched = false;
    for (final e in evidence) {
      if (e.concept.toLowerCase() != c) continue;
      touched = true;
      if (e.kind == 'retest_pass') pass++;
      if (e.kind == 'retest_fail') fail++;
    }
    for (final n in notebooks) {
      for (final p in n.pages) {
        for (final f in p.flags) {
          if (f.pattern.isEmpty || f.concept.toLowerCase() != c || f.status == 'dismissed' || f.status == 'disputed') continue;
          touched = true;
          seen[f.pattern] = (seen[f.pattern] ?? 0) + 1;
          if (f.status != 'fixed') open[f.pattern] = (open[f.pattern] ?? 0) + 1;
        }
      }
    }
    if (!touched) return '';
    final top = seen.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final b = StringBuffer('Level on "$concept": ${levelNames[level(concept)]}.');
    if (top.isNotEmpty) {
      b.write(' Slips seen before: ');
      b.write(top.take(3).map((e) => '"${e.key}" x${e.value}${(open[e.key] ?? 0) > 0 ? ' (not fixed yet)' : ' (fixed)'}').join('; '));
      b.write('.');
    }
    if (pass + fail > 0) b.write(' Retests: $pass passed, $fail failed.');
    return b.toString();
  }

  Map<String, int> get patterns {
    final m = <String, int>{};
    for (final n in notebooks) {
      for (final p in n.pages) { for (final f in p.flags) { if (f.pattern.isNotEmpty && f.status != 'dismissed' && f.status != 'disputed') m[f.pattern] = (m[f.pattern] ?? 0) + 1; } }
    }
    return m;
  }
}
