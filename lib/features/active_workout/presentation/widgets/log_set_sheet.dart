import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// What the user logged for a set; nulls mean "left blank".
class LogSetResult {
  const LogSetResult({this.reps, this.weight});
  final int? reps;
  final double? weight;
}

/// Opens the prefilled "Done — log set" sheet (flows §4). Resolves to the
/// entered values, or null if dismissed.
Future<LogSetResult?> showLogSetSheet(
  BuildContext context, {
  required String exerciseName,
  int? targetReps,
  int? lastReps,
  double? lastWeight,
}) {
  return showModalBottomSheet<LogSetResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LogSetSheet(
      exerciseName: exerciseName,
      targetReps: targetReps,
      lastReps: lastReps,
      lastWeight: lastWeight,
    ),
  );
}

class _LogSetSheet extends StatefulWidget {
  const _LogSetSheet({
    required this.exerciseName,
    this.targetReps,
    this.lastReps,
    this.lastWeight,
  });

  final String exerciseName;
  final int? targetReps;
  final int? lastReps;
  final double? lastWeight;

  @override
  State<_LogSetSheet> createState() => _LogSetSheetState();
}

class _LogSetSheetState extends State<_LogSetSheet> {
  late final TextEditingController _reps =
      TextEditingController(text: widget.targetReps?.toString() ?? '');
  late final TextEditingController _weight = TextEditingController(
      text: widget.lastWeight == null ? '' : _trimWeight(widget.lastWeight!));

  static String _trimWeight(double w) =>
      w == w.roundToDouble() ? w.toStringAsFixed(0) : w.toString();

  @override
  void dispose() {
    _reps.dispose();
    _weight.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(
      LogSetResult(
        reps: int.tryParse(_reps.text.trim()),
        weight: double.tryParse(_weight.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Log set', style: text.titleLarge),
          const SizedBox(height: 4),
          Text(widget.exerciseName, style: text.bodyMedium),
          if (widget.lastReps != null)
            Text(
              widget.lastWeight == null
                  ? 'Last time: ${widget.lastReps} reps'
                  : 'Last time: ${widget.lastReps} reps × '
                      '${_trimWeight(widget.lastWeight!)} kg',
              style: text.bodyMedium,
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  textField: true,
                  label: 'Reps completed',
                  child: TextField(
                    controller: _reps,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Reps',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  textField: true,
                  label: 'Weight',
                  child: TextField(
                    controller: _weight,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Weight (kg)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Log set'),
          ),
        ],
      ),
    );
  }
}
