import 'models.dart';

/// Points for each kind of proof. Time spent earns nothing.
const xpPerKind = {'retest_pass': 20, 'fixed': 15, 'calib_right': 8, 'quiz': 10, 'card_good': 3, 'page': 5, 'slip': 2, 'retest_fail': 4, 'calib_wrong': 2};

int xpOf(Iterable<Evidence> rows) {
  var pages = <String>{};
  var total = 0;
  for (final e in rows) {
    if (e.kind == 'page') { if (!pages.add(e.text)) continue; }
    total += xpPerKind[e.kind] ?? 0;
  }
  return total;
}

/// 1 level per 100 points.
int xpLevel(int xp) => xp ~/ 100 + 1;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Consecutive days, ending today or yesterday, on which the learner proved something (any evidence).
int streakDays(Iterable<Evidence> rows, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  final days = {for (final e in rows) _day(e.at)};
  var d = days.contains(today) ? today : today.subtract(const Duration(days: 1));
  var n = 0;
  while (days.contains(d)) { n++; d = d.subtract(const Duration(days: 1)); }
  return n;
}

/// Spaced repetition by boxes: right moves a card up a box and waits longer, wrong sends it back to box 0 for tomorrow's review today.
const srsGaps = [0, 1, 3, 7, 16, 35]; // days to wait in box 0..5

class SrsCard {
  SrsCard(this.box, this.due);
  int box;
  DateTime due;
  Map<String, dynamic> toJson() => {'b': box, 'd': due.toIso8601String()};
  factory SrsCard.fromJson(Map j) => SrsCard(j['b'] ?? 0, DateTime.tryParse(j['d'] ?? '') ?? DateTime.now());
}

class Srs {
  Srs([Map<String, SrsCard>? cards]) : cards = cards ?? {};
  final Map<String, SrsCard> cards;

  /// A card never reviewed is due now.
  bool isDue(String key, {DateTime? now}) {
    final c = cards[key];
    return c == null || !c.due.isAfter(now ?? DateTime.now());
  }

  void review(String key, bool knewIt, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final c = cards.putIfAbsent(key, () => SrsCard(0, t));
    c.box = knewIt ? (c.box + 1).clamp(0, srsGaps.length - 1) : 0;
    c.due = _day(t).add(Duration(days: srsGaps[c.box]));
  }

  int dueCount(Iterable<String> keys, {DateTime? now}) => keys.where((k) => isDue(k, now: now)).length;

  Map<String, dynamic> toJson() => {for (final e in cards.entries) e.key: e.value.toJson()};
  factory Srs.fromJson(Map j) => Srs({for (final e in j.entries) '${e.key}': SrsCard.fromJson(e.value as Map)});
}
