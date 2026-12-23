import 'package:material_ui/material_ui.dart';

import '../../../core/platform.dart';
import 'package:flutter/services.dart';

import '../domain/user_profile.dart';

/// The profile questions, shared by the first-run quiz and Settings.

/// Limits that catch typing mistakes, not opinions about bodies.
abstract final class ProfileLimits {
  static const minAge = 13, maxAge = 100;
  static const minHeight = 120.0, maxHeight = 220.0;
  static const minWeight = 30.0, maxWeight = 250.0;
}

/// "What is your day like?"
class WorkdayPicker extends StatelessWidget {
  const WorkdayPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Workday? selected;
  final ValueChanged<Workday> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final w in Workday.values)
            ChoiceChip(
              showCheckmark: false,
              label: Text(w.label),
              selected: selected == w,
              onSelected: (_) => onChanged(w),
            ),
        ],
      );
}

class BodyFields extends StatefulWidget {
  const BodyFields({
    super.key,
    required this.profile,
    required this.year,
    required this.onChanged,
    required this.onValid,
  });

  final UserProfile profile;
  final int year;
  final ValueChanged<UserProfile> onChanged;
  final ValueChanged<bool> onValid;

  @override
  State<BodyFields> createState() => _BodyFieldsState();
}

class _BodyFieldsState extends State<BodyFields> {
  late UserProfile _profile = widget.profile;
  bool _feet = false;
  late final _age = TextEditingController(
    text: widget.profile.ageIn(widget.year)?.toString() ?? '',
  );
  late final _height =
      TextEditingController(text: _tidy(widget.profile.heightCm));
  final _ft = TextEditingController();
  final _inches = TextEditingController();
  late final _weight =
      TextEditingController(text: _tidy(widget.profile.weightKg));

  static String _tidy(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
  }

  @override
  void dispose() {
    for (final c in [_age, _height, _ft, _inches, _weight]) {
      c.dispose();
    }
    super.dispose();
  }

  double? get _heightCm {
    if (!_feet) return double.tryParse(_height.text.replaceAll(',', '.'));
    final ft = int.tryParse(_ft.text);
    if (ft == null) return null;
    return (ft * 12 + (double.tryParse(_inches.text) ?? 0)) * 2.54;
  }

  static String? _check(double? value, double min, double max, String unit) =>
      value == null || (value >= min && value <= max)
          ? null
          : 'Enter ${min.round()} to ${max.round()} $unit';

  String? get _ageError => _check(
        double.tryParse(_age.text),
        ProfileLimits.minAge.toDouble(),
        ProfileLimits.maxAge.toDouble(),
        '',
      )?.trim();
  String? get _heightError => _check(
        _heightCm,
        ProfileLimits.minHeight,
        ProfileLimits.maxHeight,
        'cm',
      );
  double? get _weightKg => double.tryParse(_weight.text.replaceAll(',', '.'));
  String? get _weightError => _check(
        _weightKg,
        ProfileLimits.minWeight,
        ProfileLimits.maxWeight,
        'kg',
      );

  void _changed() {
    final age = int.tryParse(_age.text);
    final ok = age != null &&
        _heightCm != null &&
        _weightKg != null &&
        _ageError == null &&
        _heightError == null &&
        _weightError == null;
    setState(() {
      if (ok) {
        _profile = _profile.copyWith(
          birthYear: widget.year - age,
          heightCm: _heightCm,
          weightKg: _weightKg,
        );
      }
    });
    widget.onValid(ok);
    if (ok) widget.onChanged(_profile);
  }

  Widget _number(
    TextEditingController controller,
    String label, {
    String? suffix,
    String? error,
  }) =>
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: InputDecoration(
          labelText: label,
          suffixText: suffix,
          errorText: error,
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) => _changed(),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<Sex>(
          segments: const [
            ButtonSegment(value: Sex.female, label: Text('Woman')),
            ButtonSegment(value: Sex.male, label: Text('Man')),
            ButtonSegment(value: Sex.unspecified, label: Text('Skip')),
          ],
          showSelectedIcon: false,
          selected: {_profile.sex},
          onSelectionChanged: (value) {
            setState(() => _profile = _profile.copyWith(sex: value.first));
            widget.onChanged(_profile);
          },
        ),
        const SizedBox(height: 20),
        _number(_age, 'Age', suffix: 'years', error: _ageError),
        const SizedBox(height: 16),
        if (_feet)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _number(_ft, 'Height', suffix: 'ft', error: _heightError),
              ),
              const SizedBox(width: 12),
              Expanded(child: _number(_inches, 'Inches', suffix: 'in')),
            ],
          )
        else
          _number(_height, 'Height', suffix: 'cm', error: _heightError),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              final cm = _heightCm;
              setState(() {
                _feet = !_feet;
                if (cm == null) return;
                if (_feet) {
                  final inches = (cm / 2.54).round();
                  _ft.text = '${inches ~/ 12}';
                  _inches.text = '${inches % 12}';
                } else {
                  _height.text = '${cm.round()}';
                }
              });
            },
            child: Text(_feet ? 'Use centimetres' : 'Use feet and inches'),
          ),
        ),
        _number(_weight, 'Weight', suffix: 'kg', error: _weightError),
      ],
    );
  }
}

/// The health questions. Under a ticked condition that needs a doctor, a
/// box for the doctor's yes, never ticked for the user.
class ConditionPicker extends StatelessWidget {
  const ConditionPicker({
    super.key,
    required this.profile,
    required this.onChanged,
  });

  final UserProfile profile;

  /// Unticking a condition also takes back its clearance (see copyWith).
  final ValueChanged<UserProfile> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = profile.conditions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in HealthCondition.values) ...[
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(c.label),
            value: selected.contains(c),
            onChanged: (on) => onChanged(
              profile.copyWith(
                conditions: on ?? false
                    ? {...selected, c}
                    : ({...selected}..remove(c)),
              ),
            ),
          ),
          if (c.needsDoctor && selected.contains(c))
            Padding(
              padding: const EdgeInsets.only(left: 40),
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(c.clearanceLabel),
                value: profile.cleared.contains(c),
                onChanged: (on) => onChanged(
                  profile.copyWith(
                    cleared: on ?? false
                        ? {...profile.cleared, c}
                        : ({...profile.cleared}..remove(c)),
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 8),
        const Text('Your answers stay $onThisDevice.'),
      ],
    );
  }
}

/// Shown wherever a workout touches a health condition.
class HealthNote extends StatelessWidget {
  const HealthNote({super.key, this.askDoctorFirst = false});

  final bool askDoctorFirst;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              askDoctorFirst ? 'See your doctor first' : 'Before you start',
              style: text.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              askDoctorFirst
                  ? 'With a heart condition, chest pain or fainting, during a '
                      'pregnancy or soon after a birth, your doctor or midwife '
                      'should say first whether you can exercise, so FitVoice '
                      'does not make a plan yet. Once they have, tick the box '
                      'under it and you get a gentle plan that suits.'
                  : 'This is general fitness guidance, not treatment. Check '
                      'with your doctor first if you have a health condition '
                      'or take medicine for it. If you use insulin or tablets '
                      'that lower blood sugar, ask how to avoid a low while '
                      'exercising.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Stop and get medical help if you have chest pain, feel faint, '
              'or cannot catch your breath.',
            ),
          ],
        ),
      ),
    );
  }
}

/// Why the plan looks the way it does.
class PlanReasons extends StatelessWidget {
  const PlanReasons({super.key, required this.reasons});

  final List<String> reasons;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final reason in reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(reason)),
                ],
              ),
            ),
        ],
      );
}
