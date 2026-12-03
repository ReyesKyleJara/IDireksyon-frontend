import 'fixtures/roadmap_auth.dart';

import 'package:idireksyon_frontend/core/auth/auth_service.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';

void main() {
  late AuthService previousAuth;
  setUp(() {
    previousAuth = AuthService.instance;
    AuthService.instance = journeyAuth();
  });
  tearDown(() {
    AuthService.instance.dispose();
    AuthService.instance = previousAuth;
  });
  testWidgets('add journey banner stays above tabs on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: ActiveJourneyScreen(journeys: [IdJourney(targetIds: ['Passport'])])),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Start another journey'), findsOneWidget);
    expect(find.text('Create a plan for another ID or document.'), findsOneWidget);
    expect(find.text('Add another journey'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Add another journey')).dy,
        lessThan(tester.getTopLeft(find.text('In Progress (1)')).dy));
    expect(tester.takeException(), isNull);
  });
  testWidgets('journey list opens only the selected journey and returns', (
    tester,
  ) async {
    final first = IdJourney(targetIds: ['First ID']);
    final second = IdJourney(targetIds: ['Second ID']);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: ActiveJourneyScreen(journeys: [first, second])),
    ));
    expect(find.text('First ID'), findsOneWidget);
    expect(find.text('Second ID'), findsOneWidget);
    expect(find.text('Your Journey'), findsNothing);
    expect(find.text('Add another journey'), findsOneWidget);
    await tester.tap(find.text('First ID'));
    await tester.pumpAndSettle();
    expect(find.text('Your Journey'), findsOneWidget);
    expect(find.text('Second ID'), findsNothing);
    await tester.tap(find.text('All journeys'));
    await tester.pumpAndSettle();
    expect(find.text('Second ID'), findsOneWidget);
    expect(find.text('Your Journey'), findsNothing);
  });
  testWidgets(
    'add a journey opens the new timeline and allows reopening the original',
    (tester) async {
      await http.runWithClient(
        () async {
          final original = IdJourney();
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: ResidentAppShell(initialIndex: 1, journeys: [original]),
            ),
          );
          expect(find.text(original.title), findsOneWidget);
          expect(find.text('0%'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.text('Add another journey'),
            300,
          );
          await Scrollable.ensureVisible(
            tester.element(find.text('Add another journey')),
            alignment: 1,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Add another journey'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('PhilSys National ID'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Continue'));
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Continue'));
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
          expect(find.text('Passport ID'), findsNothing);
          await tester.ensureVisible(find.text('Confirm Suggested Journey'));
          await tester.tap(find.text('Confirm Suggested Journey'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 3));
          await tester.pumpAndSettle();
          final active = tester.widget<ActiveJourneyScreen>(
            find.byType(ActiveJourneyScreen),
          );
          expect(active.journeys.length, 2);
          expect(identical(active.journeys.first, original), isTrue);
          expect(original.minimized, isTrue);
          expect(active.journeys.last.targetIds, ['PhilSys National ID']);
          expect(active.journeys.last.targetCatalogIds, [56]);
          expect(active.journeys.last.ownedItems, isEmpty);
          if (find.text('The server returned unexpected journey data.').evaluate().isNotEmpty) {
            await tester.tap(find.text('OK'));
            await tester.pumpAndSettle();
          }
          if (find.text('All journeys').evaluate().isNotEmpty) {
            await tester.tap(find.text('All journeys'));
          }
          await tester.pumpAndSettle();
          await tester.drag(find.byType(ListView).last, const Offset(0, -500));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text(original.title).last,
            100,
            scrollable: find
                .descendant(
                  of: find.byType(ActiveJourneyScreen),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(original.title).last);
          await tester.pumpAndSettle();
          expect(original.minimized, isFalse);
          await tester.tap(find.text('Home').last);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Journey').last);
          await tester.pumpAndSettle();
          expect(original.minimized, isFalse);
          expect(tester.takeException(), isNull);
        },
        () => MockClient(
          (request) async => http.Response(
            jsonEncode({
              'data': request.url.path.endsWith('/documents')
                  ? []
                  : [
                      {'id': 56, 'name': 'PhilSys National ID'},
                      {'id': 55, 'name': 'Philippine Passport'},
                    ],
            }),
            200,
          ),
        ),
      );
    },
  );

  testWidgets(
    'saving a checklist refreshes preparation in the open saved journey',
    (tester) async {
      var prepared = false;
      var reads = 0;
      final auth = AuthService(
        baseUrl: 'http://localhost/api',
        client: MockClient((request) async {
          if (request.url.path.endsWith('/journeys')) {
            reads++;
            return http.Response(
              jsonEncode({
                'data': [
                  {
                    'id': 1,
                    'plan': {
                      ...planData(
                        [55],
                        [
                          {
                            ...planStep(55, 'Target'),
                            'journey_version': 3,
                            'preparation_readiness': {
                              'prepared': prepared ? 1 : 0,
                              'total': 1,
                              'percentage': prepared ? 100 : 0,
                            },
                          },
                        ],
                      ),
                      'journey_version': 3,
                    },
                    'completed_step_identities': <String>[],
                  },
                ],
              }),
              200,
            );
          }
          if (request.method == 'PUT') {
            prepared = jsonDecode(request.body)['prepared'] as bool;
          }
          return http.Response(
            jsonEncode({
              'data': {
                'record_type': 'government_id',
                'record_id': 55,
                'items': [
                  {'item_id': 551, 'prepared': prepared},
                ],
              },
            }),
            200,
          );
        }),
      )..token = 'resident';
      AuthService.instance = auth;
      await http.runWithClient(
        () async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              home: const ResidentAppShell(initialIndex: 1),
            ),
          );
          await tester.pumpAndSettle();
          final original = tester
              .widget<ActiveJourneyScreen>(find.byType(ActiveJourneyScreen))
              .journeys
              .single;
          expect(
            original
                .confirmedPlan!
                .steps
                .single
                .preparationReadiness['percentage'],
            0,
          );
          for (final ready in [true, false]) {
            final previousReads = reads;
            await auth.saveRequirementPreparation(
              'government_id',
              55,
              551,
              ready,
            );
            await tester.pumpAndSettle();
            final current = tester
                .widget<ActiveJourneyScreen>(find.byType(ActiveJourneyScreen))
                .journeys
                .single;
            expect(reads, greaterThan(previousReads));
            expect(current, same(original));
            expect(
              current
                  .confirmedPlan!
                  .steps
                  .single
                  .preparationReadiness['percentage'],
              ready ? 100 : 0,
            );
            expect(current.completedStepIdentities, isEmpty);
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
        () => MockClient(
          (request) async => http.Response(jsonEncode({'data': []}), 200),
        ),
      );
    },
  );

  testWidgets('canceling another journey preserves the original card', (
    tester,
  ) async {
    final original = IdJourney()..minimized = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: ResidentAppShell(initialIndex: 1, journeys: [original]),
      ),
    );
    await tester.scrollUntilVisible(find.text('Add another journey'), 300);
    await Scrollable.ensureVisible(
      tester.element(find.text('Add another journey')),
      alignment: 1,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add another journey'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.text(original.title), findsOneWidget);
    expect(
      tester
          .widget<ActiveJourneyScreen>(find.byType(ActiveJourneyScreen))
          .journeys,
      [original],
    );
  });

  testWidgets('active timeline fits narrow screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: ActiveJourneyScreen(
            journeys: [
              IdJourney(targetIds: ['PhilSys ID', 'PhilHealth ID'])
                ..minimized = true,
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('PhilSys ID + PhilHealth ID'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Current step'), 200);
    expect(find.text('Current step'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
