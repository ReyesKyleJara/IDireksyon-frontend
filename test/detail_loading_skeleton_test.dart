import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';
import 'package:idireksyon_frontend/models/government_id.dart';

void main() {
  for (final type in ['government_id', 'document']) {
    for (final dark in [false, true]) {
      testWidgets('$type details show a skeleton while loading; dark=$dark', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 650);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final pending = Completer<GovernmentIdDetails>();
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: IdDetailsScreen(
              idName: 'Example',
              governmentId: 1,
              recordType: type,
              loadDetail: (_) => pending.future,
            ),
          ),
        );
        expect(
          find.byKey(const ValueKey('detail-loading-skeleton')),
          findsOneWidget,
        );
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
        pending.complete(
          GovernmentIdDetails.fromJson({
            'id': 1,
            'name': 'Example',
            'record_type': type,
          }),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('detail-loading-skeleton')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('detail-brand-header')),
          findsOneWidget,
        );
      });
    }
  }
}
