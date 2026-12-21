import 'dart:math' as m;
import 'ontology.dart';

class Rating {
  Rating(this.rating, this.rd);
  final double rating, rd; // rd: how unsure the rating still is; it shrinks as answers come in
}

/// Chess-style rating update: beating a hard question moves you up a lot, missing an easy one moves you down a lot.
Rating updateRating(double rating, double itemElo, bool correct, {double rd = 350}) {
  final k = (rd * .15).clamp(24.0, 64.0);
  final expected = 1 / (1 + m.pow(10, (itemElo - rating) / 400));
  final next = rating + k * ((correct ? 1 : 0) - expected);
  return Rating(double.parse(next.toStringAsFixed(1)), double.parse(m.max(100.0, rd * .85).toStringAsFixed(1)));
}

/// The next unseen question closest to the learner's rating. After a wrong answer that showed a misconception,
/// questions that probe the same misconception come first.
CalibrationItem? selectNextItem(double rating, Set<String> seen, List<CalibrationItem> pool, {String? lastWrongMisconception}) {
  var left = [for (final i in pool) if (!seen.contains(i.id)) i];
  if (left.isEmpty) return null;
  if (lastWrongMisconception != null && lastWrongMisconception.isNotEmpty) {
    final probing = [for (final i in left) if (i.options.any((o) => o.maps == lastWrongMisconception)) i];
    if (probing.isNotEmpty) left = probing;
  }
  left.sort((a, b) => (a.elo - rating).abs().compareTo((b.elo - rating).abs()));
  return left.first;
}
