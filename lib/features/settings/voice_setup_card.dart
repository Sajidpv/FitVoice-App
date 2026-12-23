import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/platform.dart';

/// Where the user teaches the app their voice. First in Settings, and on
/// Today until it is done, because untaught commands are often missed.
class VoiceSetupCard extends StatelessWidget {
  const VoiceSetupCard({
    super.key,
    required this.taught,
    this.onlyMine = false,
    this.onOnlyMine,
    this.heard = 0,
    this.notYou = 0,
  });

  /// Since the app was opened.
  final int heard;
  final int notYou;

  final bool taught;
  final bool onlyMine;
  final ValueChanged<bool>? onOnlyMine;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    void open() => context.push('/learn-voice');
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              taught ? 'FitVoice knows your voice' : 'Set up your voice',
              style: text.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              taught
                  ? 'If a command is missed often, teach it again where you '
                      'work out.'
                  : 'Until you do, it misses short words like “pause” and '
                      '“stop”. Say each command three times; it takes 2 '
                      'minutes.',
            ),
            if (heard + notYou > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Since you opened the app: $heard commands understood'
                '${notYou == 0 ? '' : ', $notYou left alone because the voice '
                    'did not sound like yours. If those were you, turn off '
                    'the switch below'}.',
              ),
            ],
            if (taught && onOnlyMine != null && hasPhoneSensors)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Only listen to my voice'),
                value: onlyMine,
                onChanged: onOnlyMine,
              ),
            const SizedBox(height: 12),
            if (taught)
              OutlinedButton(
                onPressed: open,
                child: const Text('Teach my voice again'),
              )
            else
              FilledButton.icon(
                onPressed: open,
                icon: const Icon(Icons.mic),
                label: const Text('Teach my voice'),
              ),
          ],
        ),
      ),
    );
  }
}
