import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/core/widgets/app_dialog.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'shared dialog matches logout surface and preserves actions dark=$dark',
      (tester) async {
        bool? answer;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    answer = await showDialog<bool>(
                      context: context,
                      builder: (context) => AppDialog(
                        title: const Text('Confirm choice?'),
                        content: const Text(
                          'Your previous progress stays saved.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Confirm'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
        expect(
          dialog.backgroundColor,
          (dark ? AppTheme.darkTheme : AppTheme.lightTheme).colorScheme.surface,
        );
        expect(
          (dialog.shape as RoundedRectangleBorder).borderRadius,
          BorderRadius.circular(24),
        );
        expect(dialog.titleTextStyle?.fontSize, 20);
        expect(find.widgetWithText(FilledButton, 'Confirm'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(answer, false);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(answer, true);
      },
    );
  }

  testWidgets('long dialog remains scrollable and actions fit large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: AppDialog(
            title: const Text('Confirm requirement'),
            content: Text(
              List.filled(
                20,
                'Check the required evidence before confirming.',
              ).join('\n'),
            ),
            actions: [
              TextButton(onPressed: () {}, child: const Text('Cancel')),
              const FilledButton(onPressed: null, child: Text('Confirm')),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
      isTrue,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}
