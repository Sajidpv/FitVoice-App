import 'dart:convert';

/// When periods began, as the user or their period app said. Only good for
/// asking at the right time: it is no forecast to rely on. Pure.
class PeriodCalendar {
  PeriodCalendar({
    Iterable<DateTime> starts = const [],
    this.cycle,
    this.length = 5,
  }) : starts = (starts.map(_day).toSet().toList()..sort()).reversed
            .take(_kept)
            .toList();

  factory PeriodCalendar.decode(String? raw) {
    if (raw == null) return PeriodCalendar();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return PeriodCalendar(
        starts: [
          for (final s in json['starts'] as List) DateTime.parse(s as String),
        ],
        cycle: json['cycle'] as int?,
        length: json['length'] as int? ?? 5,
      );
    } catch (_) {
      return PeriodCalendar();
    }
  }

  /// From a link such as `fitvoice://open/period?start=2026-12-20&cycle=28`.
  /// Null when it makes no sense, whoever sent it.
  static PeriodCalendar? fromLink(Uri link, DateTime today) {
    final q = link.queryParameters;
    final start = DateTime.tryParse(q['start'] ?? '');
    if (start == null) return null;
    final ago = _day(today).difference(_day(start)).inDays;
    if (ago < 0 || ago > 120) return null;
    int? within(String name, int low, int high) {
      final n = int.tryParse(q[name] ?? '');
      return n != null && n >= low && n <= high ? n : null;
    }

    return PeriodCalendar(
      starts: [start],
      cycle: within('cycle', 15, 90),
      length: within('length', 1, 14) ?? 5,
    );
  }

  static const _kept = 6;
  static const _usual = 28;

  /// Latest first.
  final List<DateTime> starts;

  /// As told by a period app, in days.
  final int? cycle;
  final int length;

  bool get isEmpty => starts.isEmpty;

  /// Told, or the average of what was seen, or the usual 28 days.
  int get days {
    if (cycle case final c?) return c;
    final gaps = [
      for (var i = 0; i + 1 < starts.length; i++)
        starts[i].difference(starts[i + 1]).inHours / 24,
    ].where((g) => g >= 15 && g <= 60);
    if (gaps.isEmpty) return _usual;
    return (gaps.reduce((a, b) => a + b) / gaps.length).round();
  }

  /// Whether a period is probably here. Says nothing after two missed ones.
  bool likelyOn(DateTime today) {
    if (starts.isEmpty) return false;
    final since = (_day(today).difference(starts.first).inHours / 24).round();
    if (since < 0 || since >= days * 3) return false;
    return since % days < length;
  }

  PeriodCalendar merge(PeriodCalendar other) => PeriodCalendar(
        starts: [...starts, ...other.starts],
        cycle: other.cycle ?? cycle,
        length: other.length,
      );

  String encode() => jsonEncode({
        'starts': [for (final s in starts) _text(s)],
        'cycle': cycle,
        'length': length,
      });

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  static String _text(DateTime d) => d.toIso8601String().substring(0, 10);
}
