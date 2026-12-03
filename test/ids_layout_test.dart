import 'package:idireksyon_frontend/core/widgets/page_skeleton.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/ids/ids_screen.dart';
import 'package:idireksyon_frontend/models/government_id.dart';

void main() {
  testWidgets(
    'CMS category chips slide horizontally and combine with search and type',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdsScreen(
              loadIds: () async => [
                GovernmentIdDetails.fromJson({
                  'id': 1,
                  'name': 'Identity sample',
                  'category': 'Identity ID',
                }),
                GovernmentIdDetails.fromJson({
                  'id': 2,
                  'name': 'Tax sample',
                  'category': 'Tax ID',
                }),
                GovernmentIdDetails.fromJson({
                  'id': 3,
                  'name': 'Travel sample',
                  'category': 'Travel Document',
                }),
                GovernmentIdDetails.fromJson({
                  'id': 4,
                  'name': 'Certificate sample',
                  'record_type': 'document',
                  'category': 'Civil Registry',
                }),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final categories = find.byKey(
        const ValueKey('directory-category-scroll'),
      );
      expect(
        tester.widget<SingleChildScrollView>(categories).scrollDirection,
        Axis.horizontal,
      );
      expect(
        tester.getCenter(find.text('All')).dy,
        tester.getCenter(find.text('Identity ID')).dy,
      );
      expect(find.text('All categories'), findsNothing);
      await tester.drag(categories, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tax ID'));
      await tester.pumpAndSettle();
      expect(find.text('Tax sample'), findsOneWidget);
      expect(find.text('Identity sample'), findsNothing);
      await tester.enterText(find.byType(TextField), 'no match');
      await tester.pumpAndSettle();
      expect(find.text('Tax sample'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.drag(categories, const Offset(1000, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      expect(find.text('Certificate sample'), findsOneWidget);
      expect(find.text('Tax ID'), findsNothing);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Documents'))
            .selected,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('filters scroll away with search and return on reverse scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdsScreen(
            loadIds: () async => [
              for (var i = 0; i < 20; i++)
                GovernmentIdDetails.fromJson({'id': i, 'name': 'Record $i'}),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('IDs'));
    await tester.pumpAndSettle();
    final scroll = find.byType(CustomScrollView);
    await tester.drag(scroll, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('All').hitTestable(), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tester.drag(scroll, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byType(TextField)).dy, greaterThan(0));
    expect(tester.getTopLeft(find.text('All')).dy, greaterThan(0));
  });

  testWidgets('Directory finds catalog records by their optional acronym', (
    tester,
  ) async {
    final record = GovernmentIdDetails.fromJson({
      'id': 1,
      'name': 'Alien Certificate of Registration Identity Card',
      'acronym': 'ACR I-Card',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: IdsScreen(loadIds: () async => [record])),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'acr i-card');
    await tester.pumpAndSettle();

    expect(
      find.text('Alien Certificate of Registration Identity Card (ACR I-Card)'),
      findsOneWidget,
    );
    expect(
      record.officialName,
      'Alien Certificate of Registration Identity Card',
    );
    expect(
      GovernmentIdDetails.formatName(record.name, record.acronym),
      record.name,
    );
  });

  for (final dark in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Directory fits narrow screen: dark=$dark, scale=$scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: IdsScreen(
                loadIds: () async => [
                  GovernmentIdDetails.fromJson({
                    'id': 34,
                    'name': 'Philippine Passport',
                    'description': 'Travel document',
                  }),
                  GovernmentIdDetails.fromJson({
                    'id': 5,
                    'name': 'National ID',
                    'description': 'Identification',
                  }),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Recommended for you'), findsNothing);
        final active = tester.widget<ChoiceChip>(
          find.widgetWithText(ChoiceChip, 'All'),
        );
        expect(
          active.selectedColor,
          (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme.primary,
        );
        expect(
          (dark ? AppTheme.darkTheme : AppTheme.lightTheme)
              .colorScheme
              .tertiary,
          AppTheme.accentGold,
        );
        await tester.scrollUntilVisible(
          find.text('National ID'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Commonly Needed'), findsNothing);
        await tester.ensureVisible(find.text('National ID'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Philippine Passport'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Philippine Passport'), findsWidgets);
        expect(find.text('Browse IDs'), findsNothing);
        expect(find.byType(CustomScrollView), findsOneWidget);
        if (dark) {
          final title = tester.widget<Text>(
            find.text('Philippine Passport').first,
          );
          expect(title.style!.color!.computeLuminance(), greaterThan(0.5));
          final cards = tester
              .widgetList<Material>(
                find.descendant(
                  of: find.byType(IdsScreen),
                  matching: find.byType(Material),
                ),
              )
              .where(
                (material) =>
                    material.shape is RoundedRectangleBorder &&
                    material.color != null,
              );
          expect(cards, isNotEmpty);
          for (final card in cards) {
            expect(card.color!.computeLuminance(), lessThan(0.2));
          }
        }
      });
    }
  }
  testWidgets(
    'shows directory heading and search while the first request is pending',
    (tester) async {
      final pending = Completer<List<GovernmentIdDetails>>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IdsScreen(loadIds: () => pending.future)),
        ),
      );
      expect(find.text('Directory'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(PageSkeleton), findsOneWidget);
      pending.complete([]);
      await tester.pumpAndSettle();
      expect(find.text('Nothing here yet'), findsOneWidget);
      expect(find.byType(PageSkeleton), findsNothing);
    },
  );

  testWidgets(
    'full catalog search and filters include hidden documents and references',
    (tester) async {
      final records = [
        GovernmentIdDetails.fromJson({'id': 1, 'name': 'National ID'}),
        GovernmentIdDetails.fromJson({
          'id': 1,
          'name': 'NBI Clearance',
          'record_type': 'document',
        }),
        GovernmentIdDetails.fromJson({
          'id': 9,
          'name': 'Rare reference',
          'record_type': 'document',
          'guidance_mode': 'informational_only',
          'issued_by': 'Special Agency',
        }),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: IdsScreen(loadIds: () async => records)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rare reference'), findsOneWidget);
      expect(find.text('All IDs'), findsNothing);
      expect(find.text('National ID'), findsOneWidget);
      expect(find.text('NBI Clearance'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Special Agency');
      await tester.pumpAndSettle();
      expect(find.text('Rare reference'), findsOneWidget);
      expect(find.text('National ID'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Documents'));
      await tester.pumpAndSettle();
      expect(find.text('NBI Clearance'), findsOneWidget);
      expect(find.text('Rare reference'), findsOneWidget);
      expect(find.text('National ID'), findsNothing);
      await tester.tap(find.widgetWithText(ChoiceChip, 'IDs'));
      await tester.pumpAndSettle();
      expect(find.text('National ID'), findsOneWidget);
      expect(find.text('NBI Clearance'), findsNothing);
    },
  );

  testWidgets(
    'missing readiness hides suggestions and offers no Ready Now filter',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdsScreen(
              loadIds: () async => [
                GovernmentIdDetails.fromJson({'id': 1, 'name': 'National ID'}),
              ],
              loadInventory: () async => {
                'government_ids': [],
                'documents': [],
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recommended for you'), findsNothing);
      expect(
        find.textContaining('Readiness suggestions are unavailable'),
        findsNothing,
      );
      expect(find.widgetWithText(ChoiceChip, 'Ready Now'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('all records are listed alphabetically across types', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdsScreen(
            loadIds: () async => [
              GovernmentIdDetails.fromJson({'id': 1, 'name': 'Zebra ID'}),
              GovernmentIdDetails.fromJson({
                'id': 2,
                'name': 'apple document',
                'record_type': 'document',
              }),
              GovernmentIdDetails.fromJson({'id': 3, 'name': 'Banana ID'}),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('apple document')).dy,
      lessThan(tester.getTopLeft(find.text('Banana ID')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Banana ID')).dy,
      lessThan(tester.getTopLeft(find.text('Zebra ID')).dy),
    );
    expect(find.text('Commonly Needed'), findsNothing);
    expect(find.text('Browse by Category'), findsNothing);
  });
}
