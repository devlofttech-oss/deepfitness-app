import 'package:deepfitness/admin/application/exercise_search.dart';
import 'package:deepfitness/core/models/assigned_plan.dart';
import 'package:deepfitness/core/models/base_fields.dart';
import 'package:deepfitness/core/models/exercise.dart';
import 'package:deepfitness/core/widgets/df_looping_video.dart';
import 'package:deepfitness/core/widgets/df_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Exercise _exercise(
  String id,
  String name, {
  String group = '',
  String equipment = '',
  List<String> instructions = const [],
}) => Exercise(
  base: BaseFields(id: id),
  name: name,
  muscleGroup: group,
  equipment: equipment,
  instructions: instructions,
  videoUrl: 'https://media/video/$id.mp4',
  posterUrl: 'https://media/poster/$id.webp',
);

void main() {
  final library = [
    _exercise(
      '1',
      'Dumbbell hammer curl',
      group: 'Biceps',
      equipment: 'dumbbell',
    ),
    _exercise(
      '2',
      'Dumbbell hammer curl (female)',
      group: 'Biceps',
      equipment: 'dumbbell',
    ),
    _exercise('3', 'Barbell back squat', group: 'Quads', equipment: 'barbell'),
    _exercise('4', 'Plank', group: 'abs', equipment: 'body weight'),
  ];

  group('library search', () {
    test('an empty search shows everything', () {
      expect(searchExercises(library), hasLength(4));
    });

    test('every word must match, in any field, ignoring case', () {
      expect(
        searchExercises(library, query: 'HAMMER female').map((e) => e.id),
        ['2'],
      );
      expect(searchExercises(library, query: 'barbell').map((e) => e.id), [
        '3',
      ]);
      expect(searchExercises(library, query: 'body weight').map((e) => e.id), [
        '4',
      ]);
    });

    test('the muscle filter matches the group exactly, ignoring case', () {
      expect(searchExercises(library, group: 'biceps').map((e) => e.id), [
        '1',
        '2',
      ]);
      expect(searchExercises(library, query: 'curl', group: 'Quads'), isEmpty);
    });

    test('the filter offers each group the library uses once, sorted', () {
      expect(usedMuscleGroups(library), ['abs', 'Biceps', 'Quads']);
    });
  });

  test('assigning a plan copies the instructions onto it', () {
    final exercise = _exercise(
      '9',
      'Plank',
      instructions: const ['Lie face down.', 'Hold.'],
    );
    final copy = PlanExercise.snapshot(exercise);
    expect(copy.instructions, ['Lie face down.', 'Hold.']);
    expect(copy.toMap()['instructions'], ['Lie face down.', 'Hold.']);
    expect(PlanExercise.fromMap(copy.toMap()).instructions, [
      'Lie face down.',
      'Hold.',
    ]);
  });

  test('a plan saved before instructions existed reads as none', () {
    expect(PlanExercise.fromMap(const {'name': 'Squat'}).instructions, isEmpty);
  });

  testWidgets('a video that cannot start leaves the poster showing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox.square(
          dimension: 200,
          child: DfLoopingVideo(
            videoUrl: 'https://media/video/1.mp4',
            posterUrl: 'https://media/poster/1.webp',
            createPlayer: (_) => throw StateError('no player here'),
          ),
        ),
      ),
    );
    await tester.pump();
    final poster = tester.widget<DfNetworkImage>(find.byType(DfNetworkImage));
    expect(poster.url, 'https://media/poster/1.webp');
    expect(tester.takeException(), isNull);
  });
}
