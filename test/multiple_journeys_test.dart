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
    expect(find.text('Your roadmap'), findsNothing);
    expect(find.text('Add another ID journey'), findsOneWidget);
    await tester.tap(find.text('First ID'));
    await tester.pumpAndSettle();
    expect(find.text('Your roadmap'), findsOneWidget);
    expect(find.text('Second ID'), findsNothing);
    await tester.tap(find.text('All journeys'));
    await tester.pumpAndSettle();
    expect(find.text('Second ID'), findsOneWidget);
    expect(find.text('Your roadmap'), findsNothing);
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
            find.text('Add another ID journey'),
            300,
          );
          await Scrollable.ensureVisible(
            tester.element(find.text('Add another ID journey')),
            alignment: 1,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Add another ID journey'));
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
    await tester.scrollUntilVisible(find.text('Add another ID journey'), 300);
    await Scrollable.ensureVisible(
      tester.element(find.text('Add another ID journey')),
      alignment: 1,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add another ID journey'));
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
