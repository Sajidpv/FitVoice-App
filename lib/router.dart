import 'package:fitvoice/core/database/app_database.dart';
import 'package:fitvoice/core/di/injection.dart';
import 'package:fitvoice/core/platform.dart';
import 'package:fitvoice/core/widgets/message_page.dart';
import 'package:fitvoice/features/active_workout/presentation/screens/workout_session_screen.dart';
import 'package:fitvoice/features/active_workout/presentation/summary/summary_screen.dart';
import 'package:fitvoice/features/activity/presentation/day_screen.dart';
import 'package:fitvoice/features/activity/presentation/pulse_screen.dart';
import 'package:fitvoice/features/period/period_link_screen.dart';
import 'package:fitvoice/features/activity/presentation/walk_detail_screen.dart';
import 'package:fitvoice/features/activity/presentation/walk_screen.dart';
import 'package:fitvoice/features/exercise_motion/exercise_library_screen.dart';
import 'package:fitvoice/features/food/food_screen.dart';
import 'package:fitvoice/features/history/presentation/screens/history_screen.dart';
import 'package:fitvoice/features/history/presentation/screens/session_detail_screen.dart';
import 'package:fitvoice/features/home/presentation/screens/app_shell.dart';
import 'package:fitvoice/features/home/presentation/screens/home_screen.dart';
import 'package:fitvoice/features/onboarding/presentation/onboarding_screen.dart';
import 'package:fitvoice/features/paywall/domain/paywall_service.dart';
import 'package:fitvoice/features/paywall/presentation/paywall_screen.dart';
import 'package:fitvoice/features/paywall/presentation/widgets/premium_gate.dart';
import 'package:fitvoice/features/profile/presentation/profile_screen.dart';
import 'package:fitvoice/features/settings/learn_voice_screen.dart';
import 'package:fitvoice/features/settings/settings_screen.dart';
import 'package:fitvoice/features/voice_timer/presentation/screens/quick_timer_screen.dart';
import 'package:fitvoice/features/workout_plans/presentation/screens/plan_builder_screen.dart';
import 'package:fitvoice/features/workout_plans/presentation/screens/plan_preview_screen.dart';
import 'package:fitvoice/features/workout_plans/presentation/screens/plans_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

PremiumFeature _featureFromName(String? name) =>
    PremiumFeature.values.firstWhere(
      (f) => f.name == name,
      orElse: () => PremiumFeature.premiumPlans,
    );

/// Sends a first-time user to onboarding whichever address they opened
/// (flows §1), and keeps everybody else out of it.
Future<String?> _onboardingGate(BuildContext _, GoRouterState state) async {
  final done =
      await getIt<AppDatabase>().settingsDao.getValue('onboarding.completed') ==
          'true';
  final path = state.uri.path;
  if (path == '/onboarding') return done ? '/' : null;
  // Onboarding itself opens the voice setup.
  if (done || path == '/learn-voice') return null;
  return '/onboarding';
}

final _root = GlobalKey<NavigatorState>();

/// A page above the tabs. It sits under its tab, so that opening its address
/// directly, or refreshing, still leaves something to go back to.
GoRoute _page(
  String path,
  Widget Function(GoRouterState state) build, {
  GoRouterRedirect? redirect,
}) =>
    GoRoute(
      path: path,
      parentNavigatorKey: _root,
      redirect: redirect,
      builder: (_, state) => build(state),
    );

/// Every page has its own address here, for refresh, back and links on the
/// web. A new name must also be added to `web/.htaccess` and `firebase.json`;
/// `test/web_routes_test.dart` checks that.
final appRouter = GoRouter(
  navigatorKey: _root,
  redirect: _onboardingGate,
  errorBuilder: (_, __) => const MessagePage.notFound(),
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, __, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (_, __) => const HomeScreen(),
              routes: [
                _page(
                  'walk',
                  (state) => WalkScreen(
                    isRun: state.uri.queryParameters['run'] == 'true',
                  ),
                ),
                _page(
                  'pulse',
                  (_) => hasPhoneSensors
                      ? const PulseScreen()
                      : const MessagePage.phoneOnly(feature: 'Heart rate'),
                ),
                _page('food', (_) => const FoodScreen()),
                _page('quick-timer', (_) => const QuickTimerScreen()),
                // Start a plan's workout (planId) or continue an interrupted
                // one (resume=true). With neither there is nothing to run.
                _page(
                  'workout',
                  (state) {
                    final query = state.uri.queryParameters;
                    return query['resume'] == 'true'
                        ? const WorkoutSessionScreen.resume()
                        : WorkoutSessionScreen(planId: query['planId']!);
                  },
                  redirect: (_, state) {
                    final query = state.uri.queryParameters;
                    return query['resume'] == 'true' || query['planId'] != null
                        ? null
                        : '/';
                  },
                ),
                _page(
                  'summary',
                  (state) => SummaryScreen(
                    sessionId: state.uri.queryParameters['sessionId']!,
                  ),
                  redirect: (_, state) =>
                      state.uri.queryParameters['sessionId'] == null
                          ? '/'
                          : null,
                ),
                _page(
                  'paywall',
                  (state) => PaywallScreen(
                    feature:
                        _featureFromName(state.uri.queryParameters['feature']),
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/plans',
              builder: (_, state) => PlansScreen(
                favourites: state.uri.queryParameters['show'] == 'favourites',
              ),
              routes: [
                _page('exercises', (_) => const ExerciseLibraryScreen()),
                _page(
                  'view',
                  (state) => PlanPreviewScreen(
                    planId: state.uri.queryParameters['planId']!,
                  ),
                  redirect: (_, state) =>
                      state.uri.queryParameters['planId'] == null
                          ? '/plans'
                          : null,
                ),
                // Premium-gated route (flows §3): non-entitled users are sent
                // to the contextual paywall before the builder ever builds.
                _page(
                  'edit',
                  (state) => PlanBuilderScreen(
                    planId: state.uri.queryParameters['planId'],
                  ),
                  redirect: (_, __) =>
                      premiumRouteRedirect(PremiumFeature.planBuilder),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/history',
              builder: (_, __) => const HistoryScreen(),
              routes: [
                _page('day/:date', (state) {
                  final day = DateTime.tryParse(state.pathParameters['date']!);
                  return day == null
                      ? const MessagePage.notFound()
                      : DayScreen(day: day);
                }),
                _page(
                  'workout/:id',
                  (state) =>
                      SessionDetailScreen(sessionId: state.pathParameters['id']!),
                ),
                _page(
                  'walk/:id',
                  (state) => WalkDetailScreen(walkId: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (_, __) => const SettingsScreen(),
              routes: [
                _page(
                  'profile',
                  (state) => ProfileScreen(
                    showHealth: state.uri.queryParameters['section'] == 'health',
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
    GoRoute(
      path: '/learn-voice',
      builder: (_, __) => const LearnVoiceScreen(),
    ),
    // A period app hands over its dates: fitvoice://open/period?start=...
    GoRoute(
      path: '/period',
      builder: (_, state) => PeriodLinkScreen(link: state.uri),
    ),
    // Older addresses.
    for (final MapEntry(:key, :value) in const {
      '/plan': '/plans/view',
      '/plan-builder': '/plans/edit',
      '/profile': '/settings/profile',
      '/progress': '/history',
      '/home': '/',
      '/today': '/',
    }.entries)
      GoRoute(
        path: key,
        redirect: (_, state) => Uri(
          path: value,
          queryParameters: state.uri.queryParameters.isEmpty
              ? null
              : state.uri.queryParameters,
        ).toString(),
      ),
  ],
);
