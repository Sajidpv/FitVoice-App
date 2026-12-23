import 'package:fitvoice/features/assistant/assistant_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SpokenPlan plan(String id, String name, String goal, String level) =>
      SpokenPlan(id: id, name: name, goal: goal, level: level);
  final plans = [
    plan('personal-plan', 'My plan', 'personal', 'beginner'),
    plan('liver', 'Fatty Liver: Gentle Start', 'fatty_liver', 'beginner'),
    plan('liver2', 'Fatty Liver: Next Step', 'fatty_liver', 'intermediate'),
    plan('women', 'Women: Strong Start', 'women', 'beginner'),
    plan('men', 'Men: Strong Start', 'men', 'beginner'),
    plan('sugar', 'Type 2 Diabetes', 'diabetes', 'beginner'),
    plan('chol', 'High Cholesterol', 'cholesterol', 'beginner'),
    plan('fat', 'Weight Loss: No Jumping', 'weight_loss', 'beginner'),
    plan('mine', 'Monday Blast', 'general', 'beginner'),
  ];
  String? planFor(String phrase, {String level = 'beginner'}) =>
      switch (AssistantParser.parse(phrase, plans: plans, level: level)) {
        StartPlanRequest(:final planId) => planId,
        _ => null,
      };

  test('finds a plan by topic, name or level', () {
    expect(planFor('start the fatty liver workout'), 'liver');
    expect(planFor('fatty liver', level: 'intermediate'), 'liver2');
    expect(planFor('a harder fatty liver workout'), 'liver2');
    expect(planFor('women workout please'), 'women');
    expect(planFor("start men's workout"), 'men');
    expect(planFor('something for my sugar'), 'sugar');
    expect(planFor('cholestrol'), 'chol');
    expect(planFor('I want to lose weight'), 'fat');
    expect(planFor('start monday blast'), 'mine');
    expect(planFor('start my workout'), 'personal-plan');
  });

  test('understands times, going back, places and closing', () {
    AssistantRequest? parse(String s) => AssistantParser.parse(s, plans: plans);
    expect(
      parse('start a ten minute workout'),
      isA<QuickWorkoutRequest>().having((r) => r.minutes, 'minutes', 10),
    );
    expect(parse('continue'), isA<ResumeRequest>());
    expect(parse('restart'), isA<ResumeRequest>());
    expect(parse('close the app'), isA<CloseAppRequest>());
    expect(
      parse('open settings'),
      isA<OpenRequest>().having((r) => r.route, 'route', '/settings'),
    );
    expect(
      parse('track my run'),
      isA<TrackRequest>().having((r) => r.isRun, 'isRun', isTrue),
    );
    expect(parse('start a walk'), isA<TrackRequest>());
    expect(
      parse('remind me to close the window'),
      isA<AddTodoRequest>().having((r) => r.title, 'title', 'Close the window'),
    );
    expect(
      parse('add drink water to my list'),
      isA<AddTodoRequest>().having((r) => r.title, 'title', 'Drink water'),
    );
    int? drunk(String s) => switch (parse(s)) {
          DrinkRequest(:final millilitres) => millilitres,
          _ => null,
        };
    expect(drunk('I drank a glass of water'), 250);
    expect(drunk('I drank two glasses of water'), 500);
    expect(drunk('log 500 ml of water'), 500);
    expect(
      parse('I ate rice and fish curry'),
      isA<EatRequest>().having((r) => r.what, 'what', 'Rice and fish curry'),
    );
    expect(parse('remind me to drink water'), isA<AddTodoRequest>());
    expect(parse('what is the weather'), isNull);
    expect(parse(''), isNull);
  });
}
