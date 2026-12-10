import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/home/home_screen.dart';
import 'package:idireksyon_frontend/features/home/home_tutorial.dart';
import 'package:idireksyon_frontend/features/profile/help_faq_screen.dart';

void main() {
  test('an interrupted automatic tutorial does not start again', () async {
    SharedPreferences.setMockInitialValues({});
    final first = HomeTutorial('interrupted');
    await first.startIfNeeded();
    expect(first.active, isTrue);
    first.dispose();
    final later = HomeTutorial('interrupted');
    await later.startIfNeeded();
    expect(later.active, isFalse);
    later.dispose();
  });
  test('completed tutorial stays complete and can be restarted', () async {
    SharedPreferences.setMockInitialValues({});
    final tutorial = HomeTutorial('account');
    await tutorial.startIfNeeded();
    expect(tutorial.step, 0);
    await tutorial.advance();
    expect(tutorial.step, 1);
    await tutorial.advance();
    expect(tutorial.step, 2);
    await tutorial.advance();
    expect(tutorial.step, 3);
    await tutorial.advance();
    expect(tutorial.active, isFalse);
    final reopened = HomeTutorial('account');
    await reopened.startIfNeeded();
    expect(reopened.active, isFalse);
    reopened.start();
    expect(reopened.step, 0);
    tutorial.dispose();
    reopened.dispose();
  });

  testWidgets('tutorial advances only after opening the requested action', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final old = AuthService.instance;
    addTearDown(() => AuthService.instance = old);
    AuthService.instance = AuthService(
      client: MockClient((request) async {
        final data = request.url.path.endsWith('/inventory')
            ? {'government_ids': [], 'documents': []}
            : [];
        return http.Response(jsonEncode({'data': data}), 200);
      }),
    )..token = 'test';
    final tutorial = HomeTutorial('test');
    addTearDown(tutorial.dispose);
    tutorial.start();
    await tester.pumpWidget(MaterialApp(home: HomeScreen(tutorial: tutorial)));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.textContaining('Step 1 of 4'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 0);
    expect(
      find.textContaining('Tap the back button to continue the Home tutorial'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 1);
    expect(find.textContaining('Step 2 of 4'), findsOneWidget);
    await tester.ensureVisible(find.text('My IDs & Docs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My IDs & Docs'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 1);
    expect(
      find.textContaining('shows the IDs and documents you have'),
      findsOneWidget,
    );
    expect(find.textContaining('Tap the back button'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 2);
    expect(find.textContaining('Step 3 of 4'), findsOneWidget);
    await tester.tap(find.text('Office Finder'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 2);
    expect(
      find.textContaining('helps you find government offices'),
      findsOneWidget,
    );
    expect(find.textContaining('Tap the back button'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tutorial.step, 3);
    expect(find.textContaining('Step 4 of 4'), findsOneWidget);
    await tester.tap(find.text('Open Directory'));
    await tester.pumpAndSettle();
    expect(tutorial.step, 3);
    expect(
      find.textContaining('directory lists IDs and documents'),
      findsOneWidget,
    );
    expect(find.textContaining('Tap the back button'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tutorial.active, isFalse);
    final again = HomeTutorial('test');
    addTearDown(again.dispose);
    await again.startIfNeeded();
    expect(again.active, isFalse);
  });

  testWidgets('Help & FAQs can request a tutorial restart', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const HelpFaqScreen(canRestartTutorial: true),
                  ),
                );
              },
              child: const Text('Help'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restart Home tutorial'));
    await tester.pumpAndSettle();
    expect(result, 'home');
  });

  for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
    testWidgets('Help & FAQs uses the ${theme.brightness.name} palette', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const HelpFaqScreen(
            canRestartTutorial: true,
            canRestartJourneyTutorial: true,
            canRestartDirectoryTutorial: true,
            canRestartProfileTutorial: true,
          ),
        ),
      );

      final colors = theme.colorScheme;
      for (final page in ['Home', 'ID Journey', 'Directory', 'Profile']) {
        final label = find.text('Restart $page tutorial');
        final button = tester
            .element(label)
            .findAncestorWidgetOfExactType<Material>();
        expect(button?.color, colors.surfaceContainerHigh);
        expect(tester.widget<Text>(label).style?.color, colors.primary);
      }
      final replay = find.byIcon(Icons.replay_rounded).first;
      final iconTile = tester
          .element(replay)
          .findAncestorWidgetOfExactType<Container>();
      expect(
        (iconTile?.decoration as BoxDecoration).color,
        colors.primaryContainer,
      );
      expect(tester.widget<Icon>(replay).color, colors.onPrimaryContainer);

      await tester.tap(find.text('What is IDireksyon?'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ExpansionTile>(find.byType(ExpansionTile).first)
            .iconColor,
        colors.primary,
      );
      final notice = find.textContaining('IDireksyon is an academic project');
      final panel = tester
          .element(notice)
          .findAncestorWidgetOfExactType<Container>();
      expect(
        (panel?.decoration as BoxDecoration).color,
        colors.surfaceContainerHigh,
      );
      expect(tester.widget<Text>(notice).style?.color, colors.onSurfaceVariant);
    });
  }

  testWidgets('Help & FAQs can request the Journey tutorial', (tester) async {
    String? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        const HelpFaqScreen(canRestartJourneyTutorial: true),
                  ),
                );
              },
              child: const Text('Help'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Help'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restart ID Journey tutorial'));
    await tester.pumpAndSettle();
    expect(result, 'journey');
  });

  testWidgets('tutorial highlights a tappable first action on a small screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tutorial = HomeTutorial('small')..start();
    addTearDown(tutorial.dispose);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(tutorial: tutorial)));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(find.text('Skip tutorial'), findsOneWidget);
    final homeScroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(homeScroll.position.pixels, homeScroll.position.minScrollExtent);
    await tester.pump(const Duration(seconds: 1));
    expect(homeScroll.position.pixels, homeScroll.position.minScrollExtent);
    expect(find.text('Get started').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Skip tutorial'));
    await tester.pumpAndSettle();
    expect(tutorial.active, isFalse);
  });
}
