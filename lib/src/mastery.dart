import 'dart:math' as m;
import 'models.dart';
import 'ontology.dart';

/// What the evidence says about one concept right now. [level] is 0 to 4: NEXT, EXPOSED, FAMILIAR, UNDERSTOOD, APPLIED.
class Derived {
  Derived(this.level, this.confidence, this.score, this.lastAt, this.misconceptions, this.recurring);
  final int level;
  final double confidence, score; // confidence 0 to 1
  final DateTime? lastAt;
  final List<String> misconceptions; // labels seen at least once
  final bool recurring; // one slip seen three or more times: the level is capped at FAMILIAR
}

/// Evidence this old counts half as much as fresh evidence.
const halfLifeDays = 14;

/// Works out mastery of one concept from its evidence alone: proof counts, slips cost, old evidence fades, and a confidence figure
/// rises with how much there is and falls when it disagrees with itself. Pure: the same evidence and clock always give the same answer.
Derived deriveMastery(List<Evidence> rows, {DateTime? now, Ontology? ontology}) {
  final at = now ?? DateTime.now();
  final onto = ontology ?? Ontology.instance;
  if (rows.isEmpty) return Derived(0, 0, 0, null, const [], false);
  final sorted = [...rows]..sort((a, b) => a.at.compareTo(b.at));
  final lambda = m.ln2 / (halfLifeDays * 86400);
  final scores = <double>[];
  final counts = <String, int>{};
  final pages = <String>{};
  for (final e in sorted) {
    var v = 0.0;
    String? slip;
    switch (e.kind) {
      case 'retest_pass': v = .60;
      case 'retest_fail': v = -.40;
      case 'fixed': v = .50;
      case 'calib_right': v = .35;
      case 'calib_wrong': v = -.30; slip = e.text;
      case 'slip': v = -.50; slip = e.text;
      case 'page': if (pages.add(e.text) && pages.length <= 4) v = .15;
    }
    if (slip != null && slip.isNotEmpty) {
      final label = onto.matchMisconception(e.concept, slip)?.label ?? slip.toLowerCase().trim();
      counts[label] = (counts[label] ?? 0) + 1;
    }
    final secs = at.difference(e.at).inSeconds.clamp(0, 1 << 40).toDouble();
    scores.add(v * m.exp(-lambda * secs));
  }
  final total = scores.fold<double>(0, (a, b) => a + b);
  final n = scores.length;
  double confidence;
  if (n == 1) {
    confidence = .30;
  } else {
    final mean = total / n;
    final variance = scores.fold<double>(0, (a, s) => a + (s - mean) * (s - mean)) / (n - 1);
    final scale = 1 - m.exp(-.4 * n);
    final penalty = (variance * .3).clamp(0.0, .4);
    confidence = (scale * .85 - penalty + .10).clamp(.05, .98);
  }
  final recurring = counts.values.any((c) => c >= 3);
  var level = total >= 2.2 && confidence >= .75 ? 4 : total >= 1.2 && confidence >= .50 ? 3 : total >= .4 ? 2 : 1;
  if (recurring && level >= 3) level = 2;
  return Derived(level, double.parse(confidence.toStringAsFixed(3)), double.parse(total.toStringAsFixed(3)), sorted.last.at, counts.keys.toList(), recurring);
}
