import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_view.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';

import 'fixtures/roadmap_auth.dart';

RoadmapPlan samplePlan() => RoadmapPlan.fromJson(
  planData(
    [4],
    [
      planStep(
        1,
        'Supporting document',
        type: 'document',
        selected: false,
        satisfied: 1,
        total: 1,
      ),
      planStep(
        2,
        'Supporting ID',
        selected: false,
        prerequisites: [missingPrerequisite(1, type: 'document')],
      ),
      planStep(
        3,
        'Another document',
        type: 'document',
        selected: false,
        prerequisites: [missingPrerequisite(2)],
      ),
      planStep(
        4,
        'Target ID',
        prerequisites: [
          missingPrerequisite(3, type: 'document'),
          missingPrerequisite(1, type: 'document'),
        ],
      ),
    ],
  ),
);

void main() {
  testWidgets('optional request methods expose separately trackable steps', (tester) async {
    final target = {
      ...planStep(4, 'Certificate', type: 'document'),
      'request_method_guides': [
        {'id': 8, 'label': 'Online', 'steps': [{'id': 20, 'title': 'Order online'}]},
        {'id': 9, 'label': 'Walk-in', 'steps': [{'id': 21, 'title': 'Visit office'}]},
      ],
    };
    final plan = RoadmapPlan.fromJson({...planData([], [target]), 'target_document_ids': [4]});
    String? saved;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ActiveJourneyView(
      title: 'Certificate', steps: plan.steps,
      onGuideCompletion: (identity, completed) async { saved = identity; return true; },
    )))));
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Walk-in'), findsOneWidget);
    await tester.ensureVisible(find.text('Online'));
    await tester.tap(find.text('Online'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order online'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as Completed'));
    await tester.pumpAndSettle();
    expect(saved, 'document:4:method:8:guide:20');
  });
  testWidgets('shows tracked supporting ID steps and counts their progress', (tester) async {
    final support = {
      ...planStep(2, 'Supporting ID', selected: false),
      'track_supporting_guide': true,
      'application_steps': [
        {'id': 20, 'title': 'Prepare supporting ID'},
        {'id': 21, 'title': 'Visit supporting ID office'},
      ],
    };
    final plan = RoadmapPlan.fromJson(planData([4], [support, planStep(4, 'Target ID')]));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ActiveJourneyView(
      title: 'Target ID', steps: plan.steps, completedStepIdentities: const {'government_id:2:guide:20'},
    )))));
    expect(find.text('Get Supporting ID'), findsOneWidget);
    expect(find.text('Prepare supporting ID'), findsOneWidget);
    expect(find.text('Visit supporting ID office'), findsOneWidget);
    expect(find.text('1 of 3 completed'), findsOneWidget);
  });
  testWidgets('shows individual target guide steps and opens their details', (
    tester,
  ) async {
    final row = planStep(4, 'Target ID');
    row['application_steps'] = [
      {
        'id': 10,
        'title': 'Book appointment',
        'short_description': 'Use the official site.',
        'blocks': <dynamic>[],
      },
      {'id': 11, 'title': 'Visit the office', 'blocks': <dynamic>[]},
    ];
    final plan = RoadmapPlan.fromJson(planData([4], [row]));
    String? savedIdentity;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ActiveJourneyView(
              title: 'Target ID',
              steps: plan.steps,
              onGuideCompletion: (identity, completed) async {
                savedIdentity = identity;
                return true;
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('Book appointment'), findsOneWidget);
    expect(find.text('Visit the office'), findsOneWidget);
    expect(find.text('Check your requirements'), findsOneWidget);
    expect(find.text('Apply for Target ID'), findsOneWidget);
    await tester.tap(find.text('Book appointment'));
    await tester.pumpAndSettle();
    expect(find.text('Use the official site.'), findsOneWidget);
    await tester.tap(find.text('Mark as Completed'));
    await tester.pumpAndSettle();
    expect(savedIdentity, 'government_id:4:guide:10');
  });
  for (final completed in [0, 1, 2, 4]) {
    testWidgets(
      '$completed explicit completions determine progress independently of readiness',
      (tester) async {
        final plan = samplePlan();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ActiveJourneyView(
                  title: 'Target ID',
                  steps: plan.steps,
                  completedStepIdentities: plan.steps
                      .take(completed)
                      .map((step) => step.identity)
                      .toSet(),
                ),
              ),
            ),
          ),
        );
        expect(find.text('${completed * 25}%'), findsOneWidget);
        expect(find.text('$completed of 4 completed'), findsOneWidget);
        expect(find.text('Completed'), findsNWidgets(completed));
        expect(
          find.text('Pending'),
          completed == 4 ? findsNothing : findsOneWidget,
        );
        expect(
          find.text('Locked'),
          findsNWidgets(completed == 4 ? 0 : 3 - completed),
        );
        for (final step in plan.steps) {
          expect(
            find.text(step.name),
            step.id == 4 ? findsNWidgets(2) : findsOneWidget,
          );
        }
        expect(find.text('Target'), findsOneWidget);
        expect(find.textContaining('Readiness'), findsNothing);
        expect(find.textContaining('verified'), findsNothing);
      },
    );
  }

  testWidgets(
    'confirmed snapshot keeps all steps without recalculating or updating Inventory',
    (tester) async {
      final original = AuthService.instance;
      final calls = <http.Request>[];
      AuthService.instance = AuthService(
        client: MockClient((request) async {
          calls.add(request);
          return http.Response('{}', 500);
        }),
      );
      addTearDown(() {
        AuthService.instance.dispose();
        AuthService.instance = original;
      });
      final journey = IdJourney(
        targetIds: ['Target ID'],
        targetCatalogIds: [4],
        confirmedPlan: samplePlan(),
        progress: 1,
        ownedItems: ['Supporting document'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ActiveJourneyScreen(journeys: [journey])),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0 of 4 completed'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Locked'), findsNWidgets(3));
      expect(find.text('Manage Inventory'), findsNothing);
      expect(find.text('Your next steps'), findsNothing);
      expect(journey.completedStepIdentities, isEmpty);
      expect(journey.minimized, isFalse);
      expect(calls, isEmpty);
    },
  );

  for (final type in ['document', 'government_id']) {
    testWidgets('$type step opens the existing typed catalog guide', (
      tester,
    ) async {
      await http.runWithClient(
        () async {
          final plan = samplePlan();
          final step = plan.steps.firstWhere((step) => step.type == type);
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: ActiveJourneyView(
                    title: 'Target ID',
                    steps: plan.steps,
                  ),
                ),
              ),
            ),
          );
          await tester.ensureVisible(find.text(step.name));
          await tester.tap(find.text(step.name));
          await tester.pumpAndSettle();
          final page = tester.widget<IdDetailsScreen>(
            find.byType(IdDetailsScreen),
          );
          expect(page.recordType, type);
          expect(page.governmentId, step.id);
        },
        () => MockClient(
          (request) async => http.Response(
            jsonEncode({
              'data': {'id': 1, 'name': 'Guide'},
            }),
            200,
          ),
        ),
      );
    });
  }

  testWidgets('unresolved future steps remain visible', (tester) async {
    final step = RoadmapPlanStep.fromJson({
      ...planStep(9, 'Choose supporting proof', type: 'unresolved_requirement'),
      'resolution_key': 'requirement:9',
      'kind': 'requirement',
      'message': 'Choose supporting proof.',
      'suggestions': [],
      'manual_preparation': true,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ActiveJourneyView(
              title: 'Target ID',
              steps: [samplePlan().steps.first, step, samplePlan().steps.last],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Choose supporting proof'), findsOneWidget);
    expect(find.textContaining('yourself'), findsOneWidget);
    expect(find.text('Pending'), findsNWidgets(2));
    expect(find.text('Locked'), findsOneWidget);
  });
}
