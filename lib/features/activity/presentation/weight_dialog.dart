import 'package:material_ui/material_ui.dart';

import '../../../core/di/injection.dart';
import '../../profile/presentation/profile_form.dart';
import '../data/activity_service.dart';

Future<void> showWeightDialog(BuildContext context) async {
  final kg = await showDialog<double>(
    context: context,
    builder: (_) => const _WeightDialog(),
  );
  if (kg != null) await getIt<ActivityService>().logWeight(kg);
}

class _WeightDialog extends StatefulWidget {
  const _WeightDialog();

  @override
  State<_WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<_WeightDialog> {
  final _value = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _save() {
    final kg = double.tryParse(_value.text.replaceAll(',', '.'));
    if (kg == null ||
        kg < ProfileLimits.minWeight ||
        kg > ProfileLimits.maxWeight) {
      setState(
        () => _error = 'Enter ${ProfileLimits.minWeight.round()} to '
            '${ProfileLimits.maxWeight.round()} kg',
      );
      return;
    }
    Navigator.of(context).pop(kg);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Log your weight'),
        content: TextField(
          controller: _value,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: 'kg', errorText: _error),
          onSubmitted: (_) => _save(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(onPressed: _save, child: const Text('Save weight')),
        ],
      );
}
