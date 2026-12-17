import 'dart:convert';
import 'models.dart';

const maxShareBytes = 3000000;

/// What gets uploaded when you share a notebook: everything except voice recordings (sound never leaves the device)
/// and the sharing details themselves.
Map<String, dynamic> shareData(Notebook nb) {
  final j = Map<String, dynamic>.from(jsonDecode(jsonEncode(nb.toJson())) as Map);
  j..remove('rec')..remove('sh')..remove('fav')..remove('folder');
  return j;
}

/// Pulls the share code (a UUID) out of whatever was pasted, or null.
String? parseShareCode(String text) {
  final m = RegExp(r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}').firstMatch(text);
  return m?.group(0)!.toLowerCase();
}

/// A private copy of a shared notebook: new ids, no sharing link, marked as shared.
Notebook notebookFromShare(Map<String, dynamic> row) {
  final data = Map<String, dynamic>.from(row['data'] as Map);
  final nb = Notebook.fromJson(data);
  final copy = Notebook.fromJson({...nb.toJson(), 'id': newId('nb')});
  final t = (row['title'] as String?)?.trim() ?? '';
  copy.title = '${t.isEmpty ? copy.title : t} (shared)';
  copy.shareId = '';
  return copy;
}
