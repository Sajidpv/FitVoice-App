import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/clock_service.dart';
import '../../../../core/settings/workout_preferences.dart';
import '../../../../core/settings/workout_preferences_store.dart';
import '../../../period/period_calendar.dart';
import '../../../period/period_store.dart';
import '../../../profile/domain/user_profile.dart';
import '../../../profile/profile_service.dart';

/// On Today for women, and for everybody while it is on. Asks how today
/// feels instead of keeping a calendar of anybody's body.
class EasierDays extends StatefulWidget {
  const EasierDays({super.key});

  @override
  State<EasierDays> createState() => _EasierDaysState();
}

class _EasierDaysState extends State<EasierDays> {
  final Stream<WorkoutPreferences> _preferences =
      getIt<WorkoutPreferencesStore>().watch();
  final Stream<UserProfile?> _profile = getIt<ProfileService>().watch();
  final Stream<PeriodCalendar> _period = getIt<PeriodStore>().watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<UserProfile?>(
        stream: _profile,
        builder: (context, profile) => StreamBuilder<PeriodCalendar>(
          stream: _period,
          builder: (context, period) => StreamBuilder<WorkoutPreferences>(
          stream: _preferences,
          builder: (context, snapshot) {
            final p = snapshot.data;
            if (p == null) return const SizedBox.shrink();
            final now = getIt<ClockService>().now();
            final on = p.easierOn(now);
            final woman = profile.data?.sex == Sex.female;
            if (!on && !woman) return const SizedBox.shrink();
            final until = p.easierUntil;
            return Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      on && until != null
                          ? 'Easier workouts until '
                              '${MaterialLocalizations.of(context).formatMediumDate(until)}'
                          : (period.data?.likelyOn(now) ?? false)
                              ? 'Your period is probably here. How is it?'
                              : 'On your period?',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => showEasierDays(context, woman: woman),
                    child: Text(on ? 'Change' : 'Make it easier'),
                  ),
                ],
              ),
            );
          },
        ),
        ),
      );
}

Future<void> showEasierDays(BuildContext context, {required bool woman}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        final text = Theme.of(sheet).textTheme;
        Future<void> choose(int days) async {
          final navigator = Navigator.of(sheet);
          await getIt<ProfileService>().easierFor(days);
          navigator.pop();
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  woman ? 'How is it today?' : 'Easier for a few days',
                  style: text.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  woman
                      ? 'You can train on your period, hard too, if you feel '
                          'like it. Regular exercise may ease cramps. If you would '
                          'rather take it slower, every workout gets one set '
                          'less, longer rests and no jumping. Your rank does '
                          'not suffer: one workout less is enough for that '
                          'week.'
                      : 'Every workout gets one set less, longer rests and no '
                          'jumping. One workout less is enough for that week.',
                  style: text.bodyLarge,
                ),
                const SizedBox(height: 20),
                OutlinedButton(
                  onPressed: () => choose(0),
                  child: const Text('I feel fine, as usual'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => choose(3),
                  child: const Text('Easier for 3 days'),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => choose(5),
                  child: const Text('Easier for 5 days'),
                ),
                if (woman) ...[
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () {
                      final router = GoRouter.of(context);
                      Navigator.of(sheet).pop();
                      router.push('/plans/view?planId=plan-period-0001');
                    },
                    child: const Text('Stretches for cramps'),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'See a doctor if pain stops your normal day, if you '
                    'bleed very heavily, or if periods stop while you train '
                    'a lot.',
                  ),
                  const SizedBox(height: 12),
                  const _PeriodDates(),
                ],
              ],
            ),
          ),
        );
      },
    );

/// Keeping dates is a choice, and so is forgetting them.
class _PeriodDates extends StatefulWidget {
  const _PeriodDates();

  @override
  State<_PeriodDates> createState() => _PeriodDatesState();
}

class _PeriodDatesState extends State<_PeriodDates> {
  final _store = getIt<PeriodStore>();
  late final Stream<PeriodCalendar> _dates = _store.watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<PeriodCalendar>(
        stream: _dates,
        builder: (context, snapshot) {
          final p = snapshot.data ?? PeriodCalendar();
          final format = MaterialLocalizations.of(context);
          final today = getIt<ClockService>().now();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                p.isEmpty
                    ? 'Tell FitVoice when it began, and it asks at the right '
                        'time next month. Dates stay on this phone.'
                    : 'Last began ${format.formatMediumDate(p.starts.first)}, '
                        'about every ${p.days} days. Only on this phone.',
              ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: () async {
                      final day = await showDatePicker(
                        context: context,
                        firstDate: today.subtract(const Duration(days: 90)),
                        lastDate: today,
                        initialDate: today,
                        helpText: 'When did it begin?',
                      );
                      if (day != null) {
                        await _store.add(PeriodCalendar(starts: [day]));
                      }
                    },
                    child: const Text('It began on'),
                  ),
                  if (!p.isEmpty)
                    TextButton(
                      onPressed: _store.forget,
                      child: const Text('Delete my dates'),
                    ),
                ],
              ),
            ],
          );
        },
      );
}
