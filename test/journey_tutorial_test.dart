import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/roadmap/journey_tutorial.dart';
import 'package:idireksyon_frontend/features/roadmap/roadmap_screen.dart';

import 'fixtures/roadmap_auth.dart';

IdJourney journey({bool completed = false}) => IdJourney.fromJson({
  'id': 1,
  'plan': planData([1], [planStep(1, 'Passport')]),
  'completed_step_identities': completed ? ['government_id:1'] : <String>[],
  'completed_at': completed ? '2026-01-05T04:00:00Z' : null,
});

void main() {
  test('an interrupted journey tutorial does not automatically restart', () async {
    SharedPreferences.setMockInitialValues({});
    final first = JourneyTutorial('interrupted');
    await first.startIfNeeded();
    expect(first.active, isTrue);
    first.dispose();
    final later = JourneyTutorial('interrupted');
    await later.startIfNeeded();
    expect(later.active, isFalse);
    later.dispose();
  });
  test(
    'resume and skip are stored separately from the Home tutorial',
    () async {
      SharedPreferences.setMockInitialValues({});
      final tutorial = JourneyTutorial('resident');
      await tutorial.startIfNeeded();
      expect(tutorial.active, isTrue);
      await tutorial.resumeAfterCreation();
      tutorial.dispose();
      final resumed = JourneyTutorial('resident');
      await resumed.startIfNeeded();
      expect(resumed.active, isTrue);
      await resumed.finish();
      final later = JourneyTutorial('resident');
      await later.startIfNeeded();
      expect(later.active, isFalse);
      later.start();
      expect(later.active, isTrue);
      resumed.dispose();
      later.dispose();
    },
  );

  testWidgets(
    'new journey guide introduces the build action and can be skipped',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tutorial = JourneyTutorial('new')..start();
      addTearDown(tutorial.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RoadmapScreen(tutorial: tutorial)),
        ),
      );
      expect(
        find.textContaining('Build My ID Journey to choose your goal'),
        findsOneWidget,
      );
      expect(find.text('Build My ID Journey'), findsOneWidget);
      await tester.tap(find.text('Skip tutorial'));
      await tester.pumpAndSettle();
      expect(tutorial.active, isFalse);
      expect(find.text('Build My ID Journey'), findsOneWidget);
    },
  );

  testWidgets('completed-only guide does not alter progress', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final tutorial = JourneyTutorial('completed')..start();
    final saved = journey(completed: true);
    addTearDown(tutorial.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: tutorial,
            builder: (context, _) =>
                ActiveJourneyScreen(journeys: [saved], tutorial: tutorial),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Your completed journeys are listed here'),
      findsOneWidget,
    );
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.textContaining('To plan another ID'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(tutorial.active, isFalse);
    expect(saved.isCompleted, isTrue);
  });

  testWidgets(
    'existing journey guide explains progress without completing steps',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tutorial = JourneyTutorial('existing')..start();
      final saved = journey();
      addTearDown(tutorial.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedBuilder(
              animation: tutorial,
              builder: (context, _) =>
                  ActiveJourneyScreen(journeys: [saved], tutorial: tutorial),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('completed steps out of the total'),
        findsOneWidget,
      );
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No step guide is available'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();
      }
      expect(tutorial.step, 3);
      await tester.ensureVisible(find.byTooltip('ID Journey options'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('ID Journey options'));
      await tester.pumpAndSettle();
      expect(tutorial.step, 4);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.textContaining('You do not need to mark it received'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('You do not need to mark it received'),
        findsOneWidget,
      );
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(tutorial.active, isFalse);
      expect(saved.completedStepIdentities, isEmpty);
    },
  );

  testWidgets('existing guide advances only after opening a step', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final tutorial = JourneyTutorial('guide')..start();
    final saved = IdJourney.fromJson({
      'id': 1,
      'plan': planData(
        [1],
        [
          {
            ...planStep(1, 'Passport'),
            'journey_path': <String, dynamic>{},
            'application_steps': [
              {'id': 1, 'title': 'Prepare documents'},
            ],
          },
        ],
      ),
      'completed_step_identities': <String>[],
    });
    addTearDown(tutorial.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnimatedBuilder(
            animation: tutorial,
            builder: (context, _) =>
                ActiveJourneyScreen(journeys: [saved], tutorial: tutorial),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 1);
    expect(find.text('Got it'), findsNothing);
    final target = find.text('Passport').last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(tutorial.step, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tutorial.step, 2);
    expect(saved.completedStepIdentities, isEmpty);
  });
}
