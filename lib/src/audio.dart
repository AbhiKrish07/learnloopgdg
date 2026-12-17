import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:hive_ce/hive.dart';
import 'package:record/record.dart';

const audioRate = 16000;
const maxRecordingSecs = 300; // five minutes, about 9.6 MB of sound

/// Wraps raw 16-bit mono sound in a WAV header so any player can play it.
Uint8List wavFromPcm(Uint8List pcm, {int rate = audioRate}) {
  final out = BytesBuilder();
  final h = ByteData(44);
  void tag(int at, String s) { for (var i = 0; i < 4; i++) { h.setUint8(at + i, s.codeUnitAt(i)); } }
  tag(0, 'RIFF'); h.setUint32(4, 36 + pcm.length, Endian.little); tag(8, 'WAVE'); tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little); h.setUint16(20, 1, Endian.little); h.setUint16(22, 1, Endian.little);
  h.setUint32(24, rate, Endian.little); h.setUint32(28, rate * 2, Endian.little); h.setUint16(32, 2, Endian.little); h.setUint16(34, 16, Endian.little);
  tag(36, 'data'); h.setUint32(40, pcm.length, Endian.little);
  out.add(h.buffer.asUint8List());
  out.add(pcm);
  return out.toBytes();
}

int wavSeconds(Uint8List wav) => wav.length <= 44 ? 0 : ((wav.length - 44) / (audioRate * 2)).round();

/// Where recordings are kept: a box on this device only. They are never uploaded or synced, which keeps notebooks small and private.
class AudioStore {
  AudioStore._();
  static Box<String>? _box;
  static Future<void> init() async => _box = await Hive.openBox<String>('audio');
  static void useBox(Box<String> b) => _box = b; // for tests
  static bool has(String id) => _box?.containsKey(id) ?? false;
  static Uint8List? get(String id) { final s = _box?.get(id); return s == null ? null : base64Decode(s); }
  static Future<void> put(String id, Uint8List wav) async => _box?.put(id, base64Encode(wav));
  static Future<void> remove(String id) async => _box?.delete(id);
}

/// Records from the microphone into memory. Returns a WAV when stopped.
class VoiceRecorder {
  final _rec = AudioRecorder();
  final _pcm = BytesBuilder();
  StreamSubscription<Uint8List>? _sub;
  bool get recording => _sub != null;
  int get bytes => _pcm.length;
  int get seconds => _pcm.length ~/ (audioRate * 2);

  Future<bool> start() async {
    if (!await _rec.hasPermission()) return false;
    final s = await _rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: audioRate, numChannels: 1));
    _sub = s.listen(_pcm.add);
    return true;
  }

  Future<Uint8List> stop() async {
    await _rec.stop();
    await _sub?.cancel();
    _sub = null;
    return wavFromPcm(_pcm.takeBytes());
  }

  Future<void> dispose() async { await _sub?.cancel(); _sub = null; await _rec.dispose(); }
}

class VoicePlayer {
  final _p = AudioPlayer();
  Stream<void> get done => _p.onPlayerComplete;
  Future<void> play(Uint8List wav) => _p.play(BytesSource(wav, mimeType: 'audio/wav'));
  Future<void> stop() => _p.stop();
  Future<void> dispose() => _p.dispose();
}
