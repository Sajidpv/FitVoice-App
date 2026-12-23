import '../../core/utils/levenshtein.dart';

/// What the user asked for on Today, out loud.
sealed class AssistantRequest {
  const AssistantRequest();
}

final class StartPlanRequest extends AssistantRequest {
  const StartPlanRequest(this.planId, this.planName);
  final String planId;
  final String planName;
}

final class QuickWorkoutRequest extends AssistantRequest {
  const QuickWorkoutRequest(this.minutes);
  final int minutes;
}

final class ResumeRequest extends AssistantRequest {
  const ResumeRequest();
}

final class OpenRequest extends AssistantRequest {
  const OpenRequest(this.route, this.name);
  final String route;
  final String name;
}

final class TrackRequest extends AssistantRequest {
  const TrackRequest({required this.isRun});
  final bool isRun;
}

final class DrinkRequest extends AssistantRequest {
  const DrinkRequest(this.millilitres);
  final int millilitres;
}

final class EatRequest extends AssistantRequest {
  const EatRequest(this.what);
  final String what;
}

final class AddTodoRequest extends AssistantRequest {
  const AddTodoRequest(this.title);
  final String title;
}

final class CloseAppRequest extends AssistantRequest {
  const CloseAppRequest();
}

class SpokenPlan {
  const SpokenPlan({
    required this.id,
    required this.name,
    required this.goal,
    required this.level,
  });

  final String id;
  final String name;
  final String goal;
  final String level;
}

/// Works out a request from recognised speech. Pure: no microphone, no
/// database. Null means it was not understood.
abstract final class AssistantParser {
  static const personalPlanId = 'personal-plan';

  /// Ways of asking for each kind of plan, longest first where they overlap.
  static const _topics = {
    'fatty_liver': ['fatty liver', 'liver'],
    'diabetes': ['diabetes', 'diabetic', 'blood sugar', 'sugar'],
    'blood_pressure': ['blood pressure', 'high bp', 'bp', 'pressure'],
    'cholesterol': ['cholesterol', 'heart health'],
    'postnatal': [
      'mom pouch',
      'mummy tummy',
      'after birth',
      'after delivery',
      'postnatal',
      'postpartum',
    ],
    'pelvic_floor': ['pelvic floor', 'pelvic', 'kegel', 'kegels'],
    'desk_break': ['desk break', 'office break'],
    'desk': ['desk', 'office', 'it job', 'computer job'],
    'driver': ['driver', 'drivers', 'driving'],
    'standing': ['standing all day', 'on my feet'],
    'labour': ['heavy work', 'physical work'],
    'posture': ['posture', 'neck', 'shoulders'],
    'flexibility': ['stretch', 'stretches', 'stretching', 'flexibility'],
    'pcos': ['pcos', 'pcod'],
    'knee': ['knee', 'knees'],
    'back': ['back pain', 'back friendly', 'back'],
    'seniors': ['senior', 'seniors', 'older', 'after sixty', 'after 60'],
    'weight_loss': [
      'weight loss',
      'lose weight',
      'fat loss',
      'burn fat',
      'slim',
    ],
    'women': ['women', 'womens', 'woman', 'ladies', 'female', 'girls'],
    'men': ['men', 'mens', 'man', 'male', 'gents'],
    'gym': ['gym', 'machines'],
    'equipment': ['band', 'bands', 'resistance bands', 'kettlebell'],
    'strength': ['strength', 'strong', 'dumbbell', 'dumbbells'],
    'hypertrophy': ['muscle', 'muscles', 'bodybuilding'],
    'endurance': ['endurance', 'stamina', 'cardio', 'interval', 'intervals'],
    'general_fitness': ['full body', 'general fitness', 'fitness'],
  };

  static const _numbers = {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'ten': 10,
    'fifteen': 15,
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
  };

