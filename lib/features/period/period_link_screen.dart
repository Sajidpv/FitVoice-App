import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/injection.dart';
import '../../core/platform.dart';
import '../../core/services/clock_service.dart';
import 'period_calendar.dart';
import 'period_store.dart';

/// Another app offers a period date. Nothing is kept until the user agrees,
/// because any app or web page can open this.
class PeriodLinkScreen extends StatelessWidget {
  const PeriodLinkScreen({super.key, required this.link});

  final Uri link;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final offered =
        PeriodCalendar.fromLink(link, getIt<ClockService>().now());
    final dates = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                offered == null
                    ? 'That link has no date FitVoice can use'
                    : 'Use your period dates here?',
                style: text.displaySmall,
              ),
              const SizedBox(height: 16),
              if (offered != null)
                Text(
                  'Your period app says that the last one began on '
                  '${dates.formatMediumDate(offered.starts.first)}'
                  '${offered.cycle == null ? '' : ', and that they come about '
                      'every ${offered.cycle} days'}.\n\n'
                  'FitVoice will ask on those days whether you want easier '
                  'workouts. It changes nothing by itself. The dates stay '
                  '$onThisDevice, and you can delete them on Today.',
                  style: text.bodyLarge,
                ),
              const Spacer(),
              if (offered != null) ...[
                FilledButton(
                  onPressed: () async {
                    final router = GoRouter.of(context);
                    await getIt<PeriodStore>().add(offered);
                    router.go('/');
                  },
                  child: const Text('Use them'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                onPressed: () => context.go('/'),
                child: Text(offered == null ? 'Go to Today' : 'No'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
