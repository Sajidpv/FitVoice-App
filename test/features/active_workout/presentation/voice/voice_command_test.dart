import 'dart:io';

import 'package:fitvoice/core/utils/levenshtein.dart';
import 'package:fitvoice/features/active_workout/presentation/voice/voice_command.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every command can be heard, and every keyword is a command', () {
    final tags = [
      for (final line in File('assets/voice/keywords.txt').readAsLinesSync())
        if (line.trim().isNotEmpty) line.split('@').last.trim(),
    ];
    expect(tags.toSet(), {for (final c in VoiceCommand.values) c.name});
    expect(tags.every((t) => VoiceCommand.fromTag(t) != null), isTrue);
  });

  test('levenshtein', () {
    expect(levenshtein('next', 'next'), 0);
    expect(levenshtein('next', 'nxt'), 1);
    expect(levenshtein('', 'skip'), 4);
    expect(withinEditDistance('go', 'resume'), isFalse);
  });
}
