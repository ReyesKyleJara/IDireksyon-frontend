import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/auth/session_store.dart';
import 'package:idireksyon_frontend/core/widgets/app_lock_gate.dart';
import 'package:idireksyon_frontend/features/auth/login_screen.dart';
import 'package:idireksyon_frontend/features/profile/app_lock_setup_screen.dart';

void main() {
  testWidgets('PIN setup rejects mismatched PINs and returns a matching PIN', (
    tester,
  ) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<String>(
                  MaterialPageRoute(builder: (_) => const AppLockSetupScreen()),
                );
              },
              child: const Text('Open setup'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open setup'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    expect(find.text('Confirm your PIN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '654321');
    await tester.pump();
    expect(find.text('PINs do not match. Try again.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(result, '123456');
  });

  testWidgets('App Lock covers the screen and locks after five minutes away', (
    tester,
  ) async {
    final store = SessionStore();
    await store.save(
      SavedSession('test-token', {
        'id': 7,
      }, DateTime.now().add(const Duration(days: 1))),
    );
    var responseStatus = 200;
    final auth = AuthService(
      sessionStore: store,
      client: MockClient(
        (_) async => http.Response('{"user":{"id":7}}', responseStatus),
      ),
    );
    addTearDown(auth.dispose);
    final original = AuthService.instance;
    AuthService.instance = auth;
    addTearDown(() => AuthService.instance = original);
    expect(await auth.startupRoute(), '/home');
    await auth.configureAppLock('123456', false);

    final navigatorKey = GlobalKey<NavigatorState>();
    var clock = DateTime.utc(2026, 12, 9);
    var attempts = 0;
    var approved = false;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (_, child) => AppLockGate(
          auth: auth,
          navigatorKey: navigatorKey,
          child: child!,
          now: () => clock,
          authenticate: () async {
            attempts++;
            return approved;
          },
        ),
        home: const Scaffold(body: Text('Private screen')),
      ),
    );

    Future<void> resumeAfter(Duration elapsed) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(find.text('Private screen').hitTestable(), findsNothing);
      clock = clock.add(elapsed);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    await resumeAfter(const Duration(minutes: 4, seconds: 59));
    expect(find.text('Private screen').hitTestable(), findsOneWidget);
    expect(attempts, 0);

    await resumeAfter(const Duration(minutes: 5));
    expect(find.text('Private screen').hitTestable(), findsNothing);
    expect(find.text('Unlock IDireksyon'), findsOneWidget);
    expect(attempts, 0);
    approved = true;
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Private screen').hitTestable(), findsOneWidget);

    responseStatus = 401;
    await resumeAfter(const Duration(minutes: 5));
    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Unlock'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Private screen'), findsNothing);
    expect(auth.token, isNull);
  });
}
