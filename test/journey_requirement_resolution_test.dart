import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/widgets/catalog_image.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_view.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/roadmap_plan_panel.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_journey_view.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_options_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_roadmap_screen.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';

import 'fixtures/roadmap_auth.dart';

Map<String, dynamic> unresolved({bool path = false, bool empty = false}) => {
  ...planStep(
    12,
    path ? 'Choose application requirements' : 'Valid ID / Supporting ID',
    type: 'unresolved_requirement',
    selected: false,
  ),
  'resolution_key': path
      ? 'government_id:1:path'
      : 'government_id:1:set:3:group:12',
  'kind': path ? 'path' : 'requirement',
  'owner_key': 'government_id:1',
  'manual_preparation': empty && !path,
  'message': path
      ? 'Select the application and applicant path that applies to you.'
      : 'You still need at least one accepted option.',
  'suggestions': empty
      ? []
      : [
          if (path)
            {
              'set_id': 3,
              'name': 'Adult first-time requirements',
              'needs_review': false,
            }
          else
            {
              'type': 'document',
              'id': 4,
              'name': 'Accepted document',
              'way_id': 8,
            },
        ],
};

void main() {
  testWidgets('conditional context and missing instructions remain visible', (
    tester,
  ) async {
    final data = {
      ...unresolved(empty: true),
      'name': 'Civil registry copy',
      'condition_label': 'If the original certificate cannot be read',
      'condition_needs_review': false,
      'accepted_ways': [
        {
          'way_id': 8,
          'required_count': 1,
          'items': [
            {'item_id': 91, 'type': 'custom', 'name': 'Civil registry copy'},
          ],
        },
      ],
    };
    final plan = RoadmapPlan.fromJson(
      planData([1], [data, planStep(1, 'Target')]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SuggestedOptionsScreen(plan: plan, step: plan.steps.first),
      ),
    );
    expect(find.text('Why this is conditional'), findsOneWidget);
    expect(
      find.text(
        'This requirement applies when: If the original certificate cannot be read',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'No additional instructions are available. Check with the issuing office for details.',
      ),
      findsOneWidget,
    );
    expect(find.text('Change applicability answer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'conditional document shows request methods and saves applicability only',
    (tester) async {
      final data = {
        ...unresolved(),
        'name': 'Conditional certificate',
        'condition_needs_review': true,
        'condition_label': 'When the original cannot be read.',
        'suggestions': [],
        'accepted_ways': [
          {
            'way_id': 8,
            'required_count': 1,
            'items': [
              {
                'item_id': 91,
                'type': 'document',
                'document_id': 25,
                'name': 'Conditional certificate',
                'submission_label': 'Original',
                'can_confirm': false,
              },
            ],
          },
        ],
      };
      final plan = RoadmapPlan.fromJson(
        planData([1], [data, planStep(1, 'Target')]),
      );
      Map<String, dynamic>? result;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () async =>
                        result = await Navigator.push<Map<String, dynamic>>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SuggestedOptionsScreen(
                              plan: plan,
                              step: plan.steps.first,
                            ),
                          ),
                        ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          expect(find.text('Ways to Request'), findsOneWidget);
          expect(find.text('Original'), findsOneWidget);
          expect(
            find.text('When the original cannot be read.'),
            findsOneWidget,
          );
          expect(find.text('Why this is conditional'), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Continue'),
                )
                .onPressed,
            isNull,
          );
          await tester.tap(find.text('Online request'));
          await tester.pumpAndSettle();
          expect(result, isNull);
          await tester.ensureVisible(find.text('Yes, this applies to me.'));
          await tester.tap(find.text('Yes, this applies to me.'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Continue'));
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          expect(result, {'applies': true});
        },
        () => MockClient(
          (request) async => http.Response(
            jsonEncode({
              'data': request.url.path.endsWith('/documents/25')
                  ? {
                      'id': 25,
                      'name': 'Conditional certificate',
                      'request_paths': [
                        {
                          'id': 4,
                          'label': 'Online request',
                          'is_request_method': true,
                          'channel': 'online',
                        },
                      ],
                    }
                  : [],
            }),
            200,
          ),
        ),
      );
    },
  );

  for (final copyFirst in [false, true]) {
    testWidgets(
      'saves with pending decisions and prepares evidence in Active Journey, copy first=$copyFirst',
      (tester) async {
        var way = 0;
        bool? copy;
        var qualified = false;
        var saved = false;
        final actions = <Map<String, dynamic>>[];
        const key = 'government_id:1:set:3:group:12';
        const certificate = 'Civil registry certificate';
        const customId = 'ID with a photo and signature';

        Map<String, dynamic> plan() {
          final combined = [
            {
              'item_id': 90,
              'type': 'document',
              'document_id': 25,
              'name': certificate,
              'submission_label': 'Original and photocopy',
              'requestable_copy': true,
              'request_guide': {'record_type': 'document', 'record_id': 25},
              'copy_answer': copy,
              'can_confirm': true,
              'confirmed': copy == true,
              'required_in_combination': true,
            },
            {
              'item_id': 91,
              'type': 'custom',
              'name': customId,
              'can_confirm': true,
              'confirmed': qualified,
              'required_in_combination': true,
            },
          ];
          final travel = [
            {
              'item_id': 92,
              'type': 'government_id',
              'government_id_id': 28,
              'name': 'Passport',
              'required_in_combination': true,
            },
          ];
          final complete = way == 8 && copy == true && qualified;
          final group = {
            ...unresolved(),
            'key': key,
            'group_id': 12,
            'name': 'Proof of identity',
            'suggestions': [],
            'preparation_status': complete ? 'satisfied' : 'pending',
            'alternative_selected': way != 0,
            'selected_way_id': way == 0 ? null : way,
            'recommended_way_id': 8,
            'decision_reason': way == 0
                ? 'alternative'
                : (way == 8 && copy == null ? 'required_copy' : null),
            'required_count': way == 8 ? 2 : 1,
            'prepared_count': way == 8
                ? (copy == true ? 1 : 0) + (qualified ? 1 : 0)
                : 0,
            'preparation_items': way == 8 ? combined : (way == 9 ? travel : []),
            'accepted_ways': [
              {
                'way_id': 8,
                'required_count': 2,
                'items': combined,
                'qualification_label': 'Bring a photo and signature ID.',
                'qualification_scope': 'every',
              },
              {'way_id': 9, 'required_count': 1, 'items': travel},
            ],
          };
          return {
            ...planData(
              [1],
              [
                if (!complete) group,
                {
                  ...planStep(1, 'Test target'),
                  'journey_version': 3,
                  'confirmed_preparation': [if (complete) group],
                },
              ],
            ),
            'journey_version': 3,
            'planning_ready': way == 9 || (way == 8 && copy != null),
          };
        }

        Map<String, dynamic> journey() => {
          'id': 1,
          'plan': plan(),
          'completed_step_identities': <String>[],
        };

        final previous = AuthService.instance;
        final auth = AuthService(
          baseUrl: 'http://localhost:8000/api',
          client: MockClient((request) async {
            final path = request.url.path;
            if (path.endsWith('/journeys') && request.method == 'GET') {
              return http.Response(
                jsonEncode({
                  'data': [if (saved) journey()],
                }),
                200,
              );
            }
            final body = jsonDecode(request.body) as Map;
            final resolution = body['resolution'] as Map?;
            if (resolution != null) {
              actions.add(Map<String, dynamic>.from(resolution));
              if (resolution['choose_way'] == true) {
                way = resolution['way_id'] as int;
                copy = null;
                qualified = false;
              } else if (resolution.containsKey('has_required_copy')) {
                copy = resolution['has_required_copy'] as bool;
              } else if (resolution['item_id'] == 91) {
                qualified = resolution['qualifies'] == true;
              }
            }
            if (path.endsWith('/journeys')) saved = true;
            return http.Response(
              jsonEncode({
                'data':
                    path.endsWith('/journeys') || path.endsWith('/resolution')
                    ? journey()
                    : plan(),
              }),
              path.endsWith('/journeys') ? 201 : 200,
            );
          }),
        )..token = 'resident-test-token';
        AuthService.instance = auth;
        addTearDown(() {
          AuthService.instance = previous;
          auth.dispose();
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: SuggestedRoadmapScreen(
              targetIds: ['Test target'],
              targetCatalogIds: [1],
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tapText(String label) async {
          final hit = find.text(label).first;
          await tester.ensureVisible(hit);
          await tester.pumpAndSettle();
          await tester.tap(hit);
          await tester.pumpAndSettle();
        }

        Future<void> expandPreparation(String text) async {
          if (find.text(text).evaluate().isEmpty) {
            await tapText('Prepare your requirements');
          }
        }

        bool canSave() =>
            tester
                .widget<ElevatedButton>(
                  find.widgetWithText(
                    ElevatedButton,
                    'Confirm Suggested Journey',
                  ),
                )
                .onPressed !=
            null;

        Future<void> answerCopy(bool hasCopy) => http.runWithClient(
          () async {
            await expandPreparation(certificate);
            await tapText(certificate);
            expect(find.text('Original and photocopy'), findsOneWidget);
            expect(find.text('See how to request'), findsNothing);
            expect(
              find.text('A copy of a civil registry record.'),
              findsOneWidget,
            );
            expect(find.text('About this requirement'), findsNothing);
            expect(find.text('Ways to Request'), findsOneWidget);
            expect(
              tester.getTopLeft(find.text('Ways to Request')).dy,
              lessThan(
                tester
                    .getTopLeft(find.text('Yes, I have the required copy'))
                    .dy,
              ),
            );
            expect(
              tester.getTopLeft(find.text('Yes, I have the required copy')).dy,
              lessThan(
                tester.getTopLeft(find.text('View Details in Directory')).dy,
              ),
            );
            expect(find.text('Online request portal'), findsOneWidget);
            expect(find.text('Request at an outlet'), findsOneWidget);
            expect(find.text('Add to Journey'), findsNothing);
            final actionCount = actions.length;
            await tapText('Online request portal');
            expect(
              find.text('Submit the official request form.'),
              findsOneWidget,
            );
            expect(find.byType(IdDetailsScreen), findsNothing);
            expect(actions, hasLength(actionCount));
            await tapText('View Details in Directory');
            final details = tester.widget<IdDetailsScreen>(
              find.byType(IdDetailsScreen),
            );
            expect(details.governmentId, 25);
            expect(details.recordType, 'document');
            expect(details.showRequestMethodsFirst, isFalse);
            tester.state<NavigatorState>(find.byType(Navigator).first).pop();
            await tester.pumpAndSettle();
            expect(actions, hasLength(actionCount));
            await tapText(
              hasCopy
                  ? 'Yes, I have the required copy'
                  : 'No, I need to request a copy',
            );
            if (hasCopy) await tapText('Confirm it qualifies');
            expect(actions.last, {
              'key': key,
              'item_id': 90,
              'way_id': 8,
              'has_required_copy': hasCopy,
              if (hasCopy) 'qualifies': true,
            });
          },
          () => MockClient((request) async {
            final data = request.url.path.endsWith('/documents/25')
                ? {
                    'id': 25,
                    'name': certificate,
                    'description': 'A copy of a civil registry record.',
                    'request_paths': [
                      {
                        'id': 11,
                        'label': 'Online request portal',
                        'channel': 'online',
                        'is_request_method': true,
                        'application_guide_text':
                            'Submit the official request form.',
                      },
                      {
                        'id': 12,
                        'label': 'Request at an outlet',
                        'channel': 'outlet',
                        'is_request_method': true,
                      },
                    ],
                  }
                : [];
            return http.Response(jsonEncode({'data': data}), 200);
          }),
        );

        Future<void> confirmId() async {
          await expandPreparation(customId);
          await tapText(customId);
          await tapText('I have this');
          await tapText('Confirm it qualifies');
          expect(actions.last, {
            'key': key,
            'item_id': 91,
            'way_id': 8,
            'qualifies': true,
          });
        }

        Future<void> chooseCombination() async {
          await expandPreparation('Proof of identity');
          await tapText('Proof of identity');
          expect(
            find.text('All items in this option are required.'),
            findsOneWidget,
          );
          await tapText('Choose option 1');
          expect(actions.last, {'key': key, 'choose_way': true, 'way_id': 8});
          expect(find.text('0 of 2 prepared'), findsOneWidget);
        }

        expect(canSave(), isTrue);
        if (copyFirst) {
          await chooseCombination();
          expect(canSave(), isTrue);
        }

        await tapText('Confirm Suggested Journey');
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.byType(ActiveJourneyScreen), findsOneWidget);
        if (copyFirst) {
          expect(find.text('0 of 2 prepared'), findsOneWidget);
          await answerCopy(true);
          expect(find.text('1 of 2 prepared'), findsOneWidget);
          await confirmId();
        } else {
          await chooseCombination();
          await confirmId();
          expect(find.text('1 of 2 prepared'), findsOneWidget);
          await answerCopy(false);
          expect(find.text('1 of 2 prepared'), findsOneWidget);
          expect(find.text('Apply for $certificate'), findsNothing);
          await answerCopy(true);
        }
        expect(find.text('2 of 2 prepared'), findsOneWidget);

        // Recreate Active Journey from a fresh account GET, as on app reopening.
        final restored = IdJourney.fromJson((await auth.getJourneys()).single);
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey('reopened-app'),
            home: Scaffold(
              body: ActiveJourneyScreen(
                journeys: [restored],
                initialJourney: restored,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 of 2 prepared'), findsOneWidget);
        await expandPreparation(certificate);
        await tapText(certificate);
        await tapText('Undo');
        expect(actions.last, {
          'key': key,
          'item_id': 90,
          'way_id': 8,
          'has_required_copy': false,
        });
        expect(find.text('1 of 2 prepared'), findsOneWidget);

        await expandPreparation('Review alternative for Proof of identity');
        await tapText('Review alternative for Proof of identity');
        await tapText('Change alternative');
        await tapText('Choose option 2');
        expect(actions.last, {'key': key, 'choose_way': true, 'way_id': 9});
        await expandPreparation('Passport');
        expect(find.text('Passport'), findsOneWidget);
        expect(find.text(certificate), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final dark in [false, true]) {
    testWidgets(
      'linked option opens typed details while actions confirm dark=$dark',
      (tester) async {
        final data = {
          ...unresolved(),
          'suggestions': [
            {
              'type': 'document',
              'id': 25,
              'name': 'Civil document',
              'way_id': 8,
            },
          ],
          'accepted_ways': [
            {
              'way_id': 8,
              'required_count': 1,
              'items': [
                {
                  'item_id': 91,
                  'type': 'document',
                  'document_id': 25,
                  'name': 'Civil document',
                  'submission_label': 'Original',
                },
                {
                  'item_id': 92,
                  'type': 'custom',
                  'name': 'School ID',
                  'can_confirm': true,
                },
              ],
            },
          ],
        };
        final plan = RoadmapPlan.fromJson(
          planData([1], [data, planStep(1, 'Target')]),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: SuggestedOptionsScreen(plan: plan, step: plan.steps.first),
          ),
        );
        expect(find.text('Choose 1 item to use'), findsOneWidget);
        expect(
          find.text('Select one accepted ID or document for this requirement.'),
          findsOneWidget,
        );
        expect(find.text('2 accepted options'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Choose 1 item to use')).dy,
          lessThan(tester.getTopLeft(find.text('2 accepted options')).dy),
        );
        expect(find.text('See how to request'), findsNothing);
        await tester.tap(find.text('View Details in Directory'));
        await tester.pumpAndSettle();
        final details = tester.widget<IdDetailsScreen>(
          find.byType(IdDetailsScreen),
        );
        expect(details.governmentId, 25);
        expect(details.recordType, 'document');
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(find.text('Civil document'), findsOneWidget);
        await tester.tap(find.text('School ID'));
        await tester.pump();
        expect(find.byType(IdDetailsScreen), findsNothing);
        await tester.tap(find.text('Civil document'));
        await tester.pump();
        await tester.tap(find.text('Add to Journey'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(IdDetailsScreen), findsNothing);
      },
    );
  }

  testWidgets('accepted items and acquisitions share one list using IDs', (
    tester,
  ) async {
    final data = {
      ...unresolved(),
      'suggestions': [
        {
          'type': 'government_id',
          'id': 1,
          'name': 'Guided ID',
          'way_id': 8,
          'recommended': true,
        },
      ],
      'accepted_ways': [
        {
          'way_id': 8,
          'required_count': 1,
          'items': [
            for (var i = 1; i <= 18; i++)
              {
                'item_id': i,
                'type': 'government_id',
                'government_id_id': i,
                'name': i == 1 ? 'Guided ID' : 'Accepted $i',
                'already_owned': i == 2,
                'can_confirm': i == 2,
              },
          ],
        },
      ],
    };
    final plan = RoadmapPlan.fromJson(
      planData([1], [data, planStep(1, 'Target')]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SuggestedOptionsScreen(plan: plan, step: plan.steps.first),
      ),
    );
    expect(find.text('Guided ID'), findsOneWidget);
    expect(find.text('Accepted 18'), findsOneWidget);
    expect(find.text('Suggested acquisitions'), findsNothing);
    expect(find.text('In My IDs & Docs'), findsOneWidget);
    expect(find.text('Choose an option'), findsOneWidget);
    await tester.tap(find.text('Guided ID'));
    await tester.pump();
    expect(find.text('Add to Journey'), findsOneWidget);
    await tester.ensureVisible(find.text('Add to Journey'));
    await tester.tap(find.text('Add to Journey'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets(
      'single conditional information precedes an unanswered applicability choice dark=$dark',
      (tester) async {
        final data = {
          ...unresolved(),
          'name': 'Civil document',
          'condition_needs_review': true,
          'condition_label': 'The original document cannot be read.',
          'suggestions': [],
          'accepted_ways': [
            {
              'way_id': 8,
              'required_count': 1,
              'items': [
                {
                  'item_id': 91,
                  'type': 'custom',
                  'name': 'Civil document',
                  'submission_label': 'Original',
                  'instructions': 'Bring the readable copy.',
                  'can_confirm': false,
                },
              ],
            },
          ],
        };
        final plan = RoadmapPlan.fromJson(
          planData([1], [data, planStep(1, 'Target')]),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: SuggestedOptionsScreen(plan: plan, step: plan.steps.first),
          ),
        );
        expect(find.text('Choose 1'), findsNothing);
        expect(find.text('Accepted options'), findsNothing);
        expect(
          find.text('No guided acquisitions are currently available.'),
          findsNothing,
        );
        expect(find.text('Civil document'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Bring the readable copy.')).dy,
          lessThan(tester.getTopLeft(find.text('Does this apply to you?')).dy),
        );
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Continue'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widgetList<RadioListTile<bool>>(find.byType(RadioListTile<bool>))
              .every((radio) => radio.groupValue == null),
          isTrue,
        );
        await tester.tap(find.text('Yes, this applies to me.'));
        await tester.pump();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Continue'),
              )
              .onPressed,
          isNotNull,
        );
      },
    );
  }

  for (final active in [false, true]) {
    testWidgets(
      'structured ${active ? 'active' : 'suggested'} Journey nests requirements and uses server application order',
      (tester) async {
        Map<String, dynamic> requirement(
          int id,
          String name,
          Map<String, dynamic> fields,
        ) => {
          ...unresolved(),
          'id': id,
          'name': name,
          'resolution_key': 'government_id:1:set:3:group:$id',
          'preparation_status': 'pending',
          'suggestions': [],
          ...fields,
        };
        final appointment = requirement(12, 'Confirmed Online Appointment', {
          'accepted_ways': [
            {
              'items': [
                {'type': 'custom', 'can_confirm': true},
              ],
            },
          ],
        });
        final identity = requirement(13, 'Valid ID / Supporting Document', {
          'accepted_ways': [
            {
              'items': [
                {
                  'type': 'government_id',
                  'already_owned': true,
                  'can_confirm': true,
                },
              ],
            },
          ],
        });
        final missing = requirement(14, 'Proof of residence', {
          'suggestions': [
            {
              'type': 'government_id',
              'id': 15,
              'name': 'Postal ID',
              'way_id': 8,
            },
          ],
        });
        final conditional = requirement(16, 'Late registration evidence', {
          'condition_label': 'If birth was registered late',
          'condition_needs_review': true,
        });
        final target = {
          ...planStep(1, 'Philippine Passport'),
          'journey_version': 2,
          'application_steps': [
            {'id': 28, 'title': 'Attend passport appointment'},
            {'id': 29, 'title': 'Collect passport'},
          ],
          'confirmed_preparation': [
            {
              'kind': 'requirement',
              'key': 'government_id:1:set:3:group:17',
              'group_id': 17,
              'owner_key': 'government_id:1',
              'name': 'PSA Birth Certificate',
              'preparation_status': 'satisfied',
            },
          ],
        };
        final approved = planStep(
          4,
          'Supporting document',
          type: 'document',
          selected: false,
        );
        RoadmapPlan planWith({required bool includeAcquisition}) =>
            RoadmapPlan.fromJson({
              ...planData(
                [1],
                [
                  if (includeAcquisition) approved,
                  appointment,
                  identity,
                  missing,
                  conditional,
                  target,
                ],
              ),
              'journey_version': 2,
            });
        String? openedRequirement;
        int? openedGuide;
        Future<void> show({required bool includeAcquisition}) async {
          final plan = planWith(includeAcquisition: includeAcquisition);
          await tester.pumpWidget(
            MaterialApp(
              theme: active ? ThemeData.dark() : ThemeData.light(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: active
                      ? ActiveJourneyView(
                          title: 'Philippine Passport',
                          structured: true,
                          steps: plan.steps,
                          onResolve: (item) =>
                              openedRequirement = item.identity,
                          onOpenStep: (_) {},
                          onOpenGuide: (_, id) => openedGuide = id,
                        )
                      : SuggestedJourneyView(
                          plan: plan,
                          onResolve: (item) =>
                              openedRequirement = item.identity,
                        ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await show(includeAcquisition: false);
        final prepare = find.byKey(
          const ValueKey('roadmap-preparation-section'),
        );
        final apply = find.byKey(
          const ValueKey('roadmap-application-government_id:1'),
        );
        final appointmentRow = find.text('Confirmed Online Appointment');
        expect(find.text('Prepare your requirements'), findsOneWidget);
        expect(find.text('Apply for Philippine Passport'), findsOneWidget);
        expect(find.text('1 of 5 prepared'), findsOneWidget);
        expect(appointmentRow, active ? findsOneWidget : findsNothing);
        expect(find.byType(ExpansionTile), findsNWidgets(2));
        expect(find.text('Apply for Postal ID'), findsNothing);

        if (!active) {
          await tester.ensureVisible(find.text('Prepare your requirements'));
          await tester.tap(find.text('Prepare your requirements'));
          await tester.pumpAndSettle();
        }
        for (final title in [
          'Confirmed Online Appointment',
          'Valid ID / Supporting Document',
          'PSA Birth Certificate',
          'Proof of residence',
          'Conditional requirements',
          'Late registration evidence',
        ]) {
          expect(
            find.descendant(of: prepare, matching: find.text(title)),
            findsOneWidget,
          );
        }
        expect(find.byType(JourneyResolutionCard), findsNothing);
        expect(find.text('YOUR CHOICE'), findsNothing);
        if (!active) {
          expect(find.text('View instructions'), findsOneWidget);
          expect(find.text('Confirm item to use'), findsOneWidget);
          expect(find.text('Check if this applies'), findsOneWidget);
          expect(find.text('See Suggested Options'), findsOneWidget);
        }
        final evidenceRow = find.text('Valid ID / Supporting Document');
        await tester.ensureVisible(evidenceRow);
        await tester.tap(evidenceRow);
        expect(openedRequirement, identity['resolution_key']);
        await tester.ensureVisible(find.text('Apply for Philippine Passport'));
        await tester.tap(find.text('Apply for Philippine Passport'));
        await tester.pumpAndSettle();
        final firstGuide = find.text('Attend passport appointment');
        expect(
          find.descendant(of: apply, matching: firstGuide),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(firstGuide).dy,
          lessThan(tester.getTopLeft(find.text('Collect passport')).dy),
        );
        if (active) {
          expect(
            tester.getTopLeft(firstGuide).dy,
            greaterThan(tester.getBottomLeft(prepare).dy),
          );
        }
        await tester.ensureVisible(firstGuide);
        await tester.tap(firstGuide);
        await tester.pumpAndSettle();
        if (active) {
          expect(openedGuide, 28);
        } else {
          expect(find.text('Attend passport appointment'), findsOneWidget);
          expect(find.text('Mark as Completed'), findsNothing);
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();
        }

        await show(includeAcquisition: true);
        final acquisition = find.byKey(
          const ValueKey('roadmap-application-document:4'),
        );
        expect(find.byType(ExpansionTile), findsNWidgets(3));
        expect(acquisition, findsOneWidget);
        expect(
          tester.getTopLeft(prepare).dy,
          lessThan(tester.getTopLeft(acquisition).dy),
        );
        expect(
          tester.getTopLeft(acquisition).dy,
          lessThan(tester.getTopLeft(apply).dy),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'all 18 accepted items are accessible and owned evidence is explicit',
    (tester) async {
      final data = {
        ...unresolved(),
        'preparation_status': 'pending',
        'accepted_ways': [
          {
            'way_id': 8,
            'required_count': 1,
            'items': [
              for (var i = 1; i <= 18; i++)
                {
                  'item_id': i,
                  'type': 'government_id',
                  'name': 'Accepted item $i',
                  'can_confirm': i == 18,
                  'already_owned': i == 18,
                },
            ],
          },
        ],
      };
      final plan = RoadmapPlan.fromJson(
        planData([1], [data, planStep(1, 'Travel credential')]),
      );
      Map<String, dynamic>? selection;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async =>
                    selection = await Navigator.of(context)
                        .push<Map<String, dynamic>>(
                          MaterialPageRoute(
                            builder: (_) => SuggestedOptionsScreen(
                              plan: plan,
                              step: plan.steps.first,
                            ),
                          ),
                        ),
                child: const Text('Open requirements'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open requirements'));
      await tester.pumpAndSettle();
      expect(find.text('18 accepted options'), findsOneWidget);
      for (var i = 1; i <= 18; i++) {
        expect(find.text('Accepted item $i'), findsOneWidget);
      }
      expect(selection, isNull);
      await tester.ensureVisible(find.text('Accepted item 18'));
      await tester.tap(find.text('Accepted item 18'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use selected item'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(selection, {'item_id': 18, 'way_id': 8});
    },
  );

  testWidgets(
    'custom accepted item cancels safely and returns its exact combination on confirmation',
    (tester) async {
      final data = {
        ...unresolved(),
        'accepted_ways': [
          {
            'way_id': 8,
            'required_count': 1,
            'qualification_label': null,
            'items': [
              {'item_id': 91, 'type': 'custom', 'name': 'School ID'},
            ],
          },
        ],
      };
      final step = RoadmapPlanStep.fromJson(data);
      final plan = RoadmapPlan.fromJson(
        planData([1], [data, planStep(1, 'Passport')]),
      );
      Map<String, dynamic>? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async => selected = await Navigator.of(context)
                    .push<Map<String, dynamic>>(
                      MaterialPageRoute(
                        builder: (_) =>
                            SuggestedOptionsScreen(plan: plan, step: step),
                      ),
                    ),
                child: const Text('Open checklist'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open checklist'));
      await tester.pumpAndSettle();
      expect(find.text('School ID'), findsOneWidget);
      await tester.tap(find.text('I have this'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(selected, isNull);
      expect(find.text('School ID'), findsOneWidget);
      await tester.tap(find.text('I have this'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(selected, {'type': 'manual', 'id': 91, 'way_id': 8});
    },
  );
  testWidgets('custom photo ID requires explicit resident confirmation', (
    tester,
  ) async {
    final manual = {
      'type': 'manual',
      'id': 91,
      'name': 'One government-issued ID with full name, front-facing photo, and signature or thumbmark',
      'way_id': 8,
      'manual_confirmation': true,
    };
    final step = RoadmapPlanStep.fromJson({
      ...unresolved(),
      'suggestions': [manual],
    });
    final plan = RoadmapPlan.fromJson(
      planData(
        [1],
        [
          {
            ...unresolved(),
            'suggestions': [manual],
          },
          planStep(1, 'PhilSys National ID'),
        ],
      ),
    );
    Map<String, dynamic>? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => selected = await Navigator.of(context)
                  .push<Map<String, dynamic>>(
                    MaterialPageRoute(
                      builder: (_) =>
                          SuggestedOptionsScreen(plan: plan, step: step),
                    ),
                  ),
              child: const Text('Open options'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I already have an ID like this'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Confirm ID'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm ID'));
    await tester.pumpAndSettle();
    expect(selected, manual);
  });
  late AuthService previous;
  late List<Map<String, dynamic>> requests;
  var saved = false;
  var selectedId = 4;
  var selectedName = 'Accepted document';
  var selectedType = 'document';
  Map<String, dynamic> modalOverrides = {};

  setUp(() {
    previous = AuthService.instance;
    requests = [];
    saved = false;
    selectedId = 4;
    selectedName = 'Accepted document';
    selectedType = 'document';
    modalOverrides = {};
  });
  tearDown(() {
    if (!identical(AuthService.instance, previous)) {
      AuthService.instance.dispose();
    }
    AuthService.instance = previous;
  });

  void connect({bool path = false, bool empty = false, bool reject = false}) {
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        // Journey choices must never use the Inventory or preparation endpoints.
        expect(request.url.path, '/api/auth/roadmap-plan');
        expect(request.method, 'POST');
        final body = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        requests.add(body);
        if (body['resolution'] != null) {
          if (reject) {
            return http.Response(
              '{"message":"This option is no longer available."}',
              422,
            );
          }
          saved = true;
          final resolution = body['resolution'] as Map;
          if (resolution['id'] is int) {
            selectedId = resolution['id'] as int;
            selectedType = resolution['type'] as String;
            final options = modalOverrides['suggestions'] as List? ?? const [];
            final selected = options
                .cast<Map>()
                .where(
                  (option) =>
                      option['id'] == selectedId &&
                      option['type'] == selectedType,
                )
                .firstOrNull;
            selectedName = selected?['name'] as String? ?? 'Accepted document';
          }
        }
        return http.Response(
          jsonEncode({
            'data': planData(
              [1],
              [
                if (!saved)
                  {...unresolved(path: path, empty: empty), ...modalOverrides},
                if (saved)
                  planStep(
                    selectedId,
                    selectedName,
                    type: selectedType,
                    selected: false,
                  ),
                planStep(1, 'Target'),
              ],
            ),
          }),
          200,
        );
      }),
    )..token = 'resident';
  }

  Future<void> show(WidgetTester tester, {bool guided = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RoadmapPlanPanel(
              targetIds: const [1],
              guidedPresentation: guided,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final guided in [true, false]) {
    testWidgets(
      'confirmation adds an actual step and reload restores its path guided=$guided',
      (tester) async {
        connect();
        await show(tester, guided: guided);
        expect(
          find.text('You still need at least one accepted option.'),
          findsOneWidget,
        );
        if (guided) {
          expect(find.text('2 steps to complete'), findsOneWidget);
          expect(
            tester
                .widget<JourneyResolutionCard>(
                  find.byType(JourneyResolutionCard),
                )
                .number,
            1,
          );
          expect(
            tester
                .widget<SuggestedJourneyStep>(find.byType(SuggestedJourneyStep))
                .number,
            2,
          );
        }
        await tester.tap(find.text('See Suggested Options'));
        await tester.pumpAndSettle();
        expect(find.text('Accepted document'), findsOneWidget);
        await tester.ensureVisible(find.text('Add to Journey'));
        await tester.tap(find.text('Add to Journey'));
        await tester.pumpAndSettle();
        expect(find.text('Add Accepted document to Journey?'), findsOneWidget);
        expect(
          find.textContaining(
            'IDireksyon will add Accepted document before your',
          ),
          findsOneWidget,
        );
        expect(requests, hasLength(1));
        await tester.tap(find.text('Add and Recalculate'));
        await tester.pumpAndSettle();
        expect(requests.last['resolution'], {
          'key': 'government_id:1:set:3:group:12',
          'type': 'document',
          'id': 4,
          'way_id': 8,
        });
        expect(find.text('Valid ID / Supporting ID'), findsNothing);
        expect(find.text('Accepted document'), findsOneWidget);
        // Destroy local widget state; restored choices come from the account response.
        if (guided) {
          expect(find.text('2 steps to complete'), findsOneWidget);
          expect(
            tester
                .widgetList<SuggestedJourneyStep>(
                  find.byType(SuggestedJourneyStep),
                )
                .map((step) => step.number),
            [1, 2],
          );
        }
        await tester.pumpWidget(const SizedBox());
        await show(tester, guided: guided);
        expect(requests.last.containsKey('resolution'), isFalse);
        expect(find.text('Accepted document'), findsOneWidget);
        expect(find.text('See Suggested Options'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('cancel does not save or replace the unresolved step', (
    tester,
  ) async {
    connect();
    await show(tester);
    await tester.tap(find.text('See Suggested Options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add to Journey'));
    await tester.tap(find.text('Add to Journey'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    // Cancel keeps the resident on the options page to choose again.
    expect(find.text('Add to Journey'), findsWidgets);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    expect(saved, isFalse);
    expect(find.text('Valid ID / Supporting ID'), findsOneWidget);
  });

  testWidgets(
    'path selection confirms and sends only the selected requirement set',
    (tester) async {
      connect(path: true);
      await show(tester);
      await tester.tap(find.text('Choose Application Requirements'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use This Checklist'));
      await tester.tap(find.text('Use This Checklist'));
      await tester.pumpAndSettle();
      expect(find.text('Use Adult first-time requirements?'), findsOneWidget);
      await tester.tap(find.text('Use and Recalculate'));
      await tester.pumpAndSettle();
      expect(requests.last['resolution'], {
        'key': 'government_id:1:path',
        'set_id': 3,
      });
      expect(find.text('Choose application requirements'), findsNothing);
    },
  );

  testWidgets(
    'empty suggestions explain manual preparation without inventing an option',
    (tester) async {
      connect(empty: true);
      await show(tester);
      expect(find.textContaining('yourself'), findsOneWidget);
      expect(find.text('See Suggested Options'), findsNothing);
      expect(find.text('Add to Journey'), findsNothing);
      expect(requests, hasLength(1));
    },
  );

  testWidgets(
    'a rejected stale selection shows an error and retry reloads current options',
    (tester) async {
      connect(reject: true);
      await show(tester);
      await tester.tap(find.text('See Suggested Options'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add to Journey'));
      await tester.tap(find.text('Add to Journey'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add and Recalculate'));
      await tester.pumpAndSettle();
      expect(saved, isFalse);
      expect(find.text('This option is no longer available.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('See Suggested Options'), findsOneWidget);
      expect(requests.last.containsKey('resolution'), isFalse);
    },
  );

  test('unresolved steps require a stable resolution identity and never impersonate a catalog record', () {
    final row = unresolved();
    final plan = RoadmapPlan.fromJson(
      planData([1], [row, planStep(1, 'Target')]),
    );
    expect(plan.steps.first.isUnresolved, isTrue);
    row.remove('resolution_key');
    expect(
      () => RoadmapPlan.fromJson(planData([1], [row, planStep(1, 'Target')])),
      throwsFormatException,
    );
  });

  testWidgets(
    'a request-path placeholder cannot impersonate a same-ID document goal',
    (tester) async {
      final row = unresolved(path: true);
      final plan = RoadmapPlan.fromJson({
        ...planData([], [
          row,
          planStep(12, 'Document target', type: 'document'),
        ]),
        'target_document_ids': [12],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SuggestedJourneyView(plan: plan)),
        ),
      );
      final card = tester.widget<RoadmapGoalCard>(find.byType(RoadmapGoalCard));
      expect(card.title, 'Document target');
      expect(card.stepCount, 1);
    },
  );

  testWidgets(
    'options explain the requirement and target and label ownership',
    (tester) async {
      modalOverrides = {
        'suggestions': [
          {
            'type': 'document',
            'id': 4,
            'name': 'Shared proof',
            'way_id': 8,
            'in_journey': true,
            'image_url': '/catalog-images/proof.png',
            'processing_time': '3 working days',
          },
          {
            'type': 'government_id',
            'id': 5,
            'name': 'Owned proof',
            'way_id': 8,
            'already_owned': true,
            'processing_time': '2 weeks',
          },
          {
            'type': 'document',
            'id': 6,
            'name': 'New proof',
            'way_id': 8,
            'processing_time': 'Varies',
          },
        ],
      };
      connect();
      await show(tester);
      await tester.tap(find.text('See Suggested Options'));
      await tester.pumpAndSettle();
      final dialog = find.byKey(const ValueKey('roadmap-options-scroll'));
      expect(find.byType(Dialog), findsNothing);
      expect(
        find.descendant(
          of: dialog,
          matching: find.text('Suggested Options for Target'),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'You still need an accepted option before continuing your Target journey.',
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('REQUIREMENT')),
        findsNothing,
      );
      final pictured = tester.widget<CatalogImage>(
        find.byType(CatalogImage).first,
      );
      expect(pictured.url, endsWith('/catalog-images/proof.png'));
      expect(find.text('Already in your ID Journey'), findsOneWidget);
      final scroll = find.descendant(
        of: find.byKey(const ValueKey('roadmap-options-scroll')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Already in My IDs & Docs'),
        150,
        scrollable: scroll,
      );
      expect(find.text('Already in My IDs & Docs'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('New proof'),
        150,
        scrollable: scroll,
      );
      expect(find.text('Varies'), findsNothing);
      expect(find.text('2 weeks'), findsNothing);
      expect(find.text('Not in My IDs & Docs'), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
    },
  );

  for (final dark in [false, true]) {
    testWidgets('options scroll on a narrow screen at large text dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      modalOverrides = {
        'suggestions': [
          for (var i = 0; i < 6; i++)
            {
              'type': 'document',
              'id': i + 4,
              'name': 'Accepted supporting document $i',
              'way_id': 8,
              'processing_time': i == 0 ? 'Same day' : 'Not applicable',
              'recommended': i < 3,
              'recommendation_reasons': [
                'Uses documents you already have',
                'Fewer preparation steps',
              ],
              'known_cost': {'min': 0, 'max': 100, 'currency': 'PHP'},
            },
        ],
      };
      connect();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: RoadmapPlanPanel(targetIds: [1], guidedPresentation: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('See Suggested Options'));
      await tester.tap(find.text('See Suggested Options'));
      await tester.pumpAndSettle();
      final scroll = find.descendant(
        of: find.byKey(const ValueKey('roadmap-options-scroll')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('View other accepted options').hitTestable(),
        200,
        scrollable: scroll,
      );
      await tester.tap(find.text('View other accepted options'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Accepted supporting document 5'),
        200,
        scrollable: scroll,
      );
      expect(
        find.text('Accepted supporting document 5').hitTestable(),
        findsOneWidget,
      );
      expect(find.text('Not applicable'), findsNothing);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('roadmap-options-scroll')))
            .width,
        lessThanOrEqualTo(320),
      );
      expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Choose N and incomplete combinations explain the remaining items',
    (tester) async {
      modalOverrides = {
        'remaining_count': 2,
        'suggestions': [
          {
            'type': 'document',
            'id': 4,
            'name': 'Birth record',
            'way_id': 8,
            'in_journey': true,
            'remaining_count': 2,
          },
        ],
      };
      connect();
      await show(tester);
      await tester.tap(find.text('See Suggested Options'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('You still need 2 accepted documents'),
        findsOneWidget,
      );
      final scroll = find.descendant(
        of: find.byKey(const ValueKey('roadmap-options-scroll')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Use This Option'),
        150,
        scrollable: scroll,
      );
      expect(
        find.text('This accepted combination still needs 2 items.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Use This Option'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('still needs 1 additional item.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(requests, hasLength(1));
    },
  );

  testWidgets('shows a small recommended shortlist and explains the facts', (
    tester,
  ) async {
    modalOverrides = {
      'suggestions': [
        for (var i = 0; i < 5; i++)
          {
            'type': 'document',
            'id': i + 4,
            'name': 'Accepted option $i',
            'way_id': 8,
            'recommended': i < 3,
            if (i == 0)
              'recommendation_reasons': [
                'Uses documents you already have',
                'No additional ID required',
              ],
            if (i == 0)
              'known_cost': {'min': 100, 'max': 100, 'currency': 'PHP'},
            if (i == 1) 'unresolved_choices': 1,
            if (i == 2) 'manual_review_steps': 1,
          },
      ],
    };
    connect();
    await show(tester);
    await tester.tap(find.text('See Suggested Options'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended for your Journey'), findsNothing);
    // Each shortlisted card carries its own badge.
    expect(find.text('Recommended'), findsNWidgets(3));
    expect(find.text('Accepted option 0'), findsOneWidget);
    expect(find.text('Accepted option 2'), findsOneWidget);
    expect(find.text('Accepted option 3'), findsNothing);
    expect(find.text('Accepted option 4'), findsNothing);
    expect(find.text('View other accepted options'), findsOneWidget);
    expect(find.text('Uses documents you already have'), findsOneWidget);
    expect(find.text('No additional ID required'), findsOneWidget);
    expect(find.text('Additional fees: ₱100.00'), findsOneWidget);
    expect(find.text('Another requirement needs a choice.'), findsOneWidget);
    expect(find.text('Some requirements need review.'), findsOneWidget);
    expect(requests, hasLength(1));
  });

  testWidgets(
    'another accepted option remains selectable and adds its actual record',
    (tester) async {
      modalOverrides = {
        'suggestions': [
          for (var i = 0; i < 4; i++)
            {
              'type': 'document',
              'id': i + 4,
              'name': i == 3 ? 'Alternative document' : 'Suggested document $i',
              'way_id': 8,
              'recommended': i < 3,
            },
        ],
      };
      connect();
      await show(tester);
      await tester.tap(find.text('See Suggested Options'));
      await tester.pumpAndSettle();
      final scroll = find.descendant(
        of: find.byKey(const ValueKey('roadmap-options-scroll')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('View other accepted options').hitTestable(),
        200,
        scrollable: scroll,
      );
      await tester.tap(find.text('View other accepted options'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Alternative document'),
        200,
        scrollable: scroll,
      );
      await tester.ensureVisible(find.text('Add to Journey').last);
      await tester.tap(find.text('Add to Journey').last);
      await tester.pumpAndSettle();
      expect(find.text('Add Alternative document to Journey?'), findsOneWidget);
      await tester.tap(find.text('Add and Recalculate'));
      await tester.pumpAndSettle();
      expect(requests.last['resolution'], {
        'key': 'government_id:1:set:3:group:12',
        'type': 'document',
        'id': 7,
        'way_id': 8,
      });
      expect(find.text('Alternative document'), findsOneWidget);
      expect(find.text('Valid ID / Supporting ID'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'unknown time and invalid or missing cost never produce price or speed claims',
    (tester) async {
      modalOverrides = {
        'suggestions': [
          {
            'type': 'document',
            'id': 4,
            'name': 'Unknown facts',
            'way_id': 8,
            'recommended': true,
            'processing_time': 'Varies',
            'known_cost': null,
          },
          {
            'type': 'document',
            'id': 5,
            'name': 'Invalid price',
            'way_id': 8,
            'recommended': true,
            'known_cost': {'min': -1, 'max': 10, 'currency': 'PHP'},
          },
        ],
      };
      connect();
      await show(tester);
      await tester.tap(find.text('See Suggested Options'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Additional fees:'), findsNothing);
      expect(find.text('Varies'), findsNothing);
      expect(find.textContaining('fastest'), findsNothing);
      expect(find.textContaining('cheapest'), findsNothing);
      expect(
        find.textContaining('Shorter known processing time'),
        findsNothing,
      );
      expect(find.textContaining('Lower known cost'), findsNothing);
    },
  );

  testWidgets(
    'application checklists are not ranked as acquisition alternatives',
    (tester) async {
      modalOverrides = {
        'suggestions': [
          for (var i = 0; i < 5; i++)
            {
              'set_id': i + 3,
              'name': 'Applicant checklist $i',
              'recommended': true,
              'recommendation_reasons': ['No additional ID required'],
            },
        ],
      };
      connect(path: true);
      await show(tester);
      await tester.tap(find.text('Choose Application Requirements'));
      await tester.pumpAndSettle();
      expect(find.text('Applicant checklist 4'), findsOneWidget);
      expect(find.textContaining('Other accepted options'), findsNothing);
      expect(find.text('Recommended'), findsNothing);
      expect(find.text('No additional ID required'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
