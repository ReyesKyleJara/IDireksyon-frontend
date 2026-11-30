import 'package:flutter/material.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_roadmap_screen.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  testWidgets('Tapping a suggested step opens the selected catalog target', (
    WidgetTester tester,
  ) async {
    final previous = AuthService.instance;
    AuthService.instance = journeyAuth();
    addTearDown(() {
      AuthService.instance.dispose();
      AuthService.instance = previous;
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: SuggestedRoadmapScreen(
          targetIds: ['Philippine Passport'],
          targetCatalogIds: [55],
        ),
      ),
    );

    await tester.pumpAndSettle();
    final targetStep = find.byKey(
      const ValueKey('suggested-step-government_id-55'),
    );
    expect(targetStep, findsOneWidget);
    await tester.ensureVisible(targetStep);
    await tester.tap(targetStep);
    await tester.pumpAndSettle();

    expect(find.byType(IdDetailsScreen), findsOneWidget);
    expect(
      tester.widget<IdDetailsScreen>(find.byType(IdDetailsScreen)).governmentId,
      55,
    );
    expect(find.text('PSA Birth Certificate Guide'), findsNothing);
  });
}
