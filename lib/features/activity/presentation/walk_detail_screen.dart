import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/di/injection.dart';
import '../../../core/widgets/message_page.dart';
import '../../profile/profile_service.dart';
import '../domain/route.dart';
import '../domain/step_analysis.dart';
import 'activity_builder.dart';
import 'route_map.dart';

class WalkDetailScreen extends StatefulWidget {
  const WalkDetailScreen({super.key, required this.walkId});

  final String walkId;

  @override
  State<WalkDetailScreen> createState() => _WalkDetailScreenState();
}

class _WalkDetailScreenState extends State<WalkDetailScreen> {
  late final Future<(Walk?, double?)> _walk = _load();

  Future<(Walk?, double?)> _load() async => (
        await getIt<AppDatabase>().activityDao.walkById(widget.walkId),
        (await getIt<ProfileService>().load())?.heightCm,
      );

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _walk,
        builder: (context, snapshot) => switch (snapshot.data) {
          null => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          (null, _) => const MessagePage.notFound(),
          (final walk?, final heightCm) =>
            _WalkDetail(walk: walk, heightCm: heightCm),
        },
      );
}

class _WalkDetail extends StatelessWidget {
  const _WalkDetail({required this.walk, this.heightCm});

  final Walk walk;
  final double? heightCm;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final route = WalkRoute.decode(walk.route);
    final measured = walk.metres;
    final metres = measured?.toDouble() ??
        StepAnalysis.kilometres(
              walk.steps,
              heightCm: heightCm,
              isRun: walk.isRun,
            ) *
            1000;
    final time = Duration(seconds: walk.seconds);
    final pace = WalkRoute.pace(metres, time);
    final splits = route?.kilometres ?? const <Duration>[];
    return Scaffold(
      appBar: AppBar(title: Text(walk.isRun ? 'Run' : 'Walk')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (route != null && route.points.length > 1) ...[
            SizedBox(
              height: 340,
              child: RouteMap(route: route),
            ),
            const SizedBox(height: 8),
            const Text('Black is the start, green is the finish.'),
            const SizedBox(height: 20),
          ],
          Text(
            '${measured == null ? 'About ' : ''}'
            '${(metres / 1000).toStringAsFixed(2)} km',
            style: text.displaySmall,
          ),
          const SizedBox(height: 8),
          Text('${time.inMinutes} minutes', style: text.titleLarge),
          if (pace != null)
            Text('$pace for each kilometre', style: text.titleLarge),
          if (walk.steps > 0)
            Text('${grouped(walk.steps)} steps', style: text.titleLarge),
          if (splits.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text('Each kilometre', style: text.headlineSmall),
            for (final (i, s) in splits.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Kilometre ${i + 1}: ${s.inMinutes}:'
                  '${(s.inSeconds % 60).toString().padLeft(2, '0')}',
                  style: text.bodyLarge,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
