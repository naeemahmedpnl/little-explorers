import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/features/learning/bloc/overview_cubit.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_content.dart';
import 'package:little_explorers/features/learning/presentation/world_page.dart';

import 'helpers.dart';

/// Shows a fixed overview, without repositories.
class _FixedOverview extends Cubit<OverviewState> implements OverviewCubit {
  _FixedOverview(super.initial);

  @override
  Future<void> load(String localeTag) async {}
}

Activity _activity(String id, String title) => Activity(
  id: id,
  worldId: 'alphabet_forest',
  moduleId: 'm',
  skill: 'letter_recognition',
  type: ActivityType.chooseSymbol,
  difficulty: 1,
  title: title,
  questions: letterActivity.questions,
);

void main() {
  testWidgets('finished steps show done, the next is open, later ones and modules are locked', (tester) async {
    final content = LearningContent(
      localeTag: 'en-US',
      worlds: const [
        LearningWorld(
          id: 'alphabet_forest',
          published: true,
          modules: [
            LearningModule(id: 'm1', title: 'Letter Explorer', subtitle: 's', activityIds: ['a1', 'a2', 'a3']),
            LearningModule(id: 'm2', title: 'Phonics Garden', subtitle: 's', activityIds: ['b1', 'b2']),
          ],
        ),
      ],
      activities: {
        for (final (id, title) in [
          ('a1', 'Find A'),
          ('a2', 'Find B'),
          ('a3', 'Find C'),
          ('b1', 'Sounds'),
          ('b2', 'More'),
        ])
          id: _activity(id, title),
      },
    );
    final overview = _FixedOverview(
      OverviewState(
        content: content,
        progress: const ProgressSummary(
          totalStars: 3,
          activitiesCompleted: 1,
          completedActivityIds: {'a1'},
          skills: [],
        ),
      ),
    );
    await tester.pumpWidget(
      testApp(
        BlocProvider<OverviewCubit>.value(
          value: overview,
          child: const WorldPage(worldId: 'alphabet_forest'),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Step 1: Find A, done'), findsOneWidget);
    expect(find.bySemanticsLabel('Play: Step 2: Find B'), findsOneWidget);
    expect(find.bySemanticsLabel('Step 3: Find C, Locked'), findsOneWidget);
    expect(find.bySemanticsLabel('Phonics Garden, Locked'), findsOneWidget);
  });
}
