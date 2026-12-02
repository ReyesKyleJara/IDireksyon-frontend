import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/catalog_image.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/features/roadmap/roadmap_widgets.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';
import 'package:idireksyon_frontend/features/roadmap/suggested_journey_view.dart';

import 'fixtures/roadmap_auth.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Google Sans')
      ..addFont(rootBundle.load('assets/fonts/GoogleSans-Regular.woff2'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets('completed guide steps use green checks', (tester) async {
    final plan = RoadmapPlan.fromJson(
      planData(
        [1],
        [
          {
            ...planStep(1, 'Passport'),
            'application_steps': [
              {'id': 7, 'title': 'Book appointment'},
              {'id': 8, 'title': 'Submit application'},
            ],
          },
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RoadmapJourneySections(
              timeline: true,
              steps: plan.steps,
              targetKeys: const {'government_id:1'},
              completed: const {'government_id:1:guide:7'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final completedRow = find.byKey(
      const ValueKey('roadmap-guide-government_id:1-7'),
    );
    final check = find.descendant(
      of: completedRow,
      matching: find.byIcon(Icons.check_circle_rounded),
    );
    expect(check, findsOneWidget);
    expect(tester.widget<Icon>(check).color, const Color(0xFF237A3B));
    final pendingRow = find.byKey(
      const ValueKey('roadmap-guide-government_id:1-8'),
    );
    expect(
      find.descendant(
        of: pendingRow,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsNothing,
    );
  });

  testWidgets('long timeline expands and scrolls without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final plan = RoadmapPlan.fromJson(
      planData(
        [1],
        [
          {
            ...planStep(1, 'Philippine Passport'),
            'confirmed_preparation': [
              for (var i = 1; i <= 8; i++)
                {
                  'kind': 'requirement',
                  'key': 'government_id:1:set:3:group:$i',
                  'group_id': i,
                  'owner_key': 'government_id:1',
                  'name': 'Requirement $i with a longer description',
                  'preparation_status': 'pending',
                },
            ],
          },
        ],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: RoadmapJourneySections(
              timeline: true,
              steps: plan.steps,
              targetKeys: const {'government_id:1'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prepare your requirements'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('Prepare your requirements'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      expect(tester.takeException(), isNull);
    }
    await tester.ensureVisible(
      find.text('Requirement 8 with a longer description'),
    );
    expect(
      find.text('Requirement 8 with a longer description'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
  for (final dark in [false, true]) {
    testWidgets(
      'active layout shares target card without changing saved progress dark=$dark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final journey = IdJourney.fromJson({
          'id': 1,
          'plan': planData(
            [2],
            [
              planStep(
                1,
                'PSA Birth Certificate',
                type: 'document',
                selected: false,
              ),
              {
                ...planStep(2, 'Philippine Passport'),
                'journey_version': 1,
                'image_url': null,
              },
            ],
          ),
          'completed_step_identities': ['document:1'],
        });
        final boundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: RepaintBoundary(
              key: boundary,
              child: Scaffold(body: ActiveJourneyScreen(journeys: [journey])),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(RoadmapGoalCard), findsOneWidget);
        expect(find.byType(CatalogImage), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('1 of 2 completed'), findsOneWidget);
        expect(find.text('Overall Progress'), findsOneWidget);
        expect(find.text('Your ID journey'), findsOneWidget);
        expect(find.text('Current step'), findsOneWidget);
        expect(journey.completedStepIdentities, {'document:1'});
        expect(tester.takeException(), isNull);
        if (Platform.environment['ROADMAP_LAYOUT_SCREENSHOT'] == '1') {
          await tester.runAsync(() async {
            final image =
                await (boundary.currentContext!.findRenderObject()
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await File(
              '/private/tmp/active-journey-${dark ? 'dark' : 'light'}.png',
            ).writeAsBytes(png!.buffer.asUint8List());
            image.dispose();
          });
        }
      },
    );
  }
}
