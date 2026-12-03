import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/features/auth/login_screen.dart';
import 'package:idireksyon_frontend/features/profile/profile_setup_screen.dart';
import 'package:idireksyon_frontend/core/routes/app_router.dart';
import 'package:idireksyon_frontend/features/loading/loading_screen.dart';
import 'package:idireksyon_frontend/features/profile/profile_complete_screen.dart';

void main() {
  late List<http.Request> requests;
  var failSave = false;
  var failLogout = false;
  setUp(() {
    requests = [];
    failSave = false;
    failLogout = false;
    AuthService.instance =
        AuthService(
            client: MockClient((request) async {
              requests.add(request);
              if (failLogout && request.url.path.endsWith('/logout')) {
                throw http.ClientException('offline');
              }
              if (request.url.path.endsWith('/inventory')) {
                return http.Response(
                  jsonEncode({
                    'data': {
                      'government_ids': [
                        {'id': 1, 'name': 'PhilSys ID', 'owned': false},
                        {'id': 2, 'name': 'Driver’s License', 'owned': false},
                      ],
                      'documents': [
                        {'id': 1, 'name': 'Birth Certificate', 'owned': false},
                        {'id': 2, 'name': 'NBI Clearance', 'owned': false},
                      ],
                    },
                  }),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              }
              if (request.url.path.endsWith('/barangays')) {
                return http.Response(
                  '{"data":[{"id":1,"name":"Poblacion"}]}',
                  200,
                );
              }
              if (failSave && request.url.path.endsWith('/profile-setup')) {
                return http.Response('{}', 500);
              }
              return http.Response('{"user":{"id":1},"token":"test"}', 200);
            }),
          )
          ..token = 'test'
          ..user = {
            'id': 1,
            'name': 'Juan',
            'date_of_birth': '2000-01-01',
            'barangay_id': 1,
          };
  });

  Widget app(Widget home, {ThemeData? theme}) => MaterialApp(
    home: home,
    theme: theme,
    routes: {'/home': (_) => const Scaffold(body: Text('Resident home'))},
    onGenerateRoute: AppRouter.generateRoute,
  );

  final birthdayField = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.readOnly &&
        widget.decoration?.hintText == 'MM/DD/YYYY',
  );
  final birthdayInput = find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.labelText == 'MM/DD/YYYY',
  );

  Future<void> finishSetup(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(LoadingScreen), findsOneWidget);
    expect(find.text('Resident home'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProfileCompleteScreen), findsOneWidget);
    expect(find.text('You’re all set'), findsOneWidget);
    expect(find.text('Resident home'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  }

  testWidgets('birthday typing keeps the format and rejects impossible dates', (
    tester,
  ) async {
    await tester.pumpWidget(app(const ProfileSetupScreen(), theme: ThemeData.dark()));
    await tester.pumpAndSettle();
    expect(find.text('Used to check age-based eligibility.'), findsNothing);
    expect(
      find.text('Used to show relevant barangay offices and local services.'),
      findsNothing,
    );
    expect(find.byTooltip('Open birthday picker'), findsNothing);
    await tester.tap(birthdayField);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Select your birthday'))).brightness,
      Brightness.light,
    );
    expect(
      CupertinoTheme.brightnessOf(tester.element(find.byType(CupertinoPicker).first)),
      Brightness.light,
    );
    expect(find.byType(CupertinoPicker), findsNWidgets(3));
    for (final invalid in ['13312000', '04312000', '02292001', '01011899', '01019999']) {
      await tester.enterText(birthdayInput, invalid);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid birthday in MM/DD/YYYY.'), findsOneWidget);
    }

    await tester.enterText(birthdayInput, '02292000');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('02/29/2000'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Which government IDs do you already have?'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous step'));
    await tester.pumpAndSettle();
    expect(find.text('02/29/2000'), findsOneWidget);
  });

  testWidgets('birthday wheels clamp the day and only apply on Done', (
    tester,
  ) async {
    await tester.pumpWidget(app(const ProfileSetupScreen()));
    await tester.pumpAndSettle();
    await tester.tap(birthdayField);
    await tester.pumpAndSettle();
    await tester.enterText(birthdayInput, '01312000');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    Future<void> pickFebruary() async {
      await tester.tap(birthdayField);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoPicker), findsNWidgets(3));
      final month = tester.widget<CupertinoPicker>(find.byType(CupertinoPicker).first);
      final scroll = month.scrollController!.animateToItem(
        1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.linear,
      );
      await tester.pumpAndSettle();
      await scroll;
    }

    await pickFebruary();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('01/31/2000'), findsOneWidget);

    await pickFebruary();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('02/29/2000'), findsOneWidget);
  });

  testWidgets(
    'IDs then documents preserve selection on back and save to account',
    (tester) async {
      await tester.pumpWidget(app(const ProfileSetupScreen()));
      await tester.pumpAndSettle();
      expect(
        find.text('Next'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((text) => text.data)
            .join('|'),
      );
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PhilSys ID'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Birth Certificate'));
      await tester.tap(find.byTooltip('Previous step'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.text('Finish Setup'));
      await finishSetup(tester);
      expect(find.text('Resident home'), findsOneWidget);
      expect(
        requests
            .where((r) => r.url.path.endsWith('/profile-setup'))
            .single
            .headers['Authorization'],
        'Bearer test',
      );
      expect(
        jsonDecode(
          requests
              .where((r) => r.url.path.endsWith('/profile-setup'))
              .single
              .body,
        ),
        {
          'name': 'Juan',
          'date_of_birth': '2000-01-01',
          'barangay_id': 1,
          'government_id_ids': [1],
          'document_ids': [1],
        },
      );
    },
  );

  testWidgets('skip advances each step and saves empty selections', (
    tester,
  ) async {
    await tester.pumpWidget(app(const ProfileSetupScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PhilSys ID'));
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Birth Certificate'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await finishSetup(tester);
    expect(
      jsonDecode(
        requests
            .where((r) => r.url.path.endsWith('/profile-setup'))
            .single
            .body,
      ),
      {
        'name': 'Juan',
        'date_of_birth': '2000-01-01',
        'barangay_id': 1,
        'government_id_ids': [],
        'document_ids': [],
      },
    );
    expect(find.text('Resident home'), findsOneWidget);
  });

  testWidgets('login goes directly home without setup', (tester) async {
    await tester.pumpWidget(app(const LoginScreen()));
    await tester.enterText(
      find.byType(TextFormField).first,
      'juan@example.com',
    );
    await tester.enterText(find.byType(TextFormField).last, 'password123');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log In'));
    await tester.tap(find.widgetWithText(FilledButton, 'Log In'));
    await tester.pumpAndSettle();
    expect(find.text('Resident home'), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsNothing);
  });

  testWidgets('save failure keeps selections and permits retry', (
    tester,
  ) async {
    failSave = true;
    await tester.pumpWidget(app(const ProfileSetupScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Birth Certificate'));
    await tester.tap(find.text('Finish Setup'));
    await tester.pumpAndSettle();
    expect(
      find.text('The server is unavailable. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('1 selected'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Finish Setup')).onPressed,
      isNotNull,
    );
  });

  testWidgets('question stays pinned while scrolling the options', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 460);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(const ProfileSetupScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    const question = 'Which government IDs do you already have?';
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();

    // The search box scrolled away, but the question is still on screen.
    expect(find.text('Search government IDs...').hitTestable(), findsNothing);
    expect(find.text(question).hitTestable(), findsOneWidget);
  });

  testWidgets('small screens with large text scroll without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const ProfileSetupScreen(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Next'));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    // Options are built lazily, so scroll to them like a resident would.
    Finder options() => find
        .descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Driver’s License'),
      150,
      scrollable: options(),
    );
    await tester.pumpAndSettle();
    expect(find.text('Driver’s License').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('NBI Clearance'),
      150,
      scrollable: options(),
    );
    await tester.pumpAndSettle();
    expect(find.text('NBI Clearance').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('leaving setup reaches Login when backend logout fails', (tester) async {
    failLogout = true;
    await tester.pumpWidget(app(const ProfileSetupScreen()));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Leave profile setup?'), findsOneWidget);
    await tester.tap(find.text('Go to Login'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(AuthService.instance.token, isNull);
    expect(Navigator.of(tester.element(find.byType(LoginScreen))).canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });

}
