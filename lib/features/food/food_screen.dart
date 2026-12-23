import 'package:material_ui/material_ui.dart';

import '../../core/di/injection.dart';
import '../activity/data/activity_service.dart';
import '../activity/presentation/activity_builder.dart';
import '../profile/domain/user_profile.dart';
import 'food_guide.dart';
import 'food_service.dart';

String litres(int ml) => '${(ml / 1000).toStringAsFixed(2)} litres'
    .replaceAll(RegExp(r'0 litres$'), ' litres');

/// Water, meals and a few eating habits for today.
class FoodScreen extends StatelessWidget {
  const FoodScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Food and water')),
        body: ActivityBuilder(builder: (context, data) => _Food(data: data)),
      );
}

class _Food extends StatefulWidget {
  const _Food({required this.data});
  final ActivitySnapshot data;

  @override
  State<_Food> createState() => _FoodState();
}

class _FoodState extends State<_Food> {
  final _food = getIt<FoodService>();
  final _meal = TextEditingController();

  @override
  void dispose() {
    _meal.dispose();
    super.dispose();
  }

  Future<void> _addMeal() async {
    final what = _meal.text.trim();
    if (what.isEmpty) return;
    _meal.clear();
    await _food.eat(what);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final day = widget.data.today;
    final goal = widget.data.waterGoal;
    final profile = widget.data.profile;
    final drinks = [
      for (final e in day.diary)
        if (e.kind == FoodService.water) e,
    ];
    final meals = [
      for (final e in day.diary)
        if (e.kind == FoodService.meal) e,
    ];
    final kept = {
      for (final e in day.diary)
        if (e.kind == FoodService.habit) e.note,
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text('Water', style: text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          goal == null
              ? litres(day.water)
              : '${litres(day.water)} of ${litres(goal)}',
          style: text.titleLarge,
        ),
        const SizedBox(height: 10),
        if (goal != null)
          LinearProgressIndicator(
            value: (day.water / goal).clamp(0, 1).toDouble(),
            minHeight: 12,
            borderRadius: BorderRadius.circular(6),
            semanticsLabel: 'Water today',
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, ml) in const [
              ('Glass, 250 ml', 250),
              ('Bottle, 500 ml', 500),
              ('Tea, 150 ml', 150),
            ])
              FilledButton.tonal(
                onPressed: () => _food.drink(ml),
                child: Text(label),
              ),
            if (drinks.isNotEmpty)
              TextButton(
                onPressed: () => _food.delete(drinks.last.id),
                child: const Text('Undo last'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          goal == null
              ? 'With a heart condition, ask your doctor how much to drink.'
              : 'Drink more in heat or hard exercise. If a doctor has limited '
                  'your fluids, for example for kidney or heart disease, follow '
                  'that instead.',
        ),
        const SizedBox(height: 32),
        Text('Good habits today', style: text.headlineSmall),
        for (final h in FoodGuide.habits(profile))
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(h.title),
            value: kept.contains(h.id),
            onChanged: (done) => _food.setHabit(h.id, done: done ?? false),
          ),
        if (profile?.conditions.contains(HealthCondition.diabetes) ?? false)
          const Text(
            'If you take insulin or tablets for diabetes, do not skip meals.',
          ),
        const SizedBox(height: 32),
        Text('What I ate', style: text.headlineSmall),
        const SizedBox(height: 8),
        TextField(
          controller: _meal,
          maxLength: 120,
          decoration: InputDecoration(
            hintText: 'Rice, fish curry, beans',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: 'Add',
              icon: const Icon(Icons.add),
              onPressed: _addMeal,
            ),
          ),
          onSubmitted: (_) => _addMeal(),
        ),
        for (final m in meals)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(m.note),
            subtitle: Text(TimeOfDay.fromDateTime(m.at).format(context)),
            trailing: IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.close),
              onPressed: () => _food.delete(m.id),
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'General healthy-eating guidance. A dietitian can make a diet that '
          'fits you and your medicines.',
        ),
      ],
    );
  }
}
