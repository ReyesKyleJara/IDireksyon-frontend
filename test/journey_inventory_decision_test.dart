import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_view.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_journey_view.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  test(
    'preview decisions are sent to both planning and journey creation',
    () async {
      final requests = <http.Request>[];
      final auth = AuthService(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'data': planData([2], [planStep(2, 'Target')]),
            }),
            200,
          );
        }),
      )..token = 'resident';
      addTearDown(auth.dispose);
      const decisions = {'document:1': true};
      await auth.roadmapPlan([2], inventoryDecisions: decisions);
      await auth.saveJourney([2], [], inventoryDecisions: decisions);
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(
          (jsonDecode(request.body) as Map)['inventory_decisions'],
          decisions,
        );
      }
    },
  );
  testWidgets('preview offers inventory decisions in the corresponding step', (
    tester,
  ) async {
    final plan = RoadmapPlan.fromJson(
      planData(
        [2],
        [
          {
            ...planStep(1, 'Evidence', type: 'document', selected: false),
            'already_owned': true,
            'inventory_available': true,
            'inventory_decision': null,
          },
          planStep(
            2,
            'Target',
            prerequisites: [missingPrerequisite(1, type: 'document')],
          ),
        ],
      ),
    );
    bool? decision;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SuggestedJourneyView(
              plan: plan,
              onInventoryDecision: (_, value) => decision = value,
            ),
          ),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Yes, use this document'));
    await tester.tap(find.text('Yes, use this document'));
    expect(decision, isTrue);
    await tester.tap(find.text('No, do not use this document'));
    expect(decision, isFalse);
  });

  testWidgets('a confirmed preview item shows a checkmark and progress', (
    tester,
  ) async {
    final plan = RoadmapPlan.fromJson(
      planData(
        [2],
        [
          {
            ...planStep(1, 'Evidence', type: 'document', selected: false),
            'already_owned': true,
            'inventory_available': true,
            'inventory_decision': true,
          },
          planStep(2, 'Target'),
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: SuggestedJourneyView(plan: plan)),
        ),
      ),
    );
    expect(find.text('1 of 2 steps completed'), findsOneWidget);
    expect(
      find.text('Completed — using this item from Inventory.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check_rounded), findsWidgets);
  });
  for (final type in ['document', 'government_id']) {
    testWidgets('inventory confirmation offers both choices for $type', (
      tester,
    ) async {
      final plan = RoadmapPlan.fromJson(
        planData(
          [2],
          [
            {
              ...planStep(1, 'Evidence', type: type, selected: false),
              'already_owned': true,
              'inventory_available': true,
              'inventory_decision': null,
            },
            planStep(
              2,
              'Target',
              prerequisites: [missingPrerequisite(1, type: type)],
            ),
          ],
        ),
      );
      bool? decision;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActiveJourneyView(
                title: 'Target',
                steps: plan.steps,
                onInventoryDecision: (_, value) => decision = value,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Available in Inventory'), findsOneWidget);
      expect(find.text('0 of 2 completed'), findsOneWidget);
      final noun = type == 'document' ? 'document' : 'ID';
      await tester.tap(find.text('Yes, use this $noun'));
      expect(decision, isTrue);
      await tester.tap(find.text('No, do not use this $noun'));
      expect(decision, isFalse);
      expect(find.text('Locked'), findsOneWidget);
    });
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('inventory choices fit narrow screens in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final plan = RoadmapPlan.fromJson(
        planData(
          [2],
          [
            {
              ...planStep(
                1,
                'A long document name for an existing requirement',
                type: 'document',
                selected: false,
              ),
              'inventory_available': true,
              'already_owned': true,
            },
            planStep(2, 'Target'),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ActiveJourneyView(
                title: 'Target',
                steps: plan.steps,
                onInventoryDecision: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.ensureVisible(find.text('No, do not use this document'));
      expect(tester.takeException(), isNull);
    });
  }
}
