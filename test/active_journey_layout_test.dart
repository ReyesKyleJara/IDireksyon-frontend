import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/roadmap/journey_step_screen.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/catalog_image.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/roadmap/roadmap_widgets.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_journey_view.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'receipt is a separate milestone with gated confirmation and undo dark=$dark',
      (tester) async {
        final step = RoadmapPlanStep.fromJson({
          ...planStep(1, 'Postal ID'),
          'journey_version': 3,
          'application_steps': [
            {'id': 7, 'title': 'Submit application'},
          ],
        });
        var confirmations = 0;
        var undos = 0;
        Future<void> show(Set<String> completed) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: RoadmapJourneySections(
                    timeline: true,
                    steps: [step],
                    targetKeys: const {'government_id:1'},
                    completed: completed,
                    onOpenApplication: (_) {},
                    onComplete: (_) => confirmations++,
                    onUndo: (_) => undos++,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        await show({});
        expect(find.text('Receive Postal ID'), findsOneWidget);
        expect(find.text('Final step'), findsOneWidget);
        final button = find.widgetWithText(
          FilledButton,
          'Confirm you received Postal ID',
        );
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        expect(find.text('Complete the guide steps first.'), findsOneWidget);
        await show({'government_id:1:guide:7'});
        expect(find.text('Ready to confirm'), findsOneWidget);
        expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
        await tester.ensureVisible(button);
        await tester.tap(button);
        expect(confirmations, 1);
        await show({'government_id:1:guide:7', 'government_id:1'});
        expect(find.text('Postal ID received'), findsOneWidget);
        expect(find.text('Received'), findsOneWidget);
        await tester.ensureVisible(find.text('Undo'));
        await tester.tap(find.text('Undo'));
        expect(undos, 1);
      },
    );
  }
  for (final state in [
    'unchecked',
    'confirmed',
    'planned',
    'copy',
    'combination',
  ]) {
    testWidgets(
      'accepted alternatives become preparation rows only when relevant: $state',
      (tester) async {
        const groupKey = 'government_id:1:set:1:group:11';
        final group = RoadmapPlanStep.fromJson({
          'type': 'unresolved_requirement',
          'id': 11,
          'kind': 'requirement',
          'resolution_key': groupKey,
          'owner_key': 'government_id:1',
          'name': 'Accepted evidence',
          'message': 'Confirm accepted evidence.',
          'prerequisite_readiness': {'satisfied': 0, 'total': 0, 'manual': 0},
          'blocked': false,
          'selected': false,
          'issues': <String>[],
          'prerequisites': <Map<String, dynamic>>[],
          'required_count': state == 'combination' ? 2 : 1,
          'preparation_items': [
            {
              'item_id': 101, 'name': 'Accepted option A',
              'type': state == 'copy' ? 'document' : 'government_id',
              'government_id_id': 21, 'document_id': 21,
              // An unchecked directory checklist must not select this ID.
              'prepared': false, 'copy_answer': false,
              'requestable_copy': state == 'copy',
              'required_in_combination': state == 'combination',
              'confirmed': state == 'confirmed',
              'planned_identity': state == 'planned'
                  ? 'government_id:21'
                  : null,
            },
            {
              'item_id': 102,
              'name': 'Accepted option B',
              'type': 'government_id',
              'government_id_id': 22,
              'copy_answer': false,
              'requestable_copy': false,
              'required_in_combination': state == 'combination',
            },
          ],
        });
        final target = RoadmapPlanStep.fromJson(planStep(1, 'Example target'));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RoadmapJourneySections(
                  timeline: true,
                  steps: [group, target],
                  targetKeys: const {'government_id:1'},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Accepted option A'),
          state == 'unchecked' ? findsNothing : findsOneWidget,
        );
        expect(
          find.text('Accepted option B'),
          state == 'combination' ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'requirement instructions expose embedded links as tappable text',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RoadmapRequirementInstructions(
              item: {
                'instructions':
                    'Official form: https://example.gov.ph/form.pdf.',
              },
            ),
          ),
        ),
      );
      final text = tester.widget<Text>(find.byType(Text));
      final spans = (text.textSpan as TextSpan).children!;
      expect(
        spans.map((span) => span.toPlainText()).join(),
        'Official form: https://example.gov.ph/form.pdf.',
      );
      final link = spans.whereType<TextSpan>().firstWhere(
        (span) => span.text == 'https://example.gov.ph/form.pdf',
      );
      expect(link.recognizer, isNotNull);
    },
  );

  setUpAll(() async {
    final font = FontLoader('Google Sans')
      ..addFont(rootBundle.load('assets/fonts/GoogleSans-Regular.woff2'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets('completed guide steps use green checks', (tester) async {
    final plan = RoadmapPlan.fromJson(
      planData(
        [1],
        [
          {
            ...planStep(1, 'Passport'),
            'application_steps': [
              {'id': 7, 'title': 'Book appointment'},
              {'id': 8, 'title': 'Submit application'},
            ],
          },
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RoadmapJourneySections(
              timeline: true,
              steps: plan.steps,
              targetKeys: const {'government_id:1'},
              completed: const {'government_id:1:guide:7'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final completedRow = find.byKey(
      const ValueKey('roadmap-guide-government_id:1-7'),
    );
    final check = find.descendant(
      of: completedRow,
      matching: find.byIcon(Icons.check_circle_rounded),
    );
    expect(check, findsOneWidget);
    expect(tester.widget<Icon>(check).color, const Color(0xFF237A3B));
    final pendingRow = find.byKey(
      const ValueKey('roadmap-guide-government_id:1-8'),
    );
    expect(
      find.descendant(
        of: pendingRow,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsNothing,
    );
  });

  testWidgets('guide checkbox confirms before saving and row opens details', (
    tester,
  ) async {
    const identity = 'government_id:1:guide:7';
    final plan = {
      ...planData(
        [1],
        [
          {
            ...planStep(1, 'Passport'),
            'journey_version': 3,
            'application_steps': [
              {'id': 7, 'title': 'Book appointment'},
            ],
          },
        ],
      ),
      'journey_version': 3,
    };
    final completed = <String>[];
    final writes = <Map<String, dynamic>>[];
    Map<String, dynamic> snapshot() => {
      'id': 4,
      'plan': plan,
      'completed_step_identities': completed.toList(),
      'total_steps': 2,
      'completed_steps': completed.length,
    };
    final previous = AuthService.instance;
    final auth = AuthService(
      baseUrl: 'https://example.test/api',
      client: MockClient((request) async {
        expect(request.method, 'PUT');
        expect(request.url.path, '/api/auth/journeys/4/completion');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['step_identity'], identity);
        writes.add(body);
        if (body['completed'] == false) {
          completed.clear();
        } else {
          completed.add(identity);
        }
        return http.Response(jsonEncode({'data': snapshot()}), 200);
      }),
    )..token = 'session';
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    final journey = IdJourney.fromJson(snapshot());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActiveJourneyScreen(
            journeys: [journey],
            initialJourney: journey,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final row = find.byKey(const ValueKey('roadmap-guide-government_id:1-7'));
    final checkbox = find.descendant(of: row, matching: find.byType(Checkbox));
    await tester.ensureVisible(row);
    await tester.tap(find.text('Book appointment'));
    await tester.pumpAndSettle();
    expect(find.byType(JourneyStepScreen), findsOneWidget);
    expect(writes, isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(find.text('Mark as done?'), findsOneWidget);
    expect(tester.widget<Checkbox>(checkbox).value, isFalse);
    expect(writes, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as done'));
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    expect(tester.widget<Checkbox>(checkbox).value, isTrue);

    await tester.tap(checkbox);
    await tester.pumpAndSettle();
    expect(find.text('Undo completion?'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(writes, hasLength(2));
    expect(writes.last['completed'], isFalse);
    expect(tester.widget<Checkbox>(checkbox).value, isFalse);
  });

  testWidgets(
    'simple requirements expand inline and guided items open details',
    (tester) async {
      const instructions = 'Schedule through the official appointment system.';
      Map<String, dynamic> requirement(
        int id,
        String name,
        Map<String, dynamic> item,
      ) {
        final evidence = {
          'item_id': id,
          'name': name,
          'can_confirm': true,
          ...item,
        };
        return {
          'kind': 'requirement',
          'key': 'government_id:1:set:3:group:$id',
          'group_id': id,
          'owner_key': 'government_id:1',
          'name': name,
          'preparation_status': 'pending',
          'selected_way_id': id,
          'preparation_items': [evidence],
          'accepted_ways': [
            {
              'way_id': id,
              'required_count': 1,
              'items': [evidence],
            },
          ],
        };
      }

      final plan = RoadmapPlan.fromJson(
        planData(
          [1],
          [
            {
              ...planStep(1, 'Target ID'),
              'confirmed_preparation': [
                requirement(7, 'Online appointment', {
                  'type': 'custom',
                  'submission_label': 'Printed copy',
                  'instructions': instructions,
                }),
                requirement(8, 'Registry certificate', {
                  'type': 'document',
                  'requestable_copy': true,
                  'request_guide': {'record_type': 'document', 'record_id': 18},
                }),
              ],
            },
          ],
        ),
      );
      int? checked;
      int? opened;
      final theme = AppTheme.darkTheme;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: RoadmapJourneySections(
                timeline: true,
                steps: plan.steps,
                targetKeys: const {'government_id:1'},
                onCheckItem: (_, id) => checked = id,
                onResolveItem: (_, id) => opened = id,
              ),
            ),
          ),
        ),
      );
      final folder = find.byIcon(Icons.folder_open_outlined);
      final folderContainer = find
          .ancestor(of: folder, matching: find.byType(Container))
          .first;
      final folderSize = tester.getSize(folderContainer);
      expect(folderSize.width, folderSize.height);
      expect(
        tester.getTopLeft(folderContainer).dy,
        closeTo(
          tester.getTopLeft(find.text('Prepare your requirements')).dy,
          2,
        ),
      );
      final appointment = find.text('Online appointment');
      final certificate = find.text('Registry certificate');
      expect(
        tester.getTopLeft(appointment).dx,
        tester.getTopLeft(certificate).dx,
      );
      final appointmentRow = find.byKey(
        const ValueKey('roadmap-preparation-government_id:1:set:3:group:7-7'),
      );
      final box = find.descendant(
        of: appointmentRow,
        matching: find.byType(Checkbox),
      );
      expect(
        tester.getCenter(box).dy,
        closeTo(tester.getCenter(appointment).dy, 2),
      );
      expect(find.text(instructions), findsNothing);
      expect(
        find.descendant(
          of: appointmentRow,
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Online appointment'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: appointmentRow,
          matching: find.byIcon(Icons.keyboard_arrow_down),
        ),
        findsOneWidget,
      );
      expect(find.text('Submission format'), findsOneWidget);
      expect(find.text('Printed copy'), findsOneWidget);
      final instructionText = find.text(instructions);
      expect(
        tester.widget<Text>(instructionText).style?.color,
        theme.colorScheme.onSurface,
      );
      expect(checked, isNull);
      expect(opened, isNull);
      await tester.tap(find.text('Mark as prepared'));
      expect(checked, 7);
      await tester.tap(find.text('Registry certificate'));
      expect(opened, 8);
    },
  );

  testWidgets('long timeline expands and scrolls without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final plan = RoadmapPlan.fromJson(
      planData(
        [1],
        [
          {
            ...planStep(1, 'Philippine Passport'),
            'confirmed_preparation': [
              for (var i = 1; i <= 8; i++)
                {
                  'kind': 'requirement',
                  'key': 'government_id:1:set:3:group:$i',
                  'group_id': i,
                  'owner_key': 'government_id:1',
                  'name': 'Requirement $i with a longer description',
                  'preparation_status': 'pending',
                },
            ],
          },
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: RoadmapJourneySections(
              timeline: true,
              steps: plan.steps,
              targetKeys: const {'government_id:1'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare your requirements'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('Prepare your requirements'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      expect(tester.takeException(), isNull);
    }
    await tester.ensureVisible(
      find.text('Requirement 8 with a longer description'),
    );
    expect(
      find.text('Requirement 8 with a longer description'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  for (final dark in [false, true]) {
    testWidgets(
      'active layout shares target card without changing saved progress dark=$dark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final journey = IdJourney.fromJson({
          'id': 1,
          'plan': planData(
            [2],
            [
              planStep(
                1,
                'PSA Birth Certificate',
                type: 'document',
                selected: false,
              ),
              {
                ...planStep(2, 'Philippine Passport'),
                'journey_version': 1,
                'image_url': null,
              },
            ],
          ),
          'completed_step_identities': ['document:1'],
        });
        final boundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: RepaintBoundary(
              key: boundary,
              child: Scaffold(
                body: ActiveJourneyScreen(
                  journeys: [journey],
                  initialJourney: journey,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(RoadmapGoalCard), findsOneWidget);
        expect(find.byType(CatalogImage), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('1 of 2 completed'), findsOneWidget);
        expect(find.text('Overall Progress'), findsOneWidget);
        expect(find.text('Your Journey'), findsOneWidget);
        expect(find.text('Current step'), findsOneWidget);
        expect(journey.completedStepIdentities, {'document:1'});
        expect(tester.takeException(), isNull);
        if (Platform.environment['ROADMAP_LAYOUT_SCREENSHOT'] == '1') {
          await tester.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await File(
              '/private/tmp/active-journey-${dark ? 'dark' : 'light'}.png',
            ).writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }
      },
    );
  }
}
