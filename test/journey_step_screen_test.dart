import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/features/roadmap/journey_step_screen.dart';
import 'package:idireksyon_frontend/features/roadmap/active_journey_view.dart';
import 'package:idireksyon_frontend/models/roadmap_plan.dart';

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
  for (final dark in [false, true]) {
    testWidgets(
      'new milestone cards stay compact and open details dark=$dark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final step = RoadmapPlanStep.fromJson({
          ...planStep(1, 'Sample ID'),
          'journey_version': 1,
        });
        RoadmapPlanStep? opened;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ActiveJourneyView(
                  title: 'Sample ID',
                  steps: [step],
                  onOpenStep: (value) => opened = value,
                  onComplete: (_) {},
                ),
              ),
            ),
          ),
        );
        expect(find.text('Mark as Completed'), findsNothing);
        expect(
          find.text(
            'Prepare this step first so you can continue your journey.',
          ),
          findsNothing,
        );
        await tester.tap(find.text('Sample ID').last);
        expect(opened, same(step));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('guide completion is confirmed, saved, and can be undone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final guide = [
      {
        'id': 11,
        'title': 'Prepare your documents',
        'short_description': 'Gather the required copies.',
        'blocks': [],
      },
      {
        'id': 12,
        'title': 'Visit the issuing office',
        'short_description': 'Bring your prepared documents.',
        'blocks': [],
      },
    ];
    final step = RoadmapPlanStep.fromJson({
      ...planStep(1, 'Sample ID'),
      'journey_path': {'guide': guide},
      'application_steps': guide,
    });
    final saved = <String>{};
    final boundary = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: RepaintBoundary(
          key: boundary,
          child: JourneyStepScreen(
            step: step,
            completedIdentities: const {},
            onSave: (identity, completed) async {
              completed ? saved.add(identity) : saved.remove(identity);
              return {...saved};
            },
          ),
        ),
      ),
    );
    expect(find.text('0 of 2 application steps completed'), findsOneWidget);
    await tester.tap(find.text('Prepare your documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark as Completed'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(saved, contains('government_id:1:guide:11'));
    expect(find.text('1 of 2 application steps completed'), findsOneWidget);
    await tester.tap(find.text('Undo completion'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    // Optional review artifact; no golden files are added to the repository.
    if (Platform.environment['JOURNEY_SCREENSHOT'] == '1') {
      await tester.runAsync(() async {
        final image =
            await (boundary.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('/private/tmp/journey-step-preview.png')
            .writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    }
    expect(tester.takeException(), isNull);
  });
}
