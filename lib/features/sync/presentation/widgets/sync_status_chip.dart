import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../sync_cubit.dart';

/// Small status pill for the app bar / settings (flows §10). Tap to sync now.
class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BlocBuilder<SyncCubit, SyncState>(
      builder: (context, state) {
        final (icon, label) = switch (state.status) {
          SyncStatus.synced => (Icons.cloud_done_outlined, 'Synced'),
          SyncStatus.syncing => (
              Icons.sync,
              state.pendingCount > 0 ? 'Syncing ${state.pendingCount}' : 'Syncing'
            ),
          SyncStatus.offline => (Icons.cloud_off_outlined, 'Offline'),
          SyncStatus.error => (Icons.sync_problem_outlined, 'Sync error'),
        };
        final color = switch (state.status) {
          SyncStatus.error => scheme.error,
          SyncStatus.offline => scheme.onSurfaceVariant,
          _ => scheme.primary,
        };
        return Semantics(
          button: true,
          label: 'Sync status: $label. Tap to sync now.',
          child: ActionChip(
            avatar: Icon(icon, size: 18, color: color),
            label: Text(label),
            onPressed: () => context.read<SyncCubit>().syncNow(),
          ),
        );
      },
    );
  }
}
