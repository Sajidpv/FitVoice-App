enum TodoKind { workout, steps, weight, own }

class TodoItem {
  const TodoItem({
    required this.kind,
    required this.title,
    required this.done,
    this.id,
    this.daily = false,
  });

  final TodoKind kind;
  final String title;
  final bool done;

  /// Only the user's own to-dos have one, and only those can be ticked.
  /// The rest tick themselves when the thing is really done.
  final String? id;
  final bool daily;
}

class OwnTodo {
  const OwnTodo({
    required this.id,
    required this.title,
    required this.daily,
    this.doneOn,
  });

  final String id;
  final String title;
  final bool daily;
  final String? doneOn;
}

/// Today's list: what the plan asks for, plus the user's own entries. Pure.
List<TodoItem> dailyTodos({
  required String today,
  required bool hasPlan,
  required int plannedWorkouts,
  required int workoutsThisWeek,
  required int workoutsToday,
  required bool countsSteps,
  required int steps,
  required int stepGoal,
  required bool weightDue,
  required bool weightLoggedToday,
  required List<OwnTodo> own,
}) =>
    [
      if (hasPlan && (workoutsToday > 0 || workoutsThisWeek < plannedWorkouts))
        TodoItem(
          kind: TodoKind.workout,
          title: 'Do today’s workout',
          done: workoutsToday > 0,
        ),
      if (countsSteps)
        TodoItem(
          kind: TodoKind.steps,
          title: steps >= stepGoal
              ? 'Walk $stepGoal steps'
              : 'Walk ${stepGoal - steps} more steps',
          done: steps >= stepGoal,
        ),
      if (weightDue || weightLoggedToday)
        TodoItem(
          kind: TodoKind.weight,
          title: 'Log this week’s weight',
          done: weightLoggedToday,
        ),
      for (final t in own)
        // A one-off stays visible, ticked, until the end of its day.
        if (t.daily || t.doneOn == null || t.doneOn == today)
          TodoItem(
            kind: TodoKind.own,
            id: t.id,
            title: t.title,
            done: t.doneOn == today,
            daily: t.daily,
          ),
    ];
