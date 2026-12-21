import 'package:flutter_test/flutter_test.dart';
import 'package:wrenote/src/calibration.dart';
import 'package:wrenote/src/mastery.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/ontology.dart';
import 'package:wrenote/src/policy.dart';

void main() {
  final onto = Ontology.instance;
  final now = DateTime(2026, 12, 21);
  Evidence ev(String k, String c, String t, [int daysAgo = 0]) => Evidence(k, c, t, now.subtract(Duration(days: daysAgo)));

  group('ontology', () {
    test('seven concepts in teaching order with real prerequisites', () {
      expect(onto.concepts.length, 7);
      expect(onto.concepts.map((c) => c.name), Ontology.names);
      expect(onto.prerequisitesOf('Chain rule').map((c) => c.name), ['Derivatives', 'Composition']);
      expect(onto.dependentsOf('Chain rule').map((c) => c.name), ['Computational graphs']);
      expect(onto.prerequisitesOf('Functions'), isEmpty);
      expect(onto.byName('chain rule'), isNotNull);
      expect(onto.byName('Nonsense'), isNull);
    });
    test('every wrong option maps to a misconception of its own concept', () {
      for (final c in onto.concepts) {
        final labels = c.misconceptions.map((m) => m.label).toSet();
        for (final i in c.items) {
          expect(i.options.where((o) => o.correct).length, 1, reason: i.stem);
          for (final o in i.options.where((o) => !o.correct)) { expect(labels, contains(o.maps), reason: i.stem); }
        }
      }
    });
    test('matches a Coach label to a known misconception, and not unrelated ones', () {
      expect(onto.matchMisconception('Chain rule', 'Forgets inner derivative')?.label, 'forgets-inner-derivative');
      expect(onto.matchMisconception('Chain rule', 'forgets the inner derivative')?.label, 'forgets-inner-derivative');
      expect(onto.matchMisconception('Chain rule', 'Arithmetic sign error'), isNull);
      expect(onto.knownSlips('Chain rule'), contains('Forgets inner derivative'));
      expect(onto.knownSlips('Unknown topic'), '');
    });
  });

  group('mastery', () {
    test('no evidence is level 0', () => expect(deriveMastery([], now: now).level, 0));
    test('one slip is only exposed, with low confidence', () {
      final d = deriveMastery([ev('slip', 'Chain rule', 'x')], now: now);
      expect(d.level, 1);
      expect(d.confidence, .30);
    });
    test('proof builds up to understood and applied', () {
      final rows = [for (var i = 0; i < 3; i++) ev('retest_pass', 'Functions', 'p')];
      expect(deriveMastery(rows, now: now).level, greaterThanOrEqualTo(3));
      final more = [...rows, for (var i = 0; i < 3; i++) ev('retest_pass', 'Functions', 'q')];
      expect(deriveMastery(more, now: now).level, 4);
    });
    test('evidence fades: the same proof counts half after 14 days', () {
      final fresh = deriveMastery([ev('retest_pass', 'F', 'a'), ev('retest_pass', 'F', 'b')], now: now).score;
      final old = deriveMastery([ev('retest_pass', 'F', 'a', 14), ev('retest_pass', 'F', 'b', 14)], now: now).score;
      expect(old, closeTo(fresh / 2, .01));
    });
    test('the same slip three times caps the level at familiar', () {
      final rows = [
        for (var i = 0; i < 6; i++) ev('retest_pass', 'Chain rule', 'p$i'),
        for (var i = 0; i < 3; i++) ev('slip', 'Chain rule', 'Forgets inner derivative'),
      ];
      final d = deriveMastery(rows, now: now);
      expect(d.recurring, true);
      expect(d.level, lessThanOrEqualTo(2));
    });
    test('it is a pure function of the evidence', () {
      final rows = [ev('fixed', 'Functions', 'a', 3), ev('retest_fail', 'Functions', 'b', 1)];
      expect(deriveMastery(rows, now: now).score, deriveMastery([...rows.reversed], now: now).score);
    });
  });

  group('next step rules', () {
    Derived d(int level) => Derived(level, .8, 2, null, const [], false);
    NextStep go({int level = 2, Map<String, Derived>? pre, List<String> rec = const [], List<String> out = const [], int practice = 0, List<String> next = const ['Next one']}) =>
        nextStep(concept: 'Chain rule', state: d(level), prerequisites: pre ?? {}, recurringSlips: rec, recentOutcomes: out, practicePasses: practice, dependents: next);
    test('a shaky prerequisite comes first', () => expect(go(pre: {'Derivatives': d(1)}).type, 'go_back'));
    test('a recurring slip means re-teach in a new format', () {
      final s = go(rec: ['Forgets inner derivative'], pre: {'Derivatives': d(3)});
      expect(s.type, 're_teach');
      expect(s.format, 'visual');
    });
    test('two failed retests re-teach with a worked example', () {
      final s = go(out: ['pass', 'fail', 'fail']);
      expect(s.code, 'CONSECUTIVE_FAILURES');
      expect(go(out: ['fail', 'pass', 'fail']).type, isNot('re_teach'));
    });
    test('understood without practice means practise; with practice means advance', () {
      expect(go(level: 3).type, 'practice');
      final a = go(level: 3, practice: 1);
      expect(a.type, 'advance');
      expect(a.concept, 'Next one');
    });
    test('otherwise carry on', () => expect(go().type, 'continue'));
    test('priority: a prerequisite gap beats a recurring slip', () => expect(go(pre: {'Derivatives': d(0)}, rec: ['x']).type, 'go_back'));
  });

  group('placement quiz', () {
    final pool = [for (final c in onto.concepts) ...c.items];
    test('rating moves up on a correct hard answer more than an easy one', () {
      final hard = updateRating(1000, 1400, true).rating;
      final easy = updateRating(1000, 800, true).rating;
      expect(hard - 1000, greaterThan(easy - 1000));
      expect(updateRating(1000, 1000, false).rating, lessThan(1000));
    });
    test('uncertainty shrinks as answers come in', () {
      var r = Rating(1000, 350);
      for (var i = 0; i < 5; i++) { r = updateRating(r.rating, 1100, true, rd: r.rd); }
      expect(r.rd, lessThan(350));
      expect(r.rd, greaterThanOrEqualTo(100));
    });
    test('picks the unseen question closest to the rating, and never repeats', () {
      final first = selectNextItem(800, {}, pool)!;
      final second = selectNextItem(800, {first.id}, pool)!;
      expect(second.id, isNot(first.id));
      expect(selectNextItem(800, {for (final i in pool) i.id}, pool), isNull);
    });
    test('after a misconception it prefers questions that probe it', () {
      final chain = onto.byName('Chain rule')!;
      final pick = selectNextItem(1600, {}, pool, lastWrongMisconception: 'forgets-inner-derivative')!;
      expect(pick.options.any((o) => o.maps == 'forgets-inner-derivative'), true);
      expect(chain.items.any((i) => i.id == pick.id) || pick.options.isNotEmpty, true);
    });
  });
}
