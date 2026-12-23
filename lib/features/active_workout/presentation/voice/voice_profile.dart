import 'dart:convert';
import 'dart:typed_data';

import 'voice_command.dart';
import 'voice_features.dart';

/// What the app learnt from the user saying each phrase a few times: how
/// they say it, and what their voice is like. Numbers only; the recordings
/// are thrown away.
class VoiceProfile {
  const VoiceProfile({required this.shapes, required this.voice});

  /// Examples by index into [taughtPhrases].
  final Map<int, List<SpeechShape>> shapes;
  final Float32List voice;

  static const _version = 1;

  Uint8List encode() {
    final header = utf8.encode(
      jsonEncode({
        'version': _version,
        'phrases': [for (final p in taughtPhrases) p.say],
        'voice': voice.length,
        'shapes': [
          for (final MapEntry(:key, :value) in shapes.entries)
            [key, for (final s in value) s.values.length],
        ],
      }),
    );
    final out = BytesBuilder()
      ..add(Uint8List(4)..buffer.asByteData().setUint32(0, header.length))
      ..add(header)
      ..add(voice.buffer.asUint8List(voice.offsetInBytes, voice.lengthInBytes));
    for (final list in shapes.values) {
      for (final s in list) {
        out.add(
          s.values.buffer
              .asUint8List(s.values.offsetInBytes, s.values.lengthInBytes),
        );
      }
    }
    return out.takeBytes();
  }

  /// Null if unreadable or taught with a different list of phrases.
  static VoiceProfile? decode(Uint8List bytes) {
    try {
      final data = ByteData.sublistView(bytes);
      final headerLength = data.getUint32(0);
      final header = jsonDecode(
        utf8.decode(Uint8List.sublistView(bytes, 4, 4 + headerLength)),
      ) as Map<String, dynamic>;
      final same = header['version'] == _version &&
          (header['phrases'] as List).join('|') ==
              [for (final p in taughtPhrases) p.say].join('|');
      if (!same) return null;
      var at = 4 + headerLength;
      Float32List take(int length) {
        final out = Float32List(length);
        for (var i = 0; i < length; i++, at += 4) {
          out[i] = data.getFloat32(at, Endian.little);
        }
        return out;
      }

      final voice = take(header['voice'] as int);
      final shapes = <int, List<SpeechShape>>{};
      for (final entry in header['shapes'] as List) {
        final numbers = (entry as List).cast<int>();
        shapes[numbers.first] = [
          for (final n in numbers.skip(1)) SpeechShape.stored(take(n)),
        ];
      }
      return VoiceProfile(shapes: shapes, voice: voice);
    } catch (_) {
      return null;
    }
  }
}
