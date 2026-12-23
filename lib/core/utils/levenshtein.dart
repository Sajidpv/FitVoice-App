/// Levenshtein edit distance — the minimum single-character insertions,
/// deletions, or substitutions to turn [a] into [b].
///
/// Used by the voice keyword matcher (TDD §6) to tolerate one-character STT
/// slips ("nex" → "next", "skp" → "skip"). Pure; two-row DP, O(a·b) time and
/// O(min(a,b)) space.
int levenshtein(String a, String b) {
  if (identical(a, b) || a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  // Keep the shorter string on the inner axis to bound memory.
  if (a.length > b.length) {
    final tmp = a;
    a = b;
    b = tmp;
  }

  var previous = List<int>.generate(a.length + 1, (i) => i);
  var current = List<int>.filled(a.length + 1, 0);

  for (var j = 1; j <= b.length; j++) {
    current[0] = j;
    final bj = b.codeUnitAt(j - 1);
    for (var i = 1; i <= a.length; i++) {
      final cost = a.codeUnitAt(i - 1) == bj ? 0 : 1;
      final deletion = previous[i] + 1;
      final insertion = current[i - 1] + 1;
      final substitution = previous[i - 1] + cost;
      current[i] = deletion < insertion
          ? (deletion < substitution ? deletion : substitution)
          : (insertion < substitution ? insertion : substitution);
    }
    final swap = previous;
    previous = current;
    current = swap;
  }

  return previous[a.length];
}

/// True when [a] and [b] are within [maxDistance] edits of each other.
bool withinEditDistance(String a, String b, {int maxDistance = 1}) {
  // Length gap alone already exceeds the budget — skip the DP.
  if ((a.length - b.length).abs() > maxDistance) return false;
  return levenshtein(a, b) <= maxDistance;
}
