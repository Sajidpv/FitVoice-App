import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../core/database/app_database.dart';
import '../../profile/domain/user_profile.dart';
import '../../profile/profile_service.dart';

enum OnboardingStep { body, health, level, goal, time }

class OnboardingState extends Equatable {
  const OnboardingState({
    this.step = OnboardingStep.body,
    this.profile = const UserProfile(),
    this.bodyValid = false,
    this.levelChosen = false,
    this.goalChosen = false,
    this.finishing = false,
    this.completed = false,
    this.hasPlan = false,
    this.reasons = const [],
  });

  final OnboardingStep step;
  final UserProfile profile;
  final bool bodyValid;
  final bool levelChosen;
  final bool goalChosen;
  final bool finishing;
  final bool completed;
  final bool hasPlan;
  final List<String> reasons;

  bool get isLast => step == OnboardingStep.values.last;
  bool get canAdvance => switch (step) {
        OnboardingStep.body => bodyValid,
        OnboardingStep.level => levelChosen,
        OnboardingStep.goal => goalChosen,
        OnboardingStep.health || OnboardingStep.time => true,
      };

  OnboardingState copyWith({
    OnboardingStep? step,
    UserProfile? profile,
    bool? bodyValid,
    bool? levelChosen,
    bool? goalChosen,
    bool? finishing,
    bool? completed,
    bool? hasPlan,
    List<String>? reasons,
  }) =>
      OnboardingState(
        step: step ?? this.step,
        profile: profile ?? this.profile,
        bodyValid: bodyValid ?? this.bodyValid,
        levelChosen: levelChosen ?? this.levelChosen,
        goalChosen: goalChosen ?? this.goalChosen,
        finishing: finishing ?? this.finishing,
        completed: completed ?? this.completed,
        hasPlan: hasPlan ?? this.hasPlan,
        reasons: reasons ?? this.reasons,
      );

  @override
  List<Object?> get props => [
        step,
        profile,
        bodyValid,
        levelChosen,
        goalChosen,
        finishing,
        completed,
        hasPlan,
        reasons,
      ];
}

@injectable
class OnboardingCubit extends Cubit<OnboardingState> {
  OnboardingCubit(this._profiles, this._db) : super(const OnboardingState());

  final ProfileService _profiles;
  final AppDatabase _db;

  static const _completedKey = 'onboarding.completed';

  int get year => _profiles.year;

  void setBodyValid(bool valid) => emit(state.copyWith(bodyValid: valid));

  void setBody(UserProfile p) => emit(
        state.copyWith(
          profile: state.profile.copyWith(
            sex: p.sex,
            birthYear: p.birthYear,
            heightCm: p.heightCm,
            weightKg: p.weightKg,
          ),
        ),
      );

  void setProfile(UserProfile profile) => emit(state.copyWith(profile: profile));

  void setLevel(FitnessLevel level) => emit(
        state.copyWith(
          profile: state.profile.copyWith(level: level),
          levelChosen: true,
        ),
      );

  void toggleGoal(FitnessGoal goal) {
    // The first tap replaces the default instead of adding to it.
    final before =
        state.goalChosen ? state.profile.goals : const <FitnessGoal>{};
    final goals = before.contains(goal)
        ? ({...before}..remove(goal))
        : {...before, goal};
    emit(
      state.copyWith(
        profile: goals.isEmpty ? null : state.profile.copyWith(goals: goals),
        goalChosen: goals.isNotEmpty,
      ),
    );
  }

  void next() {
    if (!state.isLast) {
      emit(state.copyWith(step: OnboardingStep.values[state.step.index + 1]));
    }
  }

  void back() {
    if (state.step.index > 0) {
      emit(state.copyWith(step: OnboardingStep.values[state.step.index - 1]));
    }
  }

  Future<void> finish() async {
    emit(state.copyWith(finishing: true));
    var hasPlan = false;
    var reasons = const <String>[];
    try {
      hasPlan = await _profiles.save(state.profile);
      reasons = await _profiles.planReasons();
    } catch (_) {
      hasPlan = false;
    }
    await _db.settingsDao.setValue(_completedKey, 'true');
    emit(
      state.copyWith(
        finishing: false,
        completed: true,
        hasPlan: hasPlan,
        reasons: reasons,
      ),
    );
  }

  /// Leaves the questions for later; Today keeps offering them.
  Future<void> skip() => _db.settingsDao.setValue(_completedKey, 'true');
}
