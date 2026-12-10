import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/auth/auth_shell.dart';
import 'package:idireksyon_frontend/features/home/notifications_screen.dart';
import 'package:idireksyon_frontend/features/office_finder/map_services.dart';
import 'package:idireksyon_frontend/features/office_finder/models/office_model.dart';
import 'package:idireksyon_frontend/features/office_finder/office_details_screen.dart';
import 'package:idireksyon_frontend/features/office_finder/office_finder_screen.dart';
import 'package:idireksyon_frontend/features/profile/account_details_screen.dart';
import 'package:idireksyon_frontend/features/profile/ids_docs_widgets.dart';
import 'package:idireksyon_frontend/features/roadmap/build_roadmap_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('custom back arrows align with Personal information', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final previousAuth = AuthService.instance;
    final auth = AuthService(
      client: MockClient((_) async => http.Response('{"data":[]}', 200)),
    );
    AuthService.instance = auth;
    final officeServices = OfficeMapServices(
      client: MockClient((_) async => http.Response('{"data":[]}', 200)),
    );
    final reminders = ValueNotifier<Map<String, dynamic>>({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(() {
      AuthService.instance = previousAuth;
      auth.dispose();
      officeServices.dispose();
      reminders.dispose();
      tester.view.reset();
    });

    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        navigatorKey: navigator,
        home: const Scaffold(body: Text('Home')),
      ),
    );

    Future<void> open(Widget page) async {
      navigator.currentState!.push<void>(
        MaterialPageRoute(builder: (_) => page),
      );
      await tester.pumpAndSettle();
    }

    final back = find.byTooltip('Back');
    await open(const AccountDetailsScreen());
    final reference = tester.getCenter(back);
    expect(reference, const Offset(28, 52));
    await tester.tap(back);
    await tester.pumpAndSettle();

    for (final page in <Widget>[
      const AuthShell(title: 'Log in', subtitle: '', child: SizedBox.shrink()),
      NotificationsScreen(reminders: reminders),
      OfficeFinderScreen(services: officeServices),
      const OfficeDetailsScreen(
        office: OfficeModel(id: '1', name: 'Office', address: 'Main Street'),
        officesLoaded: true,
      ),
      const Scaffold(
        body: SafeArea(
          child: IdsDocsHeader(title: 'My IDs & Docs', subtitle: ''),
        ),
      ),
      BuildRoadmapScreen(loadIds: () async => []),
    ]) {
      await open(page);
      expect(tester.getCenter(back), reference, reason: '${page.runtimeType}');
      if (page is NotificationsScreen) {
        await tester.tap(find.byTooltip('Upcoming reminders'));
        await tester.pumpAndSettle();
        expect(tester.getCenter(back), reference, reason: 'Upcoming reminders');
        await tester.tap(back);
        await tester.pumpAndSettle();
      }
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    }
  });
}
