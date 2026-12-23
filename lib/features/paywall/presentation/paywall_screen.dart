import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../domain/paywall_service.dart';
import 'paywall_cubit.dart';

class PaywallScreen extends StatelessWidget {
  const PaywallScreen({super.key, required this.feature});

  final PremiumFeature feature;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<PaywallCubit>()..load(),
      child: _PaywallView(feature: feature),
    );
  }
}

class _PaywallView extends StatelessWidget {
  const _PaywallView({required this.feature});

  final PremiumFeature feature;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<PaywallCubit, PaywallState>(
          listenWhen: (_, s) => s is PaywallPurchased || s is PaywallLoaded,
          listener: (context, state) {
            if (state is PaywallPurchased) {
              Navigator.of(context).maybePop(true);
            } else if (state is PaywallLoaded && state.notice != null) {
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(content: Text(state.notice!)));
            }
          },
          builder: (context, state) => switch (state) {
            PaywallLoading() || PaywallPurchasing() =>
              const Center(child: CircularProgressIndicator()),
            PaywallError(:final message) => _Error(message: message),
            PaywallLoaded(:final offer, :final selected) => _Content(
                feature: feature,
                offer: offer,
                selected: selected,
              ),
            PaywallPurchased() =>
              const Center(child: Icon(Icons.check_circle, size: 48)),
          },
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.feature,
    required this.offer,
    required this.selected,
  });

  final PremiumFeature feature;
  final PaywallOffer offer;
  final PaywallPackage? selected;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PaywallCubit>();
    final content = _heroContent(feature);

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            children: [
              _Hero(content: content),
              const SizedBox(height: 24),
              const _Perks(),
              const SizedBox(height: 24),
              if (offer.isEmpty)
                const Text(
                  'Plans are unavailable right now. Please try again later.',
                  textAlign: TextAlign.center,
                )
              else
                for (final package in offer.packages)
                  _PackageCard(
                    package: package,
                    selected: package.id == selected?.id,
                    highlighted: package.isAnnual,
                    onTap: () => cubit.select(package),
                  ),
            ],
          ),
        ),
        _Footer(selected: selected),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.content});

  final _HeroContent content;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(content.icon, size: 40, color: scheme.onPrimaryContainer),
        ),
        const SizedBox(height: 16),
        Text(content.headline,
            style: text.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(content.sub,
            style: text.bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center),
      ],
    );
  }
}

class _Perks extends StatelessWidget {
  const _Perks();

  static const _items = [
    'All premium workout plans',
    'Custom plan builder',
    'Progress history & records',
    'Offline video downloads',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final item in _items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, size: 20, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(child: Text(item)),
              ],
            ),
          ),
      ],
    );
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({
    required this.package,
    required this.selected,
    required this.highlighted,
    required this.onTap,
  });

  final PaywallPackage package;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final borderColor = selected ? scheme.primary : scheme.outlineVariant;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: borderColor, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(package.title, style: text.titleMedium),
                        if (highlighted) ...[
                          const SizedBox(width: 8),
                          _Badge(
                            label: 'BEST VALUE',
                            color: scheme.primary,
                            onColor: scheme.onPrimary,
                          ),
                        ],
                      ],
                    ),
                    if (package.hasTrial)
                      Text(package.trialDescription!,
                          style: text.bodySmall
                              ?.copyWith(color: scheme.primary)),
                  ],
                ),
              ),
              Text(package.priceString, style: text.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.color, required this.onColor});

  final String label;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: onColor, fontWeight: FontWeight.bold)),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.selected});

  final PaywallPackage? selected;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PaywallCubit>();
    final scheme = Theme.of(context).colorScheme;
    final cta = selected == null
        ? 'Continue'
        : (selected!.hasTrial
            ? 'Start ${selected!.trialDescription}'
            : 'Continue for ${selected!.priceString}');

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: selected == null ? null : () => cubit.purchase(),
              child: Text(cta),
            ),
          ),
          TextButton(
            onPressed: () => cubit.restore(),
            child: const Text('Restore purchases'),
          ),
          Text(
            'Renews automatically. Cancel any time from Settings.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.read<PaywallCubit>().load(),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroContent {
  const _HeroContent(this.icon, this.headline, this.sub);
  final IconData icon;
  final String headline;
  final String sub;
}

_HeroContent _heroContent(PremiumFeature feature) => switch (feature) {
      PremiumFeature.premiumPlans => const _HeroContent(
          Icons.fitness_center,
          'Unlock every workout plan',
          'Get full access to all premium training plans.',
        ),
      PremiumFeature.planBuilder => const _HeroContent(
          Icons.build_outlined,
          'Build your own plans',
          'Create and customise unlimited workout plans.',
        ),
      PremiumFeature.progress => const _HeroContent(
          Icons.insights_outlined,
          'Track your progress',
          'Unlock your full history, trends, and personal records.',
        ),
      PremiumFeature.videoDownloads => const _HeroContent(
          Icons.download_outlined,
          'Download for offline',
          'Save exercise videos and train anywhere, no signal needed.',
        ),
      PremiumFeature.trial => const _HeroContent(
          Icons.celebration_outlined,
          'Great first workout!',
          'Start your 7-day free trial and unlock everything.',
        ),
    };