  static AssistantRequest? parse(
    String phrase, {
    required List<SpokenPlan> plans,
    String level = 'beginner',
  }) {
    final words = phrase
        .toLowerCase()
        .replaceAll(RegExp("['’]"), '')
        .split(RegExp('[^a-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return null;
    final text = ' ${words.join(' ')} ';
    bool has(String s) => text.contains(' $s ');
    bool any(List<String> options) => options.any(has);

    // Before everything else: a to-do may contain any word at all.
    final todo = RegExp(
      '^(?:please )?(?:remind me to|remember to|add) (.+?)'
      r'(?: to (?:my |the )?(?:list|to ?dos?|to do list))?$',
    ).firstMatch(words.join(' '))?.group(1);
    if (todo != null) {
      return AddTodoRequest(todo[0].toUpperCase() + todo.substring(1));
    }

    final ate = RegExp(r'^i (?:just )?(?:ate|had) (.+)$')
        .firstMatch(words.join(' '))
        ?.group(1);
    if (ate != null && !ate.contains('water')) {
      return EatRequest(ate[0].toUpperCase() + ate.substring(1));
    }
    if (has('water') && any(['drank', 'drunk', 'drink', 'had', 'log', 'glass'])) {
      final number = [
        for (final w in words)
          if (int.tryParse(w) ?? _numbers[w] case final n?) n,
      ].firstOrNull;
      // "500" is millilitres; a small number is glasses.
      return DrinkRequest(
        number == null ? 250 : (number < 12 ? number * 250 : number),
      );
    }

    if (any(['close', 'exit', 'quit', 'goodbye']) ||
        (has('stop') && has('app'))) {
      return const CloseAppRequest();
    }
    if (any(['resume', 'continue', 'carry on', 'where i left off', 'restart'])) {
      return const ResumeRequest();
    }

    // A plan by name beats everything looser.
    for (final plan in plans) {
      final name = plan.name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ');
      if (plan.id != personalPlanId && has(name.trim())) {
        return StartPlanRequest(plan.id, plan.name);
      }
    }

    if (any(['walk', 'walking'])) return const TrackRequest(isRun: false);
    if (any(['run', 'running', 'jog', 'jogging'])) {
      return const TrackRequest(isRun: true);
    }
    if (any(['history', 'progress', 'summary', 'insights', 'steps'])) {
      return const OpenRequest('/history', 'your progress');
    }
    if (any(['favourite', 'favourites', 'favorite', 'favorites'])) {
      return const OpenRequest('/plans?show=favourites', 'your favourites');
    }
    if (any(['settings', 'setting'])) {
      return const OpenRequest('/settings', 'settings');
    }
    if (any(['heart rate', 'pulse', 'heartbeat'])) {
      return const OpenRequest('/pulse', 'heart rate');
    }
    if (any(['food', 'diet', 'habits'])) {
      return const OpenRequest('/food', 'food and water');
    }
    if (has('profile')) return const OpenRequest('/settings/profile', 'your profile');
    if (has('timer')) return const OpenRequest('/quick-timer', 'the timer');

    for (final MapEntry(key: goal, value: phrases) in _topics.entries) {
      if (!phrases.any((p) => has(p) || _nearly(words, p))) continue;
      final matches = [for (final p in plans) if (p.goal == goal) p];
      if (matches.isEmpty) continue;
      final wanted = any(['hard', 'harder', 'advanced', 'next', 'intermediate'])
          ? 'intermediate'
          : any(['easy', 'gentle', 'beginner'])
              ? 'beginner'
              : level;
      final best = matches.firstWhere(
        (p) => p.level == wanted,
        orElse: () => matches.first,
      );
      return StartPlanRequest(best.id, best.name);
    }

    for (var i = 0; i < words.length; i++) {
      final minutes = int.tryParse(words[i]) ?? _numbers[words[i]];
      if (minutes != null && minutes >= 5 && minutes <= 60) {
        return QuickWorkoutRequest(minutes);
      }
    }
    if (has('quick')) return const QuickWorkoutRequest(10);
    if (has('plans')) return const OpenRequest('/plans', 'plans');

    if (any(['start', 'begin', 'workout', 'my plan', 'exercise', 'go'])) {
      for (final p in plans) {
        if (p.id == personalPlanId) return StartPlanRequest(p.id, p.name);
      }
      return const QuickWorkoutRequest(10);
    }
    return null;
  }

  /// Forgives one wrong letter in longer words ("cholestrol").
  static bool _nearly(List<String> words, String phrase) =>
      !phrase.contains(' ') &&
      phrase.length >= 7 &&
      words.any((w) => withinEditDistance(w, phrase));
}
