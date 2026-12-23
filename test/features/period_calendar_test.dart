import 'package:fitvoice/features/period/period_calendar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 23, 9);
  PeriodCalendar? link(String query) =>
      PeriodCalendar.fromLink(Uri.parse('fitvoice://open/period?$query'), today);

  test('reads a sensible link and refuses the rest', () {
    final p = link('start=2026-12-01&cycle=30&length=4')!;
    expect(p.starts.single, DateTime(2026, 12));
    expect((p.days, p.length), (30, 4));
    expect(link('start=2026-12-01&cycle=9000&length=-3')!.days, 28);
    for (final bad in ['', 'start=x', 'start=2027-01-01', 'start=2020-01-01']) {
      expect(link(bad), isNull, reason: bad);
    }
  });

  test('expects the next one, but not for ever', () {
    final p = PeriodCalendar(starts: [DateTime(2026, 12)]);
    expect(p.likelyOn(DateTime(2026, 12, 5)), isTrue);
    expect(p.likelyOn(DateTime(2026, 12, 6)), isFalse);
    expect(p.likelyOn(DateTime(2026, 12, 29)), isTrue);
    expect(p.likelyOn(DateTime(2027, 6)), isFalse);
    expect(PeriodCalendar().likelyOn(today), isFalse);
  });

  test('learns the cycle, ignores gaps, keeps six, survives storage', () {
    final p = PeriodCalendar(
      starts: [
        for (var i = 0; i < 9; i++) DateTime(2026, 12, 1 - 30 * i, 14),
        DateTime(2024),
      ],
    );
    expect(p.starts, hasLength(6));
    expect(p.days, 30);
    final back = PeriodCalendar.decode(p.encode());
    expect(back.starts, p.starts);
    expect(PeriodCalendar.decode('nonsense').isEmpty, isTrue);
    expect(back.merge(link('start=2026-12-20')!).starts.first,
        DateTime(2026, 12, 20));
  });
}
