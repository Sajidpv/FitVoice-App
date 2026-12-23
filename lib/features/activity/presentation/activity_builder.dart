import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../data/activity_service.dart';

/// Rebuilds with the latest activity; empty until the first one arrives.
class ActivityBuilder extends StatefulWidget {
  const ActivityBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, ActivitySnapshot data) builder;

  @override
  State<ActivityBuilder> createState() => _ActivityBuilderState();
}

class _ActivityBuilderState extends State<ActivityBuilder> {
  final Stream<ActivitySnapshot> _data = getIt<ActivityService>().watch();

  @override
  Widget build(BuildContext context) => StreamBuilder<ActivitySnapshot>(
        stream: _data,
        builder: (context, snapshot) => switch (snapshot.data) {
          final data? => widget.builder(context, data),
          null => const SizedBox.shrink(),
        },
      );
}

/// 12345 as 12,345.
String grouped(int n) => '$n'.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+$)'),
      (_) => ',',
    );
