/// Canonical timestamp for sync payloads: UTC ISO-8601, whole seconds.
///
/// UTC keeps string order chronological across time zones. Whole seconds match
/// what drift stores, so a row pulled back from the server compares equal to
/// the local row it came from instead of looking newer.
String syncIso(DateTime time) {
  final seconds = time.millisecondsSinceEpoch ~/ 1000;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true)
      .toIso8601String();
}
