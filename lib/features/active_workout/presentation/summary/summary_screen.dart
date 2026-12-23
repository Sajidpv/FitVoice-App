import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/share_file.dart';
import '../../../paywall/domain/paywall_service.dart';
import '../../../paywall/domain/trial_trigger.dart';
import '../../../paywall/presentation/widgets/premium_gate.dart';
import '../../../activity/presentation/rank_panel.dart';
import '../../domain/repositories/workout_stats_repository.dart';
import 'summary_cubit.dart';

/// Post-workout summary (flows §6): duration, volume, new PRs, and a
/// shareable image. Self-contained — create it with the finished [sessionId].
class SummaryScreen extends StatelessWidget {
  const SummaryScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<SummaryCubit>()..load(sessionId),
      child: Scaffold(
        appBar: AppBar(automaticallyImplyLeading: false),
        body: const SafeArea(child: _SummaryView()),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => context.go('/history'),
                    child: const Text('View history'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => context.go('/'),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryView extends StatefulWidget {
  const _SummaryView();

  @override
  State<_SummaryView> createState() => _SummaryViewState();
}

class _SummaryViewState extends State<_SummaryView> {
  final _cardKey = GlobalKey();
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeOfferTrial());
  }

  /// First-completed-workout trial prompt (PDD §5). Fires at most once.
  Future<void> _maybeOfferTrial() async {
    final trigger = getIt<TrialTrigger>();
    if (!await trigger.shouldPromptAfterWorkout()) return;
    await trigger.markPrompted();
    if (mounted) await openPaywall(context, PremiumFeature.trial);
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ratio = MediaQuery.of(context).devicePixelRatio;
      final image = await boundary.toImage(pixelRatio: ratio);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return;
      await shareFile(
        bytes.buffer.asUint8List(),
        'fitvoice_summary.png',
        'image/png',
        text: 'Another one done with FitVoice.',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't create the image to share.")),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SummaryCubit, SummaryState>(
      builder: (context, state) => switch (state) {
        SummaryLoading() => const Center(child: CircularProgressIndicator()),
        SummaryFailure(:final failure) => _Message(
            title: "Couldn't load your summary",
            detail: failure.message,
          ),
        SummaryLoaded(:final summary, :final prs) => _Loaded(
            cardKey: _cardKey,
            summary: summary,
            prs: prs,
            sharing: _sharing,
            onShare: _share,
          ),
      },
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({
    required this.cardKey,
    required this.summary,
    required this.prs,
    required this.sharing,
    required this.onShare,
  });

  final GlobalKey cardKey;
  final SessionSummary summary;
  final List<PrAchievement> prs;
  final bool sharing;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RepaintBoundary(
                  key: cardKey,
                  child: _SummaryCard(summary: summary, prs: prs),
                ),
                if (summary.completed)
                  const RankAfterWorkout()
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
                    child: Text(
                      'Your sets are saved. Points come with a finished '
                      'workout.',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: sharing ? null : onShare,
              icon: sharing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.ios_share),
              label: Text(sharing ? 'Preparing…' : 'Share workout'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.prs});

  final SessionSummary summary;
  final List<PrAchievement> prs;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context)
        .textTheme
        .apply(bodyColor: Colors.white, displayColor: Colors.white);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Plate.green,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            summary.completed ? 'Workout complete' : 'Ended early',
            style: text.displaySmall,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _Stat(label: 'Time', value: _fmtDuration(summary.duration)),
              if (summary.totalVolume > 0)
                _Stat(label: 'Volume', value: '${_n(summary.totalVolume)} kg'),
              _Stat(label: 'Sets', value: '${summary.totalSets}'),
            ],
          ),
          if (prs.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('New personal records',
                style: text.headlineSmall),
            const SizedBox(height: 8),
            for (final pr in prs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(Icons.emoji_events,
                        size: 20, color: Plate.yellow),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${pr.exerciseName}: ${_prLabel(pr)}',
                        style: text.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
          ] else ...[
            const SizedBox(height: 20),
            Text('No new records this time.', style: text.bodyMedium),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value,
              style: text.headlineMedium
                  ?.copyWith(color: Colors.white)),
          Text(label,
              style:
                  text.bodyMedium?.copyWith(color: Colors.white)),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(detail,
                style: text.bodyMedium, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

String _prLabel(PrAchievement pr) => switch (pr.kind) {
      PrKind.maxWeight => 'heaviest set ${_n(pr.value)} kg',
      PrKind.maxReps => 'most reps ${_n(pr.value)}',
      PrKind.bestSetVolume => 'best set ${_n(pr.value)} kg',
    };

String _n(num n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

String _fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h > 0) return '${h}h ${m}m';
  return '$m min';
}
