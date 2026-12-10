import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/app_motion.dart';
import 'package:idireksyon_frontend/core/widgets/page_skeleton.dart';
import 'package:idireksyon_frontend/features/home/home_screen.dart';
import 'package:idireksyon_frontend/features/ids/ids_screen.dart';
import 'package:idireksyon_frontend/features/shell/resident_app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openHome(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const ResidentAppShell()),
    );
    await tester.pump();
  }

  int tab(WidgetTester tester) =>
      tester.widget<IndexedStack>(find.byType(IndexedStack).first).index!;

  bool pushedPage(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator).first).canPop();

  Finder homeList() => find
      .descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(Scrollable),
      )
      .first;

  testWidgets('Home recommendations have no View all shortcut', (tester) async {
    await openHome(tester);
    expect(tab(tester), 0);
    await tester.scrollUntilVisible(
      find.text('Recommended for you'),
      200,
      scrollable: homeList(),
    );
    expect(find.text('Recommended for you'), findsOneWidget);
    expect(find.text('View all'), findsNothing);
    expect(find.text('Open Directory'), findsNothing);
    expect(pushedPage(tester), isFalse);
  });

  testWidgets('Home shows the My IDs & Docs and Office Finder quick actions', (
    tester,
  ) async {
    await openHome(tester);
    expect(find.text('My IDs & Docs'), findsOneWidget);
    expect(find.text('Office Finder'), findsOneWidget);
    expect(find.text('ID\nDirectory'), findsNothing);
  });

  testWidgets('tapping the active Home tab scrolls back to the top', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openHome(tester);
    await tester.drag(homeList(), const Offset(0, -300));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(homeList()).position;
    expect(position.pixels, greaterThan(position.minScrollExtent));

    await tester.tap(
      find.descendant(
        of: find.byType(ResidentBottomBar),
        matching: find.text('Home'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tab(tester), 0);
    expect(position.pixels, position.minScrollExtent);
  });

  testWidgets(
    'tapping the active Directory tab refreshes without clearing search',
    (tester) async {
      await openHome(tester);
      final nav = find.byType(ResidentBottomBar);
      final directoryTab = find.descendant(
        of: nav,
        matching: find.text('Directory'),
      );
      await tester.tap(directoryTab);
      await tester.pumpAndSettle();
      final directory = find.byType(IdsScreen);
      final before = tester.state(directory);
      final search = find
          .descendant(of: directory, matching: find.byType(TextField))
          .first;
      await tester.enterText(search, 'passport');

      await tester.tap(directoryTab);
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is LinearProgressIndicator &&
              w.semanticsLabel == 'Refreshing tab',
        ),
        findsNothing,
      );
      expect(tester.widget<IdsScreen>(directory).refreshVersion, 1);
      expect(tester.state(directory), same(before));
      expect(tester.widget<TextField>(search).controller!.text, 'passport');
      await tester.pumpAndSettle();
    },
  );

  testWidgets('tapping the active Profile tab reloads profile data in place', (
    tester,
  ) async {
    final previous = AuthService.instance;
    final profile = Completer<http.Response>();
    var refreshes = 0;
    final auth =
        AuthService(
            client: MockClient((request) async {
              if (request.url.path.endsWith('/auth/me')) {
                refreshes++;
                return profile.future;
              }
              return http.Response('{"data":[]}', 200);
            }),
          )
          ..token = 'resident'
          ..user = {'id': 1, 'name': 'Saved resident'};
    AuthService.instance = auth;
    addTearDown(() {
      AuthService.instance = previous;
      auth.dispose();
    });
    await openHome(tester);
    final profileTab = find.descendant(
      of: find.byType(ResidentBottomBar),
      matching: find.text('Profile'),
    );
    await tester.tap(profileTab);
    await tester.pumpAndSettle();

    await tester.tap(profileTab);
    await tester.pump();
    final progress = find.byWidgetPredicate(
      (w) =>
          w is LinearProgressIndicator && w.semanticsLabel == 'Refreshing tab',
    );
    expect(refreshes, 1);
    expect(progress, findsNothing);
    expect(find.text('Saved resident'), findsOneWidget);

    profile.complete(
      http.Response('{"user":{"id":1,"name":"Updated resident"}}', 200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Updated resident'), findsOneWidget);
  });

  testWidgets(
    'navbar and tab entry animate while the Journey list is loading',
    (tester) async {
      final previous = AuthService.instance;
      final journeys = Completer<http.Response>();
      final auth =
          AuthService(
              client: MockClient((request) async {
                if (request.url.path.endsWith('/journeys')) {
                  return journeys.future;
                }
                return http.Response('{"data":[]}', 200);
              }),
            )
            ..token = 'resident'
            ..user = {'id': 7};
      AuthService.instance = auth;
      addTearDown(() {
        AuthService.instance = previous;
        auth.dispose();
      });
      await openHome(tester);
      final nav = find.byType(ResidentBottomBar);
      final indicator = find.byKey(
        const ValueKey('resident-active-tab-indicator'),
      );
      final from = tester.getTopLeft(indicator).dx;
      final to = from + tester.getSize(nav).width / 4;

      double activeOpacity() {
        final activeTab = find.byWidgetPredicate(
          (widget) => widget is MotionTab && widget.active,
        );
        final fade = find
            .descendant(of: activeTab, matching: find.byType(FadeTransition))
            .first;
        return tester.widget<FadeTransition>(fade).opacity.value;
      }

      await tester.tap(
        find.descendant(of: nav, matching: find.text('Journey')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tab(tester), 1);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is PageSkeleton && widget.label == 'Loading ID journey',
        ),
        findsOneWidget,
      );
      expect(activeOpacity(), allOf(greaterThan(0), lessThan(1)));
      expect(
        tester.getTopLeft(indicator).dx,
        allOf(greaterThan(from), lessThan(to)),
      );
      final midGlide = tester.getTopLeft(indicator).dx;

      await tester.tap(
        find.descendant(of: nav, matching: find.text('Profile')),
      );
      await tester.pump();
      expect(tester.getTopLeft(indicator).dx, closeTo(midGlide, 0.5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tab(tester), 3);
      expect(activeOpacity(), allOf(greaterThan(0), lessThan(1)));
      final profilePosition = from + tester.getSize(nav).width * .75;
      expect(
        tester.getTopLeft(indicator).dx,
        allOf(greaterThan(midGlide), lessThan(profilePosition)),
      );

      // The indicator reaches its bounce at 72% of the 800 ms slide.
      await tester.pump(const Duration(milliseconds: 476));
      expect(tester.getTopLeft(indicator).dx, greaterThan(profilePosition + 5));

      journeys.complete(http.Response('{"data":[]}', 200));
      await tester.pumpAndSettle();
      expect(activeOpacity(), 1);
      expect(tester.getTopLeft(indicator).dx, closeTo(profilePosition, 0.5));
    },
  );

  testWidgets('Home fits phone widths without overflow', (tester) async {
    addTearDown(tester.view.reset);
    for (final size in const [Size(390, 844), Size(320, 640)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await openHome(tester);
      expect(find.text('Get started'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });
}
