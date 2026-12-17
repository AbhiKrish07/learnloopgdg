import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:learnloop/src/audio.dart';
import 'package:learnloop/src/models.dart';
import 'package:learnloop/src/share.dart';

void main() {
  test('WAV wrapper writes a valid header and the right length', () {
    final pcm = Uint8List(audioRate * 2 * 3); // three seconds of silence
    final wav = wavFromPcm(pcm);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(ByteData.sublistView(wav).getUint32(40, Endian.little), pcm.length);
    expect(wav.length, 44 + pcm.length);
    expect(wavSeconds(wav), 3);
    expect(wavSeconds(wavFromPcm(Uint8List(0))), 0);
  });

  test('recordings save with a notebook but sound is not in its JSON', () {
    final nb = Notebook(id: 'n', title: 'T', recordings: [Recording(id: 'rc-1', title: 'Lecture', secs: 90)]);
    final text = jsonEncode(nb.toJson());
    final back = Notebook.fromJson(jsonDecode(text));
    expect(back.recordings.single.title, 'Lecture');
    expect(back.recordings.single.secs, 90);
    expect(Notebook.fromJson({'id': 'x', 'title': 'old', 'pages': []}).recordings, isEmpty); // old data
  });

  test('share data leaves out recordings, folder, favourite and the share id', () {
    final nb = Notebook(id: 'n', title: 'Physics', folder: 'School', favorite: true, shareId: 'abc', recordings: [Recording(id: 'r', title: 'a', secs: 5)]);
    nb.pages.first.text = 'F = ma';
    final d = shareData(nb);
    expect(d.containsKey('rec'), isFalse);
    expect(d.containsKey('sh'), isFalse);
    expect(d.containsKey('folder'), isFalse);
    expect(d.containsKey('fav'), isFalse);
    expect(jsonEncode(d), contains('F = ma'));
  });

  test('opening a share makes a private copy with new ids and no link', () {
    final nb = Notebook(id: 'orig', title: 'Physics');
    nb.pages.first.text = 'F = ma';
    final copy = notebookFromShare({'title': 'Physics', 'data': shareData(nb)});
    expect(copy.id, isNot('orig'));
    expect(copy.title, 'Physics (shared)');
    expect(copy.shareId, isEmpty);
    expect(copy.pages.first.text, 'F = ma');
  });

  test('share codes are found inside pasted text', () {
    const id = '3f2b9c1e-8a4d-4e7b-9c10-1a2b3c4d5e6f';
    expect(parseShareCode(id), id);
    expect(parseShareCode('  Here you go: ${id.toUpperCase()} thanks!'), id);
    expect(parseShareCode('not a code'), isNull);
    expect(parseShareCode('3f2b9c1e-8a4d-4e7b-9c10'), isNull);
  });
}
