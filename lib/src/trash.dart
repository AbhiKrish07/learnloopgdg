import 'models.dart';

/// A deleted notebook, kept for 30 days so a slip of the finger is never the end of it.
class TrashItem {
  TrashItem(this.nb, [DateTime? at]) : at = at ?? DateTime.now();
  final Notebook nb;
  final DateTime at;
  Map<String, dynamic> toJson() => {'at': at.toIso8601String(), 'nb': nb.toJson()};
  factory TrashItem.fromJson(Map j) => TrashItem(Notebook.fromJson(j['nb'] as Map), DateTime.tryParse(j['at'] ?? ''));
}

const trashDays = 30;

/// Items still inside the 30 day window.
List<TrashItem> keepRecent(List<TrashItem> items, {DateTime? now}) {
  final cutoff = (now ?? DateTime.now()).subtract(const Duration(days: trashDays));
  return [for (final t in items) if (t.at.isAfter(cutoff)) t];
}

int daysLeft(TrashItem t, {DateTime? now}) => (trashDays - (now ?? DateTime.now()).difference(t.at).inDays).clamp(0, trashDays);
