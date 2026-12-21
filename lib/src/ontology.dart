import 'dart:convert';
import 'ontology_data.dart';

/// A way of getting a concept wrong that comes up again and again, with a question that exposes it and a hint that fixes it.
class Misconception {
  Misconception(this.label, this.wrong, this.probe, this.hint);
  final String label, wrong, probe, hint;
  /// "forgets-inner-derivative" reads as "Forgets inner derivative".
  String get nice => label.isEmpty ? label : '${label[0].toUpperCase()}${label.substring(1).replaceAll('-', ' ')}';
}

class CalibrationOption {
  CalibrationOption(this.text, this.correct, this.maps);
  final String text, maps; // maps: the misconception this wrong answer shows, or empty
  final bool correct;
}

/// A placement-quiz question. Every wrong option is a specific misconception, so a wrong answer says what to fix, not just that it was wrong.
class CalibrationItem {
  CalibrationItem(this.id, this.concept, this.difficulty, this.stem, this.options);
  final String id, concept, stem; // concept: the Wrenote concept name
  final double difficulty; // 0 easy to 1 hard
  final List<CalibrationOption> options;
  /// Position on the same scale as a learner's rating.
  double get elo => 800 + difficulty * 800;
}

class OntologyConcept {
  OntologyConcept(this.slug, this.name, this.title, this.summary, this.difficulty, this.prerequisites, this.misconceptions, this.items);
  final String slug, name, title, summary; // name: how Wrenote calls it; title: the longer formal title
  final double difficulty;
  final List<String> prerequisites; // slugs
  final List<Misconception> misconceptions;
  final List<CalibrationItem> items;
}

/// The hand-built concept map: what depends on what, and what students typically get wrong.
class Ontology {
  Ontology._(this.subject, this.concepts);
  final String subject;
  final List<OntologyConcept> concepts;

  /// Concept names in teaching order. Kept in step with `conceptPath` in the store.
  static const names = ['Functions', 'Derivatives', 'Composition', 'Chain rule', 'Computational graphs', 'Backpropagation', 'Gradient descent'];

  static final Ontology instance = Ontology.parse(ontologyJson);

  factory Ontology.parse(String json) {
    final d = jsonDecode(json) as Map;
    final raw = d['concepts'] as List;
    final out = <OntologyConcept>[];
    for (var i = 0; i < raw.length; i++) {
      final c = raw[i] as Map;
      final name = i < names.length ? names[i] : '${c['title']}';
      final items = <CalibrationItem>[];
      var k = 0;
      for (final it in (c['items'] as List)) {
        items.add(CalibrationItem('${c['slug']}-${k++}', name, (it['difficulty'] as num).toDouble(), '${it['stem']}', [
          for (final o in (it['options'] as List)) CalibrationOption('${o['text']}', o['correct'] == true, '${o['maps']}'),
        ]));
      }
      out.add(OntologyConcept('${c['slug']}', name, '${c['title']}', '${c['summary']}', (c['difficulty'] as num).toDouble(), [for (final p in (c['prerequisites'] as List)) '$p'],
          [for (final m in (c['misconceptions'] as List)) Misconception('${m['label']}', '${m['wrong']}', '${m['probe']}', '${m['hint']}')], items));
    }
    return Ontology._('${d['subject']}', out);
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  OntologyConcept? byName(String name) {
    final n = _norm(name);
    if (n.isEmpty) return null;
    for (final c in concepts) {
      if (_norm(c.name) == n || _norm(c.title) == n || c.slug.replaceAll('-', ' ') == n) return c;
    }
    return null;
  }

  OntologyConcept? bySlug(String slug) {
    for (final c in concepts) { if (c.slug == slug) return c; }
    return null;
  }

  /// What must come first, by Wrenote concept name.
  List<OntologyConcept> prerequisitesOf(String name) {
    final c = byName(name);
    if (c == null) return [];
    return [for (final p in c.prerequisites) if (bySlug(p) != null) bySlug(p)!];
  }

  /// What this concept leads to.
  List<OntologyConcept> dependentsOf(String name) {
    final c = byName(name);
    if (c == null) return [];
    return [for (final d in concepts) if (d.prerequisites.contains(c.slug)) d];
  }

  static Set<String> _tokens(String s) => {
        for (final t in _norm(s).split(' ')) if (t.length > 1) (t.length > 3 && t.endsWith('s') ? t.substring(0, t.length - 1) : t),
      };

  /// Maps a slip label the Coach wrote ("Forgets inner derivative") to a known misconception of that concept, if it clearly is one.
  Misconception? matchMisconception(String concept, String pattern) {
    final c = byName(concept);
    final p = _tokens(pattern);
    if (c == null || p.isEmpty) return null;
    Misconception? best;
    var bestScore = 0.0;
    for (final m in c.misconceptions) {
      final l = _tokens(m.label.replaceAll('-', ' '));
      final inter = l.intersection(p).length;
      final union = l.union(p).length;
      final score = union == 0 ? 0.0 : inter / union;
      if (score > bestScore) { best = m; bestScore = score; }
    }
    return bestScore >= .6 ? best : null;
  }

  /// A short block for the Coach prompt: the known slips of this concept, so it reuses these labels instead of inventing new ones.
  String knownSlips(String concept) {
    final c = byName(concept);
    if (c == null || c.misconceptions.isEmpty) return '';
    return [for (final m in c.misconceptions) '- "${m.nice}": the student believes ${m.wrong}. Fix: ${m.hint}'].join('\n');
  }
}
