import 'mastery.dart';

/// One recommended next step, with the reason in plain words.
class NextStep {
  NextStep(this.type, this.concept, this.format, this.code, this.text);
  final String type; // go_back, re_teach, practice, advance, continue
  final String concept, format, code, text;
}

/// What to do next on a concept, by fixed rules in priority order, so the advice is predictable and can be explained:
/// 1 a prerequisite is still shaky, 2 the same slip keeps coming back, 3 two retests in a row failed,
/// 4 understood but never practised, 5 understood and practised, 6 otherwise carry on.
NextStep nextStep({
  required String concept,
  required Derived state,
  required Map<String, Derived> prerequisites, // by concept name
  required List<String> recurringSlips,
  required List<String> recentOutcomes, // newest last: 'pass' or 'fail'
  required int practicePasses,
  required List<String> dependents,
}) {
  for (final e in prerequisites.entries) {
    if (e.value.level <= 1) {
      return NextStep('go_back', e.key, 'worked_example', 'PREREQUISITE_GAP', 'Go back to ${e.key} first: it is still ${e.value.level == 0 ? 'untouched' : 'just started'}, and $concept builds on it.');
    }
  }
  if (recurringSlips.isNotEmpty) {
    return NextStep('re_teach', concept, 'visual', 'RECURRING_MISCONCEPTION', 'Look at $concept a different way: "${recurringSlips.first}" has come up three or more times.');
  }
  if (recentOutcomes.length >= 2 && recentOutcomes.sublist(recentOutcomes.length - 2).every((o) => o == 'fail')) {
    return NextStep('re_teach', concept, 'worked_example', 'CONSECUTIVE_FAILURES', 'Re-read $concept with a worked example: your last two retests missed key steps.');
  }
  if (state.level >= 3 && practicePasses == 0) {
    return NextStep('practice', concept, 'flashcards', 'TRANSFER_PRACTICE_NEEDED', 'Lock in $concept with a fresh practice question.');
  }
  if (state.level >= 3 && practicePasses >= 1) {
    final next = dependents.isEmpty ? concept : dependents.first;
    return NextStep('advance', next, 'prose', 'ADVANCE', dependents.isEmpty ? '$concept is solid. Try a new topic.' : '$concept is solid. Move on to $next.');
  }
  return NextStep('continue', concept, 'prose', 'CONTINUE', 'Keep working on $concept: write about it and try a retest.');
}
