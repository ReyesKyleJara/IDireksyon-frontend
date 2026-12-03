import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/home/home_tutorial.dart';
import 'package:idireksyon_frontend/features/roadmap/build_roadmap_screen.dart';
import 'package:idireksyon_frontend/features/tutorial/diro_tour.dart';
import 'package:idireksyon_frontend/features/tutorial/practice_journey_screen.dart';
import 'package:idireksyon_frontend/models/government_id.dart';
import 'package:idireksyon_frontend/features/ids/ids_screen.dart';
import 'package:idireksyon_frontend/features/profile/profile_screen.dart';
import 'package:idireksyon_frontend/features/home/home_screen.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/tutorial/tutorial_spotlight.dart';
import 'package:idireksyon_frontend/features/tutorial/tutorial_card.dart';

import 'fixtures/roadmap_auth.dart';

Future<void> settleTour(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('spotlight uses a light continuous scrim with a rounded hole', (
    tester,
  ) async {
    const target = Rect.fromLTWH(60, 80, 160, 44);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TutorialSpotlight(target: target)),
      ),
    );
    final clip = tester.widget<ClipPath>(
      find.descendant(
        of: find.byType(TutorialSpotlight),
        matching: find.byType(ClipPath),
      ),
    );
    final path = clip.clipper!.getClip(const Size(320, 568));
    expect(path.contains(target.center), isFalse);
    expect(path.contains(const Offset(20, 20)), isTrue);
    expect(path.contains(target.topLeft + const Offset(1, 1)), isTrue);
    expect(TutorialSpotlight.dimColor.a, closeTo(.4, .01));
  });

  testWidgets(
    'page tutorials ask first and Home completion does not start Journey',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final previous = AuthService.instance;
      AuthService.instance =
          AuthService(
              client: MockClient(
                (request) async => http.Response(
                  jsonEncode({
                    'data': request.url.path.endsWith('/inventory')
                        ? {'government_ids': [], 'documents': []}
                        : [],
                  }),
                  200,
                ),
              ),
            )
            ..token = 'tour-test'
            ..isRegistrationSession = true
            ..user = {'id': 1, 'name': 'Resident'};
      addTearDown(() => AuthService.instance = previous);
      final existing = IdJourney(targetIds: ['Existing goal']);
      final platform = tester.platformDispatcher;
      platform.platformBrightnessTestValue = Brightness.light;
      addTearDown(platform.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          home: ResidentAppShell(journeys: [existing]),
        ),
      );
      await settleTour(tester);
      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      expect(home.tutorial?.active, isFalse);
      expect(find.textContaining('tutorial of the Home page'), findsOneWidget);
      final dialog = find.byType(AlertDialog);
      expect(
        tester.widget<AlertDialog>(dialog).backgroundColor,
        AppTheme.lightTheme.colorScheme.surface,
      );
      platform.platformBrightnessTestValue = Brightness.dark;
      await settleTour(tester);
      final dark = AppTheme.darkTheme.colorScheme;
      expect(tester.widget<AlertDialog>(dialog).backgroundColor, dark.surface);
      expect(
        tester.widget<AlertDialog>(dialog).contentTextStyle?.color,
        dark.onSurface,
      );
      final start = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Start tutorial'),
      );
      expect(start.style?.backgroundColor?.resolve({}), dark.primary);
      expect(start.style?.foregroundColor?.resolve({}), dark.onPrimary);
      await tester.tap(find.text('Start tutorial'));
      await settleTour(tester);
      expect(home.tutorial?.active, isTrue);
      final card = find
          .descendant(
            of: find.byType(TutorialCard),
            matching: find.bySubtype<Material>(),
          )
          .first;
      expect(tester.widget<Material>(card).color, dark.surface);
      platform.platformBrightnessTestValue = Brightness.light;
      await settleTour(tester);
      expect(
        tester.widget<Material>(card).color,
        AppTheme.lightTheme.colorScheme.surface,
      );
      for (var i = 0; i < 4; i++) {
        await home.tutorial!.advance();
      }
      await settleTour(tester);
      expect(find.text('Skip tutorial'), findsNothing);
      await tester.tap(find.text('Journey'));
      await settleTour(tester);
      expect(
        find.textContaining('tutorial of the Journey page'),
        findsOneWidget,
      );
      await tester.tap(find.text('Start tutorial'));
      await settleTour(tester);
      expect(find.text('Build My ID Journey'), findsOneWidget);
      await tester.tap(find.text('Skip tutorial'));
      await settleTour(tester);
      expect(existing.targetIds, ['Existing goal']);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'declines persist per page and Help replays each tutorial with a prompt',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final previous = AuthService.instance;
      AuthService.instance =
          AuthService(
              client: MockClient(
                (request) async => http.Response(
                  jsonEncode({
                    'data': request.url.path.endsWith('/inventory')
                        ? {'government_ids': [], 'documents': []}
                        : [],
                  }),
                  200,
                ),
              ),
            )
            ..token = 'prompt-test'
            ..isRegistrationSession = true
            ..user = {'id': 2, 'name': 'Resident'};
      addTearDown(() => AuthService.instance = previous);
      await tester.pumpWidget(const MaterialApp(home: ResidentAppShell()));
      await settleTour(tester);
      expect(find.textContaining('tutorial of the Home page'), findsOneWidget);
      await tester.tap(find.text('Not now'));
      await settleTour(tester);
      for (final page in ['Journey', 'Directory', 'Profile']) {
        await tester.tap(find.text(page).last);
        await settleTour(tester);
        expect(
          find.textContaining('tutorial of the $page page'),
          findsOneWidget,
        );
        expect(find.text('Skip tutorial'), findsNothing);
        await tester.tap(find.text('Not now'));
        await settleTour(tester);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(const MaterialApp(home: ResidentAppShell()));
      await settleTour(tester);
      expect(find.text('Start tutorial'), findsNothing);
      for (final page in ['Journey', 'Directory', 'Profile']) {
        await tester.tap(find.text(page).last);
        await settleTour(tester);
        expect(find.text('Start tutorial'), findsNothing);
      }
      for (final page in ['Home', 'ID Journey', 'Directory', 'Profile']) {
        await tester.tap(find.text('Profile').last);
        await settleTour(tester);
        await tester.scrollUntilVisible(
          find.text('Help & FAQs'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Help & FAQs'));
        await settleTour(tester);
        for (final label in ['Home', 'ID Journey', 'Directory', 'Profile']) {
          expect(find.text('Restart $label tutorial'), findsOneWidget);
        }
        await tester.tap(find.text('Restart $page tutorial'));
        await settleTour(tester);
        expect(
          find.textContaining(
            'tutorial of the ${page == 'ID Journey' ? 'Journey' : page} page',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Not now'));
        await settleTour(tester);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('existing accounts do not receive automatic tutorial prompts', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final previous = AuthService.instance;
    AuthService.instance =
        AuthService(
            client: MockClient(
              (request) async => http.Response(
                jsonEncode({
                  'data': request.url.path.endsWith('/inventory')
                      ? {'government_ids': [], 'documents': []}
                      : [],
                }),
                200,
              ),
            ),
          )
          ..token = 'existing-account'
          ..user = {'id': 3, 'name': 'Resident'};
    addTearDown(() => AuthService.instance = previous);
    await tester.pumpWidget(const MaterialApp(home: ResidentAppShell()));
    await settleTour(tester);
    expect(find.text('Start tutorial'), findsNothing);
    for (final page in ['Journey', 'Directory', 'Profile']) {
      await tester.tap(find.text(page).last);
      await settleTour(tester);
      expect(find.text('Start tutorial'), findsNothing);
    }
    await tester.scrollUntilVisible(
      find.text('Help & FAQs'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Help & FAQs'));
    await settleTour(tester);
    await tester.tap(find.text('Restart Home tutorial'));
    await settleTour(tester);
    expect(find.textContaining('tutorial of the Home page'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Directory supports Back across routes and finishes independently',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tour = DiroTour()..start(page: 'directory');
      addTearDown(tour.dispose);
      final passport = GovernmentIdDetails.fromJson({
        'id': 55,
        'name': 'Philippine Passport',
        'guidance_mode': 'guided',
        'purpose': 'Travel document',
        'requirements': 'Proof of citizenship',
        'fees': [
          {'id': 1, 'label': 'Processing', 'type': 'free'},
        ],
        'request_paths': [
          {
            'id': 1,
            'label': 'First-time applicant',
            'requirement_sets': [
              {
                'id': 1,
                'groups': [
                  {
                    'id': 1,
                    'condition_type': 'always',
                    'ways': [
                      {
                        'id': 1,
                        'required_count': 1,
                        'items': [
                          {'name': 'Proof of citizenship', 'type': 'manual'},
                        ],
                      },
                    ],
                  },
                ],
              },
            ],
            'guide': [
              {'id': 1, 'title': 'Book your appointment', 'blocks': []},
            ],
          },
        ],
        'offices': [
          {'id': 1, 'name': 'Passport office', 'address': 'Office address'},
        ],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      body: IdsScreen(
                        diroTour: tour,
                        loadIds: () async => [passport],
                        loadDetail: (_) async => passport,
                        loadInventory: () async => {
                          'government_ids': [],
                          'documents': [],
                        },
                      ),
                    ),
                  ),
                ),
                child: const Text('Open directory'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open directory'));
      await settleTour(tester);
      await tester.tap(find.text('Philippine Passport'));
      await settleTour(tester);
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'directoryPassport');
      await tester.tap(find.text('Philippine Passport'));
      await settleTour(tester);
      for (final label in [
        'Overview',
        'Requirements',
        'Cost',
        'Guide',
        'Offices',
      ]) {
        expect(tour.current?.id, label);
        await tester.tap(find.widgetWithText(Tab, label));
        await settleTour(tester);
        expect(tester.takeException(), isNull);
      }
      expect(tour.current?.id, 'detailDone');
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      expect(tour.active, isFalse);
      expect(find.text('Open directory'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Profile explains editing and Help replay, then finishes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tour = DiroTour()..start(page: 'profile');
    addTearDown(tour.dispose);
    await tester.pumpWidget(MaterialApp(home: ProfileScreen(diroTour: tour)));
    await settleTour(tester);
    expect(
      find.textContaining('review and edit your account details'),
      findsOneWidget,
    );
    await tester.tap(find.text('Personal information'), warnIfMissed: false);
    expect(tour.current?.id, 'profileDetails');
    await tester.tap(find.text('Continue'));
    await settleTour(tester);
    expect(tour.current?.id, 'help');
    await tester.tap(find.text('Back'));
    await settleTour(tester);
    expect(tour.current?.id, 'profileDetails');
    await tester.tap(find.text('Continue'));
    await settleTour(tester);
    expect(find.textContaining('tutorials separately'), findsOneWidget);
    await tester.tap(find.text('Finish tour'));
    await settleTour(tester);
    expect(tour.active, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'Back stays within each page tutorial and Home does not chain',
    () async {
      SharedPreferences.setMockInitialValues({});
      final home = HomeTutorial('tour')..start();
      final tour = DiroTour();
      addTearDown(home.dispose);
      addTearDown(tour.dispose);
      await home.advance();
      home.back();
      expect(home.step, 0);
      home.back();
      expect(home.step, 0);
      for (var i = 0; i < 4; i++) {
        await home.advance();
      }
      expect(tour.active, isFalse);
      for (final page in ['journey', 'directory', 'profile']) {
        tour.start(page: page);
        final first = tour.current;
        tour.back();
        expect(tour.current, first);
        tour.advance();
        tour.back();
        expect(tour.current, first);
        while (tour.active) {
          tour.advance();
        }
        expect(tour.canGoBack, isFalse);
      }
    },
  );

  testWidgets(
    'Passport practice confirms and removes without saving account data',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final oldAuth = AuthService.instance;
      final requests = <http.Request>[];
      AuthService.instance = AuthService(
        client: MockClient((request) async {
          requests.add(request);
          if (request.url.path.endsWith('/inventory')) {
            return http.Response(
              jsonEncode({
                'data': {'government_ids': [], 'documents': []},
              }),
              200,
            );
          }
          if (request.url.path.endsWith('/roadmap-plan')) {
            return http.Response(
              jsonEncode({
                'data': {
                  ...planData(
                    [55],
                    [
                      {
                        ...planStep(55, 'Philippine Passport'),
                        'journey_version': 2,
                      },
                    ],
                  ),
                  'journey_version': 2,
                },
              }),
              200,
            );
          }
          return http.Response('{}', 500);
        }),
      )..token = 'tour-test';
      addTearDown(() => AuthService.instance = oldAuth);
      final tour = DiroTour()..start();
      tour.advance('build');
      addTearDown(tour.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => BuildRoadmapScreen(
                      diroTour: tour,
                      loadIds: () async => [
                        GovernmentIdDetails.fromJson({
                          'id': 56,
                          'name': 'Another ID',
                        }),
                        GovernmentIdDetails.fromJson({
                          'id': 55,
                          'name': 'Philippine Passport',
                        }),
                      ],
                    ),
                  ),
                ),
                child: const Text('Open practice'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open practice'));
      await settleTour(tester);
      final search = tester.widget<TextField>(find.byType(TextField));
      expect(
        search.decoration?.fillColor,
        AppTheme.darkTheme.colorScheme.surface,
      );
      expect(search.style?.color, AppTheme.darkTheme.colorScheme.onSurface);
      await tester.tap(find.text('Another ID'), warnIfMissed: false);
      await tester.pump();
      expect(tour.current?.id, 'passport');
      await tester.tap(find.text('Philippine Passport'));
      await settleTour(tester);
      expect(tour.current?.id, 'goalContinue');
      final goalButton = tester.getRect(
        find.widgetWithText(ElevatedButton, 'Continue'),
      );
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      expect(tour.current?.id, 'documentsContinue');
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'goalContinue');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
      await settleTour(tester);
      expect(
        tester.getRect(find.widgetWithText(ElevatedButton, 'Continue')),
        goalButton,
      );
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      expect(tour.current?.id, 'confirm');
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'documentsContinue');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
      await settleTour(tester);
      expect(
        tester.getRect(
          find.widgetWithText(ElevatedButton, 'Confirm Suggested Journey'),
        ),
        goalButton,
      );
      await tester.tap(find.text('Confirm Suggested Journey'));
      await settleTour(tester);
      expect(find.byType(PracticeJourneyScreen), findsOneWidget);
      expect(tour.current?.id, 'progress');
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'confirm');
      await tester.tap(find.text('Confirm Suggested Journey'));
      await settleTour(tester);
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      expect(tour.current?.id, 'steps');
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      expect(tour.current?.id, 'openStep');
      await tester.tap(find.text('Open Passport application steps'));
      await settleTour(tester);
      expect(tour.current?.id, 'guideIntro');
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'openStep');
      await tester.tap(find.text('Open Passport application steps'));
      await settleTour(tester);
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      expect(tour.current?.id, 'options');
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'guideIntro');
      await tester.tap(find.text('Continue'));
      await settleTour(tester);
      await tester.tap(find.byTooltip('ID Journey options'));
      await settleTour(tester);
      expect(tour.current?.id, 'remove');
      await tester.tap(find.text('Back'));
      await settleTour(tester);
      expect(tour.current?.id, 'options');
      await tester.tap(find.byTooltip('ID Journey options'));
      await settleTour(tester);
      await tester.tap(find.text('Remove practice journey'));
      await settleTour(tester);
      expect(tour.active, isFalse);
      expect(find.text('Open practice'), findsOneWidget);
      expect(requests.where((r) => r.url.path.endsWith('/journeys')), isEmpty);
      final planRequests = requests.where(
        (r) => r.url.path.endsWith('/roadmap-plan'),
      );
      expect(planRequests, isNotEmpty);
      for (final request in planRequests) {
        expect(jsonDecode(request.body)['start_fresh'], isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'small-screen spotlight blocks other controls and places prompt beside target',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final tour = DiroTour()..start();
      addTearDown(tour.dispose);
      var otherTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: DiroTourHost(
            tour: tour,
            area: 'journey',
            child: Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () => otherTaps++,
                    child: const Text('Other'),
                  ),
                  const Spacer(),
                  DiroTarget(
                    tour: tour,
                    id: 'build',
                    child: TextButton(
                      onPressed: () => tour.advance('build'),
                      child: const Text('Journey'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await settleTour(tester);
      final target = tester.getRect(find.text('Journey'));
      final prompt = tester.getRect(find.byKey(const ValueKey('diro-prompt')));
      expect(prompt.bottom, lessThan(target.top));
      expect(target.top - prompt.bottom, lessThan(40));
      await tester.tap(find.text('Other'), warnIfMissed: false);
      expect(otherTaps, 0);
      await tester.tap(find.text('Journey'));
      await settleTour(tester);
      expect(tour.current?.id, 'passport');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
