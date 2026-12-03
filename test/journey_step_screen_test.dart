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
    final font = FontLoader(AppTheme.fontFamily);
    for (final style in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      font.addFont(rootBundle.load('assets/fonts/Poppins-$style.ttf'));
    }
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
  for (final dark in [false, true]) {
    testWidgets('individual guide renders CMS content directly dark=$dark', (
      tester,
    ) async {
      final capture = Platform.environment['JOURNEY_SCREENSHOT'] == '1';
      await tester.binding.setSurfaceSize(
        capture ? const Size(390, 900) : const Size(320, 580),
      );
      final boundary = GlobalKey();
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final type = dark ? 'document' : 'government_id';
      const record = 'Sample credential';
      const summary = 'Read the service instructions before visiting.';
      const reminder = 'Keep the original receipt for collection.';
      final guide = [
        {'id': 11, 'title': 'Previous step'},
        {
          'id': 12,
          'title': 'Submit your application at the issuing office',
          'short_description': summary,
          'blocks': [
            {
              'type': 'instructions',
              'content': {
                'items': [
                  {
                    'body': {
                      'type': 'doc',
                      'content': [
                        {
                          'type': 'paragraph',
                          'content': [
                            {
                              'type': 'text',
                              'text': 'Bring your original form.',
                            },
                          ],
                        },
                      ],
                    },
                  },
                  {'body': 'Submit it at the counter.'},
                ],
              },
            },
            {
              'type': 'checklist',
              'section_title': 'Items for the visit',
              'content': {
                'items': [
                  {'body': 'Your receipt'},
                ],
              },
            },
            {
              'type': 'reminder',
              'content': {'body': reminder},
            },
            {
              'type': 'custom',
              'content': {
                'body': {
                  'type': 'doc',
                  'content': [
                    {
                      'type': 'bulletList',
                      'content': [
                        {
                          'type': 'listItem',
                          'content': [
                            {
                              'type': 'paragraph',
                              'content': [
                                {
                                  'type': 'text',
                                  'text': 'Photocopies can be kept separately.',
                                },
                              ],
                            },
                          ],
                        },
                      ],
                    },
                  ],
                },
              },
            },
            {
              'type': 'fees',
              'section_title': 'Omit this empty block',
              'content': <String, dynamic>{},
            },
            {
              'type': 'official_link',
              'content': {
                'label': 'Official website',
                'url': 'https://example.gov.ph',
              },
            },
          ],
        },
      ];
      final step = RoadmapPlanStep.fromJson({
        ...planStep(1, record, type: type),
        'journey_path': {'guide': guide},
        'application_steps': guide,
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(dark ? 1.35 : 1)),
            child: child!,
          ),
          home: RepaintBoundary(
            key: boundary,
            child: JourneyStepScreen(
              step: step,
              guideId: 12,
              onSave: (_, _) async => <String>{},
            ),
          ),
        ),
      );

      expect(find.text('Step 2'), findsOneWidget);
      expect(find.text('$record Application Guide · 2 steps'), findsOneWidget);
      expect(find.text('Journey step'), findsNothing);
      expect(find.text('Previous step'), findsNothing);
      expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
      expect(find.text(summary), findsOneWidget);
      expect(find.text('What to do'), findsOneWidget);
      expect(find.text('Bring your original form.'), findsOneWidget);
      expect(find.text('Submit it at the counter.'), findsOneWidget);
      expect(find.text('Items for the visit'), findsOneWidget);
      expect(find.text('Photocopies can be kept separately.'), findsOneWidget);
      expect(find.text(reminder), findsOneWidget);
      expect(find.text('Omit this empty block'), findsNothing);
      expect(find.text('View catalog details'), findsNothing);
      // Optional review artifact; no golden files are added to the repository.
      if (capture) {
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '/private/tmp/journey-step-preview-${dark ? 'dark' : 'light'}.png',
          ).writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      final completion = find.widgetWithText(FilledButton, 'Mark as Completed');
      final position = tester.getRect(completion);
      final link = find.widgetWithText(OutlinedButton, 'Open official website');
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      expect(link.hitTestable(), findsOneWidget);
      expect(tester.getRect(completion), position);
      expect(tester.takeException(), isNull);
    });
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
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: JourneyStepScreen(
          step: step,
          completedIdentities: const {},
          onSave: (identity, completed) async {
            completed ? saved.add(identity) : saved.remove(identity);
            return {...saved};
          },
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
    expect(find.text('Step 1'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 application steps completed'), findsOneWidget);
    await tester.tap(find.text('Prepare your documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo completion'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
