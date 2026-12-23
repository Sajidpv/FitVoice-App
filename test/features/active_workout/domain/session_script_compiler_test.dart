import 'package:fitvoice/features/active_workout/domain/entities/exercise_prescription.dart';
import 'package:fitvoice/features/active_workout/domain/entities/script_segment.dart';
import 'package:fitvoice/features/active_workout/domain/services/session_script_compiler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final compiler = SessionScriptCompiler();

  ExercisePrescription pushups() => ExercisePrescription(
        exerciseName: 'Push-ups',
        scheme: SchemeType.reps,
        sets: 3,
        reps: 12,
        restSeconds: 60,
      );

  ExercisePrescription plank() => ExercisePrescription(
        exerciseName: 'Plank',
        scheme: SchemeType.time,
        sets: 2,
        workSeconds: 45,
        restSeconds: 30,
      );

  group('compile', () {
    test('opens with a prepare segment naming the first exercise', () {
      final script = compiler.compile([pushups()]);
      final first = script.segments.first;
      expect(first.type, SegmentType.prepare);
      expect(first.label, 'First up: Push-ups');
      expect(first.duration, const Duration(seconds: 10));
    });

    test('reps scheme produces open-ended work; time scheme timed work', () {
      final script = compiler.compile([pushups(), plank()]);
      final works =
          script.segments.where((s) => s.type == SegmentType.work).toList();
      expect(works.length, 5); // 3 + 2
      expect(works.take(3).every((s) => s.isOpenEnded), isTrue);
      expect(works.skip(3).every((s) => s.duration?.inSeconds == 45), isTrue);
    });

    test('rest after every set except the final set of the session', () {
      final script = compiler.compile([pushups(), plank()]);
      final rests =
          script.segments.where((s) => s.type == SegmentType.rest).length;
      // 5 sets total → 4 rests; last segment must be work, not rest.
      expect(rests, 4);
      expect(script.segments.last.type, SegmentType.work);
    });

    test('segment ordering: prepare, then work/rest alternating', () {
      final script = compiler.compile([plank()]);
      expect(
        script.segments.map((s) => s.type).toList(),
        [
          SegmentType.prepare,
          SegmentType.work,
          SegmentType.rest,
          SegmentType.work,
        ],
      );
    });

    test('work segments carry exercise/set indices for set logging', () {
      final script = compiler.compile([pushups()]);
      final secondSet = script.segments
          .where((s) => s.type == SegmentType.work)
          .elementAt(1);
      expect(secondSet.exerciseIndex, 0);
      expect(secondSet.setIndex, 1);
      expect(secondSet.totalSets, 3);
      expect(secondSet.label, 'Push-ups — set 2 of 3');
    });

    test('empty plan throws', () {
      expect(() => compiler.compile([]), throwsArgumentError);
    });

    test('time scheme without workSeconds throws at construction', () {
      expect(
        () => ExercisePrescription(
          exerciseName: 'Bad',
          scheme: SchemeType.time,
          sets: 1,
          restSeconds: 30,
        ),
        throwsArgumentError,
      );
    });
  });

  group('supersets and resume', () {
    ExercisePrescription ex(String name, int sets, {int? group}) =>
        ExercisePrescription(
          exerciseName: name,
          scheme: SchemeType.reps,
          sets: sets,
          reps: 10,
          restSeconds: 60,
          supersetGroup: group,
        );

    List<(int?, int?)> work(SessionScript script) => [
          for (final s in script.segments)
            if (s.type == SegmentType.work) (s.exerciseIndex, s.setIndex),
        ];

    test('a superset alternates and rests once per round', () {
      final script = compiler.compile([ex('A', 2, group: 1), ex('B', 2, group: 1)]);
      expect(work(script), [(0, 0), (1, 0), (0, 1), (1, 1)]);
      expect(script.segments.where((s) => s.type == SegmentType.rest).length, 1);
    });

    test('resuming keeps the original exercise and set indices', () {
      final script = compiler.compile(
        [ex('A', 2), ex('B', 3)],
        done: {(exercise: 0, set: 0), (exercise: 0, set: 1), (exercise: 1, set: 0)},
      );
      expect(work(script), [(1, 1), (1, 2)]);
      expect(script.segments.first.label, 'First up: B');
    });
  });

  group('singleTimer', () {
    test('builds one timed work segment', () {
      final script = compiler.singleTimer(const Duration(minutes: 5));
      expect(script.segments.length, 1);
      expect(script.segments.single.duration, const Duration(minutes: 5));
      expect(script.segments.single.type, SegmentType.work);
    });

    test('non-positive duration throws', () {
      expect(() => compiler.singleTimer(Duration.zero), throwsArgumentError);
    });
  });
}
