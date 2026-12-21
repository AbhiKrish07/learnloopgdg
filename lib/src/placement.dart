import 'package:flutter/material.dart';
import 'calibration.dart';
import 'ontology.dart';
import 'store.dart';
import 'theme.dart';

/// A short adaptive quiz: each question is picked to match the rating so far, every wrong answer names the specific mistake it shows,
/// and the result goes straight into Growth as evidence.
class PlacementQuiz extends StatefulWidget {
  const PlacementQuiz(this.s, {super.key});
  final Store s;
  @override
  State<PlacementQuiz> createState() => _PlacementQuizState();
}

class _PlacementQuizState extends State<PlacementQuiz> {
  static const maxQuestions = 6;
  final pool = [for (final c in Ontology.instance.concepts) ...c.items];
  final seen = <String>{};
  var rating = Rating(1000, 350);
  CalibrationItem? item;
  int? picked;
  String? lastWrong;
  var right = 0, asked = 0;
  final found = <String>[];

  @override
  void initState() {
    super.initState();
    item = selectNextItem(rating.rating, seen, pool);
  }

  void _answer(int i) {
    final it = item!;
    if (picked != null) return;
    final o = it.options[i];
    final mis = o.maps.isEmpty ? null : Ontology.instance.byName(it.concept)?.misconceptions.where((m) => m.label == o.maps).firstOrNull;
    setState(() {
      picked = i;
      asked++;
      seen.add(it.id);
      rating = updateRating(rating.rating, it.elo, o.correct, rd: rating.rd);
      if (o.correct) {
        right++;
        lastWrong = null;
        widget.s.log('calib_right', it.concept, it.id);
      } else {
        lastWrong = o.maps;
        if (mis != null) found.add('${it.concept}: ${mis.nice}');
        widget.s.log('calib_wrong', it.concept, mis?.nice ?? it.id);
      }
    });
  }

  void _next() {
    setState(() {
      picked = null;
      item = asked >= maxQuestions ? null : selectNextItem(rating.rating, seen, pool, lastWrongMisconception: lastWrong);
    });
  }

  @override
  Widget build(BuildContext context) {
    final it = item;
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(backgroundColor: C.bg, elevation: 0, foregroundColor: C.ink, title: const Text('Placement quiz')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Centered(
          max: 680,
          child: it == null ? _done() : _question(it),
        ),
      ),
    );
  }

  Widget _question(CalibrationItem it) {
    final answered = picked != null;
    final o = answered ? it.options[picked!] : null;
    final mis = o == null || o.correct || o.maps.isEmpty ? null : Ontology.instance.byName(it.concept)?.misconceptions.where((m) => m.label == o.maps).firstOrNull;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Question ${asked + (answered ? 0 : 1)} of $maxQuestions  ·  ${it.concept}', style: const TextStyle(color: C.mute)),
      const SizedBox(height: 10),
      Text(it.stem, style: serif(26)),
      const SizedBox(height: 18),
      for (var i = 0; i < it.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: NbCard(
            shadow: false,
            padding: const EdgeInsets.all(14),
            color: !answered ? C.panel : it.options[i].correct ? C.green : i == picked ? C.slip : C.panel,
            onTap: answered ? null : () => _answer(i),
            child: Text(it.options[i].text, style: const TextStyle(fontSize: 16)),
          ),
        ),
      if (answered) ...[
        const SizedBox(height: 6),
        if (o!.correct)
          const Text('Right.', style: TextStyle(fontWeight: FontWeight.w800))
        else if (mis != null)
          Text('This usually means: ${mis.nice}. ${mis.hint}', style: const TextStyle(height: 1.45))
        else
          const Text('Not quite.'),
        const SizedBox(height: 14),
        NbBtn(asked >= maxQuestions ? 'See result' : 'Next', onTap: _next),
      ],
    ]);
  }

  Widget _done() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$right of $asked right', style: h1(38)),
        const SizedBox(height: 10),
        Text(found.isEmpty ? 'No specific mistakes showed up. Nice.' : 'Mistakes to work on:', style: const TextStyle(height: 1.5)),
        const SizedBox(height: 8),
        for (final f in found.toSet()) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('•  $f')),
        const SizedBox(height: 18),
        const Text('This is now in your Growth, with a next step for each topic.', style: TextStyle(color: C.mute)),
        const SizedBox(height: 14),
        NbBtn('Back to Growth', onTap: () => Navigator.pop(context)),
      ]);
}
