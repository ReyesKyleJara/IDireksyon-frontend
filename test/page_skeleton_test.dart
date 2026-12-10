import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/page_skeleton.dart';

void main() {
  testWidgets('Skeleton stops shimmering when animations are disabled', (
    tester,
  ) async {
    Future<void> showSkeleton({required bool disableAnimations}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: disableAnimations),
              child: const Scaffold(
                body: PageSkeleton(layout: SkeletonLayout.results),
              ),
            ),
          ),
        );

    await showSkeleton(disableAnimations: false);
    await tester.pump(const Duration(milliseconds: 750));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await showSkeleton(disableAnimations: true);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    expect(find.byType(PageSkeleton), findsOneWidget);
  });

  testWidgets('Journey loading matches the landing page sections', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PageSkeleton(layout: SkeletonLayout.roadmapLanding),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('roadmap-skeleton-tabs')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('roadmap-skeleton-banner')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('roadmap-skeleton-steps')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('roadmap-skeleton-banner')))
          .height,
      greaterThan(180),
    );
  });

  for (final layout in SkeletonLayout.values) {
    for (final dark in [false, true]) {
      testWidgets('$layout fits a narrow screen in dark mode $dark', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(280, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Scaffold(body: PageSkeleton(layout: layout)),
          ),
        );
        expect(find.byType(PageSkeleton), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
