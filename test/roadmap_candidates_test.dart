import 'fixtures/roadmap_auth.dart';

import 'package:idireksyon_frontend/features/roadmap/roadmap_screen.dart';

import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/models/government_id.dart';
import 'package:idireksyon_frontend/features/roadmap/build_roadmap_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/roadmap/confirm_documents_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_roadmap_screen.dart';
import 'package:idireksyon_frontend/features/ids/ids_screen.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';

GovernmentIdDetails catalog(
  int id,
  String name, {
  bool? include,
  String? availability,
  String? guidance,
}) => GovernmentIdDetails.fromJson({
  'id': id,
  'name': name,
  'include_in_smart_sequencing': ?include,
  'application_availability': ?availability,
  'acquisition_type': 'profession_based',
  'guidance_mode': ?guidance,
  'target_group': 'Special group',
  'prerequisites': [
    {'type': 'custom', 'name': 'Uncompleted activity'},
  ],
});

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
  testWidgets('existing journey targets are excluded by type and ID', (tester) async {
    final records = [
      catalog(1, 'Existing ID'),
      catalog(2, 'Available ID'),
      GovernmentIdDetails.fromJson({
        'id': 2, 'name': 'Existing document', 'record_type': 'document',
      }),
      GovernmentIdDetails.fromJson({
        'id': 1, 'name': 'Available document', 'record_type': 'document',
      }),
    ];
    await tester.pumpWidget(MaterialApp(home: BuildRoadmapScreen(
      existingJourneys: [
        IdJourney(targetCatalogIds: [1]),
        IdJourney(targetDocumentIds: [2]),
      ],
      loadIds: () async => records,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Existing ID'), findsNothing);
    expect(find.text('Existing document'), findsNothing);
    expect(find.text('Available ID'), findsOneWidget);
    expect(find.text('Available document'), findsOneWidget);
  });
  testWidgets('landing keeps the compact empty state and existing Directory', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: RoadmapScreen())),
    );
    await tester.pumpAndSettle();
    expect(find.text('My Journey'), findsOneWidget);
    expect(find.text('No active ID journey yet'), findsOneWidget);
    expect(find.text('Build My ID Journey'), findsOneWidget);
    await tester.ensureVisible(find.text('Open ID Directory'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open ID Directory'));
    await tester.pumpAndSettle();
    expect(find.byType(IdsScreen), findsOneWidget);
  });

  testWidgets('several targets can be selected and deselected', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BuildRoadmapScreen(
          loadIds: () async => [
            catalog(55, 'Passport'),
            catalog(56, 'National ID'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ElevatedButton>(
            find.widgetWithText(ElevatedButton, 'Continue'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Passport'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('National ID'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_box_rounded), findsNWidgets(2));
    await tester.tap(find.text('Passport'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
    await tester.tap(find.text('Passport'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final confirmation = tester.widget<ConfirmDocumentsScreen>(
      find.byType(ConfirmDocumentsScreen),
    );
    expect(confirmation.targetCatalogIds, [56, 55]);
    expect(confirmation.targetIds, ['National ID', 'Passport']);
  });

  testWidgets('search and typed document selection reach the real Journey', (
    tester,
  ) async {
    final records = [
      catalog(55, 'Philippine Passport'),
      GovernmentIdDetails.fromJson({
        'id': 55,
        'name': 'PSA Birth Certificate',
        'record_type': 'document',
        'guidance_mode': 'guided',
      }),
      GovernmentIdDetails.fromJson({
        'id': 99,
        'name': 'Hidden document',
        'record_type': 'document',
        'guidance_mode': 'informational_only',
      }),
    ];
    await tester.pumpWidget(
      MaterialApp(home: BuildRoadmapScreen(loadIds: () async => records)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Build My ID Journey'), findsOneWidget);
    expect(
      find.text('Only items with a guided acquisition are shown.'),
      findsNothing,
    );
    expect(find.text('Hidden document'), findsNothing);
    await tester.tap(find.text('Philippine Passport'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Philippine Passport')); // Deselects it again.
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'birth');
    await tester.pumpAndSettle();
    expect(find.text('Philippine Passport'), findsNothing);
    expect(find.text('PSA Birth Certificate'), findsOneWidget);
    await tester.tap(find.text('PSA Birth Certificate'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final confirmation = tester.widget<ConfirmDocumentsScreen>(
      find.byType(ConfirmDocumentsScreen),
    );
    expect(confirmation.targetCatalogIds, isEmpty);
    expect(confirmation.targetDocumentIds, [55]);
    expect(confirmation.targetIds, ['PSA Birth Certificate']);
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to load your ID journey.'), findsNothing);
    expect(find.text('Document 55'), findsNWidgets(2));
  });

  testWidgets(
    'helper opens the existing Directory even without eligible targets',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: BuildRoadmapScreen(loadIds: () async => [])),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Open ID Directory'));
      await tester.tap(find.text('Open ID Directory'));
      await tester.pumpAndSettle();
      expect(find.byType(IdsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'allowed candidates retain other metadata and real IDs reach the suggested journey',
    (tester) async {
      final records = [
        catalog(55, 'Allowed', include: true),
        catalog(70, 'Excluded', include: false),
        catalog(56, 'Legacy'),
      ];
      await tester.pumpWidget(
        MaterialApp(home: BuildRoadmapScreen(loadIds: () async => records)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Allowed'), findsOneWidget);
      expect(find.text('Legacy'), findsOneWidget);
      expect(find.text('Excluded'), findsNothing);
      expect(
        tester
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Continue'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Allowed'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final confirmation = tester.widget<ConfirmDocumentsScreen>(
        find.byType(ConfirmDocumentsScreen),
      );
      expect(confirmation.targetIds, ['Allowed']);
      expect(confirmation.targetCatalogIds, [55]);
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final suggested = tester.widget<SuggestedRoadmapScreen>(
        find.byType(SuggestedRoadmapScreen),
      );
      expect(suggested.targetCatalogIds, [55]);
      expect(find.text('Birth Certificate'), findsNothing);
      expect(find.text('PhilSys National ID Registration'), findsNothing);
      final target = find.byKey(
        const ValueKey('suggested-step-government_id-55'),
      );
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<IdDetailsScreen>(find.byType(IdDetailsScreen))
            .governmentId,
        55,
      );
    },
  );

  testWidgets(
    'availability and inclusion jointly filter only acquisition targets',
    (tester) async {
      final records = [
        catalog(
          1,
          'Available target',
          include: true,
          availability: 'available',
        ),
        catalog(
          2,
          'Conditional target',
          include: true,
          availability: 'limited_conditional',
        ),
        catalog(
          3,
          'Temporary target',
          include: true,
          availability: 'temporarily_unavailable',
        ),
        catalog(
          4,
          'Discontinued target',
          include: true,
          availability: 'discontinued',
        ),
        catalog(
          5,
          'Opted out target',
          include: false,
          availability: 'available',
        ),
        catalog(6, 'Legacy target'),
        catalog(
          7,
          'Informational toggle yes',
          include: true,
          guidance: 'informational_only',
        ),
        catalog(
          8,
          'Informational toggle no',
          include: false,
          guidance: 'informational_only',
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(home: BuildRoadmapScreen(loadIds: () async => records)),
      );
      await tester.pumpAndSettle();
      for (final name in [
        'Available target',
        'Conditional target',
        'Legacy target',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
      for (final name in [
        'Temporary target',
        'Discontinued target',
        'Opted out target',
        'Informational toggle yes',
        'Informational toggle no',
      ]) {
        expect(find.text(name), findsNothing);
      }
    },
  );

  testWidgets(
    'changing informational record back to guided restores candidacy without changing the toggle',
    (tester) async {
      for (final guidance in ['informational_only', 'guided']) {
        final record = catalog(
          8,
          'Restored guidance',
          include: true,
          availability: 'available',
          guidance: guidance,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BuildRoadmapScreen(
              key: UniqueKey(),
              loadIds: () async => [record],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Restored guidance'),
          guidance == 'guided' ? findsOneWidget : findsNothing,
        );
        expect(record.includeInSmartSequencing, isTrue);
      }
    },
  );

  testWidgets(
    'availability changes hide and restore the same target on catalog reload',
    (tester) async {
      for (final availability in [
        'available',
        'temporarily_unavailable',
        'discontinued',
        'available',
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: BuildRoadmapScreen(
              key: UniqueKey(),
              loadIds: () async => [
                catalog(
                  8,
                  'Changing target',
                  include: true,
                  availability: availability,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Changing target'),
          availability == 'available' ? findsOneWidget : findsNothing,
        );
      }
    },
  );

  testWidgets(
    'unavailable and discontinued records remain in the normal directory',
    (tester) async {
      final records = [
        catalog(
          1,
          'Temporary reference',
          availability: 'temporarily_unavailable',
        ),
        catalog(2, 'Discontinued reference', availability: 'discontinued'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IdsScreen(loadIds: () async => records)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'reference');
      await tester.pumpAndSettle();
      expect(find.text('Temporary reference'), findsWidgets);
      expect(find.text('Discontinued reference'), findsWidgets);
    },
  );

  testWidgets('normal directory still displays excluded record', (
    tester,
  ) async {
    final excluded = catalog(70, 'Excluded reference', include: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: IdsScreen(loadIds: () async => [excluded])),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'reference');
    await tester.pumpAndSettle();
    expect(find.text('Excluded reference'), findsWidgets);
  });

  testWidgets(
    'all excluded gives empty state and reloading after re-inclusion restores candidacy',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BuildRoadmapScreen(
            key: const ValueKey(false),
            loadIds: () async => [
              catalog(70, 'Restored record', include: false),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ElevatedButton>(
              find.widgetWithText(ElevatedButton, 'Continue'),
            )
            .onPressed,
        isNull,
      );
      expect(find.textContaining('No acquisition targets'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: BuildRoadmapScreen(
            key: const ValueKey(true),
            loadIds: () async => [
              catalog(70, 'Restored record', include: true),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Restored record'), findsOneWidget);
    },
  );

  testWidgets(
    'catalog errors show retry without falling back to hardcoded targets',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: BuildRoadmapScreen(
            loadIds: () async {
              if (++calls == 1) throw Exception('Offline');
              return [catalog(1, 'Retry success')];
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Unable to load ID journey candidates.'),
        findsOneWidget,
      );
      expect(find.text('Passport ID'), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Retry success'), findsOneWidget);
      expect(calls, 2);
    },
  );
}
