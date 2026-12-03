import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/catalog_image.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_journey_view.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_roadmap_screen.dart';

import 'fixtures/roadmap_auth.dart';

import 'package:idireksyon_frontend/models/roadmap_plan.dart';

void main() {
  late AuthService auth;
  setUpAll(() async {
    final font = FontLoader('Google Sans')
      ..addFont(rootBundle.load('assets/fonts/GoogleSans-Regular.woff2'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  late AuthService previous;
  late List<http.Request> requests;

  setUp(() {
    previous = AuthService.instance;
    requests = [];
  });
  tearDown(() {
    AuthService.instance = previous;
    auth.dispose();
  });

  Future<void> show(
    WidgetTester tester, {
    bool owned = false,
    bool blocked = false,
    double scale = 1,
    bool dark = false,
    bool additionalDisplayStep = false,
  }) async {
    final steps = [
      if (!owned)
        planStep(
          28,
          'PSA Birth Certificate',
          type: 'document',
          selected: false,
          blocked: blocked,
        ),
      if (additionalDisplayStep)
        planStep(
          99,
          'Another returned document',
          type: 'document',
          selected: false,
        ),
      planStep(
        55,
        'Philippine Passport',
        blocked: blocked,
        satisfied: owned ? 1 : 0,
        total: 1,
      ),
    ];
    auth = AuthService(
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path.contains('/requirement-preparation/')) {
          final parts = request.url.pathSegments;
          return http.Response(
            jsonEncode({
              'data': {
                'record_type': parts[parts.length - 2],
                'record_id': int.parse(parts.last),
                'items': [],
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/journeys') &&
            request.method == 'POST') {
          return http.Response(
            jsonEncode({
              'data': {
                'id': 1,
                'plan': planData([55], steps),
                'completed_step_identities': [],
              },
            }),
            201,
          );
        }
        expectSync(request.url.path, '/api/auth/roadmap-plan');
        expectSync(request.method, 'POST');
        expectSync(jsonDecode(request.body), {
          'target_government_id_ids': [55],
          'start_fresh': true,
        });
        return http.Response(
          jsonEncode({
            'data': planData([55], steps),
          }),
          200,
        );
      }),
    )..token = 'resident';
    AuthService.instance = auth;
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const SuggestedRoadmapScreen(
          targetIds: ['Philippine Passport'],
          targetCatalogIds: [55],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new build clears choices returned by an older API', (
    tester,
  ) async {
    final choice = <String, dynamic>{
      'key': 'government_id:55:set:1:group:1',
      'kind': 'requirement',
      'owner_key': 'government_id:55',
      'name': 'Supporting document',
      'selected': 'National Police Clearance',
    };
    auth = AuthService(
      client: MockClient((request) async {
        requests.add(request);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final resetting = body['resolution'] != null;
        if (resetting) {
          expect(body['resolution'], {'key': choice['key'], 'reset': true});
        } else {
          expect(body['start_fresh'], true);
        }
        return http.Response(
          jsonEncode({
            'data': {
              ...planData([55], [planStep(55, 'Target ID')]),
              'saved_choices': resetting ? [] : [choice],
            },
          }),
          200,
        );
      }),
    )..token = 'resident';
    AuthService.instance = auth;
    await tester.pumpWidget(
      const MaterialApp(
        home: SuggestedRoadmapScreen(
          targetIds: ['Target ID'],
          targetCatalogIds: [55],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(requests, hasLength(2));
    expect(find.text('Edit choices (1)'), findsNothing);
  });

  Finder step(String type, int id) =>
      find.byKey(ValueKey('suggested-step-$type-$id'));

  void noTechnicalText(WidgetTester tester) {
    final text = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data ?? '')
        .join(' ');
    expect(
      RegExp(
        r'prerequisite|verified|selected target|missing — must come first|blocked',
        caseSensitive: false,
      ).hasMatch(text),
      isFalse,
    );
    expect(find.text('Preview Guide'), findsNothing);
    expect(find.text('Preparation readiness'), findsNothing);
    expect(find.text('Overall readiness'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  }

  testWidgets(
    'Document target appears in the summary and remains the final goal',
    (tester) async {
      auth = journeyAuth();
      final plan = RoadmapPlan.fromJson({
        ...planData([], [
          planStep(28, 'PSA Birth Certificate', type: 'document'),
        ]),
        'target_document_ids': [28],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SuggestedJourneyView(plan: plan)),
        ),
      );
      expect(
        tester.widget<RoadmapGoalCard>(find.byType(RoadmapGoalCard)).title,
        'PSA Birth Certificate',
      );
      expect(
        tester
            .widget<SuggestedJourneyStep>(find.byType(SuggestedJourneyStep))
            .isGoal,
        isTrue,
      );
      noTechnicalText(tester);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'suggested sections share journey timeline styling dark=$dark',
      (tester) async {
        auth = journeyAuth();
        final plan = RoadmapPlan.fromJson({
          ...planData(
            [55],
            [
              {
                ...planStep(55, 'Philippine Passport'),
                'application_steps': [
                  {'id': 7, 'title': 'Book appointment'},
                ],
                'confirmed_preparation': [
                  {
                    'kind': 'requirement',
                    'key': 'government_id:55:set:1:group:1',
                    'group_id': 1,
                    'owner_key': 'government_id:55',
                    'name': 'Required document',
                    'preparation_status': 'satisfied',
                  },
                ],
              },
            ],
          ),
          'journey_version': 3,
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SuggestedJourneyView(plan: plan),
              ),
            ),
          ),
        );
        final section = find.byKey(
          const ValueKey('roadmap-preparation-section'),
        );
        expect(section, findsOneWidget);
        expect(
          find.descendant(
            of: section,
            matching: find.byIcon(Icons.folder_open_outlined),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: section, matching: find.byType(CircleAvatar)),
          findsNothing,
        );
        expect(find.text('Current step'), findsNothing);
        expect(find.text('Upcoming'), findsNothing);
        await tester.tap(find.text('Prepare your requirements'));
        await tester.pumpAndSettle();
        expect(find.text('Required document'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('multiple targets leave out the summary image', (tester) async {
    auth = journeyAuth();
    final plan = RoadmapPlan.fromJson(
      planData(
        [55, 56],
        [planStep(55, 'Philippine Passport'), planStep(56, 'PhilHealth ID')],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SuggestedJourneyView(plan: plan)),
      ),
    );

    expect(
      tester.widget<RoadmapGoalCard>(find.byType(RoadmapGoalCard)).showImage,
      isFalse,
    );
    expect(find.byType(CatalogImage), findsNothing);
    expect(find.text('Targets'), findsOneWidget);
  });

  testWidgets('target summary uses a dark surface in dark mode', (
    tester,
  ) async {
    await show(tester, dark: true);
    final summary = find.byType(RoadmapGoalCard);
    final surface = tester.widget<Material>(
      find.descendant(of: summary, matching: find.byType(Material)).first,
    );
    expect(surface.color, const Color(0xFF203146));
  });

  testWidgets('saved supporting choice explains why its document is planned', (
    tester,
  ) async {
    auth = journeyAuth();
    final choice = <String, dynamic>{
      'key': 'government_id:56:set:1:group:1',
      'kind': 'requirement',
      'owner_key': 'government_id:56',
      'name': 'Proof of Identity',
      'selected': 'National Police Clearance',
    };
    final plan = RoadmapPlan.fromJson({
      ...planData(
        [56],
        [
          planStep(
            36,
            'National Police Clearance',
            type: 'document',
            selected: false,
          ),
          planStep(
            56,
            'PhilSys National ID',
            prerequisites: [missingPrerequisite(36, type: 'document')],
          ),
        ],
      ),
      'saved_choices': [choice],
    });
    Map<String, dynamic>? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SuggestedJourneyView(
              plan: plan,
              onChangeChoice: (value) => changed = value,
            ),
          ),
        ),
      ),
    );

    expect(
      find.text('Chosen as a supporting option for PhilSys National ID.'),
      findsOneWidget,
    );
    expect(find.text('Edit choices (1)'), findsNothing);
    await tester.tap(find.byTooltip('Options for National Police Clearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change choice'));
    expect(changed, choice);
  });

  testWidgets(
    'encoded guide steps appear as separate cards below their target',
    (tester) async {
      auth = journeyAuth();
      final plan = RoadmapPlan.fromJson(
        planData(
          [55],
          [
            planStep(
              28,
              'PSA Birth Certificate',
              type: 'document',
              selected: false,
            ),
            {
              ...planStep(55, 'Philippine Passport'),
              'application_steps': [
                {
                  'title': 'Submit application',
                  'short_description': 'Use the DFA website.',
                  'type': 'online_action',
                },
                {
                  'title': 'Visit DFA office',
                  'short_description': 'Bring your documents.',
                  'type': 'office_visit',
                },
              ],
            },
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SuggestedJourneyView(plan: plan),
            ),
          ),
        ),
      );

      expect(find.byType(RoadmapApplicationStep), findsNothing);
      await tester.tap(step('government_id', 55));
      await tester.pumpAndSettle();
      expect(find.byType(RoadmapApplicationStep), findsNWidgets(2));
      expect(find.text('Submit application'), findsOneWidget);
      expect(find.text('Visit DFA office'), findsOneWidget);
      expect(find.text('Use the DFA website.'), findsNothing);
      expect(find.text('Bring your documents.'), findsNothing);
      expect(find.text('Preview Guide'), findsNothing);
      expect(find.text('View ID details'), findsOneWidget);
      expect(find.text('Steps for Philippine Passport'), findsNothing);
      expect(
        find.byKey(const ValueKey('substep-government_id-55-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('substep-government_id-55-2')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: step('government_id', 55),
          matching: find.byKey(const ValueKey('substep-government_id-55-1')),
        ),
        findsNothing,
      );
      expect(
        tester
            .getTopLeft(
              find.byKey(const ValueKey('substep-government_id-55-1')),
            )
            .dy,
        greaterThan(tester.getBottomLeft(step('government_id', 55)).dy),
      );
      expect(
        tester
            .widget<RoadmapApplicationStep>(
              find.byKey(const ValueKey('substep-government_id-55-1')),
            )
            .number,
        1,
      );
      expect(
        tester
            .widget<RoadmapApplicationStep>(
              find.byKey(const ValueKey('substep-government_id-55-2')),
            )
            .number,
        2,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('substep-government_id-55-1')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('substep-government_id-55-2')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(find.text('2 steps to complete'), findsOneWidget);
      expect(
        tester.widget<SuggestedJourneyStep>(step('document', 28)).number,
        1,
      );
      expect(
        tester.widget<SuggestedJourneyStep>(step('government_id', 55)).number,
        2,
      );
      await tester.tap(step('government_id', 55));
      await tester.pumpAndSettle();
      expect(find.byType(RoadmapApplicationStep), findsNothing);
    },
  );

  testWidgets(
    'missing Birth Certificate stays first and Passport is the final goal',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await show(tester);
      expect(find.text('Suggested Journey'), findsOneWidget);
      expect(
        find.textContaining('A recommended sequence for your'),
        findsOneWidget,
      );
      expect(find.text('2 steps to complete'), findsOneWidget);
      expect(
        tester.getTopLeft(step('document', 28)).dy,
        lessThan(tester.getTopLeft(step('government_id', 55)).dy),
      );
      expect(
        find.descendant(
          of: step('government_id', 55),
          matching: find.text('YOUR TARGET ID'),
        ),
        findsOneWidget,
      );
      expect(find.text('Your target'), findsNothing);
      expect(
        find.text('Suggested to get this document first.'),
        findsOneWidget,
      );
      expect(find.text('View requirements & guide'), findsNothing);
      expect(
        find.textContaining('Suggested after the steps above'),
        findsNothing,
      );
      expect(find.textContaining('Listed processing time:'), findsNothing);
      final view = tester.widget<SuggestedJourneyView>(
        find.byType(SuggestedJourneyView),
      );
      expect(view.plan.steps.map((row) => row.id), [28, 55]);
      expect(requests, hasLength(1));
      noTechnicalText(tester);
    },
  );

  testWidgets(
    'owned Birth Certificate stays absent and Passport is the next step',
    (tester) async {
      await show(tester, owned: true);
      expect(find.text('PSA Birth Certificate'), findsNothing);
      expect(step('document', 28), findsNothing);
      expect(step('government_id', 55), findsOneWidget);
      expect(find.text('1 step to complete'), findsOneWidget);
      expect(find.byType(SuggestedJourneyStep), findsOneWidget);
      expect(find.text('View Guide'), findsNothing);
      noTechnicalText(tester);
    },
  );

  testWidgets(
    'additional server steps fit the same timeline without local sequencing',
    (tester) async {
      await show(tester, additionalDisplayStep: true);
      expect(find.text('3 steps to complete'), findsOneWidget);
      final view = tester.widget<SuggestedJourneyView>(
        find.byType(SuggestedJourneyView),
      );
      expect(view.plan.steps.map((row) => row.id), [28, 99, 55]);
      expect(find.byType(SuggestedJourneyStep), findsNWidgets(3));
    },
  );

  testWidgets(
    'setup cards stay above a consecutive actionable timeline before and after resolution',
    (tester) async {
      auth = journeyAuth();
      final callbacks = <String>[];
      Map<String, dynamic> setup(int id) => {
        ...planStep(
          id,
          'Choose request path $id',
          type: 'unresolved_requirement',
          selected: false,
        ),
        'kind': 'path',
        'resolution_key': 'document:$id:path',
        'message': 'Select your request path.',
        'suggestions': <Map<String, dynamic>>[],
      };
      final requirement = {
        ...planStep(
          12,
          'Valid ID / Supporting Document',
          type: 'unresolved_requirement',
          selected: false,
        ),
        'kind': 'requirement',
        'resolution_key': 'government_id:55:set:22:group:12',
        'message': 'You still need at least one accepted option.',
        'suggestions': [
          {
            'type': 'document',
            'id': 4,
            'name': 'Accepted document',
            'way_id': 8,
          },
        ],
      };
      final rows = [
        setup(28),
        planStep(
          28,
          'PSA Birth Certificate',
          type: 'document',
          selected: false,
        ),
        setup(56),
        requirement,
        planStep(55, 'Philippine Passport'),
        setup(99),
      ];

      Future<void> render(List<Map<String, dynamic>> rows) async {
        final plan = RoadmapPlan.fromJson(planData([55], rows));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SuggestedJourneyView(
                  plan: plan,
                  onResolve: (step) => callbacks.add(step.identity),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          plan.steps.map((step) => step.name),
          rows.map((row) => row['name']),
        );
        expect(find.text('3 steps to complete'), findsOneWidget);
        for (final id in [28, 56, 99]) {
          final card = find.byKey(ValueKey('document:$id:path'));
          expect(tester.widget<JourneyResolutionCard>(card).number, isNull);
          expect(
            tester.getTopLeft(card).dy,
            lessThan(tester.getTopLeft(find.text('Your next steps')).dy),
          );
          for (final number in ['1', '2', '3']) {
            expect(
              find.descendant(of: card, matching: find.text(number)),
              findsNothing,
            );
          }
        }
        for (final number in ['1', '2', '3']) {
          expect(find.text(number), findsOneWidget);
        }
        expect(find.text('4'), findsNothing);
        expect(
          tester.widget<SuggestedJourneyStep>(step('document', 28)).number,
          1,
        );
        final goal = tester.widget<SuggestedJourneyStep>(
          step('government_id', 55),
        );
        expect(goal.number, 3);
        expect(goal.isLast, isTrue);
        expect(goal.earlierSteps, 2);
      }

      await render(rows);
      final pending = find.byKey(
        ValueKey(requirement['resolution_key'] as String),
      );
      expect(tester.widget<JourneyResolutionCard>(pending).number, 2);
      expect(
        find.descendant(of: pending, matching: find.text('2')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(step('document', 28)).dy,
        lessThan(tester.getTopLeft(pending).dy),
      );
      expect(
        tester.getTopLeft(pending).dy,
        lessThan(tester.getTopLeft(step('government_id', 55)).dy),
      );
      final options = find.descendant(
        of: pending,
        matching: find.text('See Suggested Options'),
      );
      await tester.ensureVisible(options);
      await tester.tap(options);
      expect(callbacks, [requirement['resolution_key']]);

      await render([
        for (final row in rows)
          if (identical(row, requirement))
            planStep(56, 'PhilSys National ID', selected: false)
          else
            row,
      ]);
      expect(find.text('Valid ID / Supporting Document'), findsNothing);
      expect(
        tester.widget<SuggestedJourneyStep>(step('government_id', 56)).number,
        2,
      );
      expect(
        find.descendant(
          of: step('government_id', 56),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('fallback summary counts its displayed target step', (
    tester,
  ) async {
    auth = journeyAuth();
    await tester.pumpWidget(const MaterialApp(home: SuggestedRoadmapScreen()));
    expect(find.text('1 step to complete'), findsOneWidget);
    expect(
      tester
          .widget<SuggestedJourneyStep>(find.byType(SuggestedJourneyStep))
          .number,
      1,
    );
  });

  testWidgets('steps needing attention remain visible and prevent starting', (
    tester,
  ) async {
    await show(tester, blocked: true);
    expect(step('document', 28), findsOneWidget);
    expect(
      find.text(
        'Please check the requirements with the issuing office before starting this Journey.',
      ),
      findsOneWidget,
    );
    final action = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Confirm Suggested Journey'),
    );
    expect(action.onPressed, isNull);
    noTechnicalText(tester);
  });

  testWidgets('tapping a document card opens the exact returned record', (
    tester,
  ) async {
    await http.runWithClient(
      () async {
        await show(tester);
        final document = step('document', 28);
        expect(
          find.descendant(of: document, matching: find.text('View Guide')),
          findsNothing,
        );
        await tester.ensureVisible(document);
        await tester.pumpAndSettle();
        await tester.tap(document);
        await tester.pumpAndSettle();
        final detail = tester.widget<IdDetailsScreen>(
          find.byType(IdDetailsScreen),
        );
        expect(detail.governmentId, 28);
        expect(detail.recordType, 'document');
        expect(tester.takeException(), isNull);
      },
      () => MockClient((request) async {
        expectSync(request.url.path, '/api/documents/28');
        return http.Response(
          '{"data":{"id":28,"record_type":"document","name":"PSA Birth Certificate"}}',
          200,
        );
      }),
    );
  });

  testWidgets('tapping the target card opens its ID Details', (tester) async {
    await http.runWithClient(
      () async {
        await show(tester, owned: true);
        final target = step('government_id', 55);
        expect(
          find.descendant(of: target, matching: find.text('View Guide')),
          findsNothing,
        );
        await tester.tap(target);
        await tester.pumpAndSettle();
        final detail = tester.widget<IdDetailsScreen>(
          find.byType(IdDetailsScreen),
        );
        expect(detail.governmentId, 55);
        expect(detail.recordType, 'government_id');
        expect(tester.takeException(), isNull);
      },
      () => MockClient((request) async {
        expectSync(request.url.path, '/api/ids/55');
        return http.Response(
          '{"data":{"id":55,"record_type":"government_id","name":"Philippine Passport"}}',
          200,
        );
      }),
    );
  });

  testWidgets(
    'Confirm Suggested Journey keeps the existing journey-loading action',
    (tester) async {
      await show(tester, owned: true);
      await tester.ensureVisible(find.text('Confirm Suggested Journey'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Suggested Journey'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final loading = tester.widget<JourneyLoadingScreen>(
        find.byType(JourneyLoadingScreen),
      );
      expect(loading.journey!.targetCatalogIds, [55]);
      expect(loading.journey!.targetIds, ['Philippine Passport']);
      expect(requests.where((request) => request.method == 'PUT'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final size in [const Size(320, 640), const Size(844, 390)]) {
    for (final dark in [false, true]) {
      testWidgets('journey fits $size at large text dark=$dark', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await show(tester, scale: 2, dark: dark);
        await tester.scrollUntilVisible(
          find.text('Confirm Suggested Journey').hitTestable(),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Confirm Suggested Journey').hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        noTechnicalText(tester);
      });
    }
  }
}
