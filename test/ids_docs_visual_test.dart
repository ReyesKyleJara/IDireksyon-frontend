import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/profile/manage_inventory_screen.dart';
import 'package:idireksyon_frontend/features/profile/my_ids_documents_screen.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader('Google Sans')
          ..addFont(rootBundle.load('assets/fonts/GoogleSans-Regular.woff2')))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  for (final dark in [false, true]) {
    testWidgets('collection and edit layouts remain usable dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final previous = AuthService.instance;
      final auth = AuthService(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'data': {
                'government_ids': [
                  for (final (i, name) in [
                    '4Ps Beneficiary ID',
                    'Alien Certificate of Registration Identity Card (ACR I-Card)',
                    'Barangay ID',
                    "Driver’s License (Non-Professional)",
                    "Driver’s License (Professional)",
                    'PhilSys National ID',
                    'Postal ID',
                  ].indexed)
                    {
                      'id': i + 1,
                      'name': name,
                      'owned': [3, 5, 6].contains(i),
                    },
                ],
                'documents': [
                  for (final (i, name) in [
                    'PSA Birth Certificate',
                    'PSA Marriage Certificate',
                    'PSA Death Certificate',
                    'Certificate of No Death (CENODEATH)',
                    "Voter’s Certification",
                    'Certificate of Indigency',
                    'Certificate of Residency',
                  ].indexed)
                    {
                      'id': i + 1,
                      'name': name,
                      'owned': [0, 4].contains(i),
                    },
                ],
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      )..token = 'resident';
      AuthService.instance = auth;
      addTearDown(() {
        AuthService.instance = previous;
        auth.dispose();
      });
      final boundary = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: RepaintBoundary(
            key: boundary,
            child: const MyIdsDocumentsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('IDs (3)'), findsOneWidget);
      expect(find.text('Documents (2)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      Future<void> capture(String name) async {
        if (Platform.environment['IDS_DOCS_PREVIEW'] != '1') return;
        await tester.runAsync(() async {
          final image =
              await (boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '/private/tmp/idireksyon-$name-${dark ? 'dark' : 'light'}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('collection');
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: RepaintBoundary(
            key: boundary,
            child: const ManageInventoryScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('3 of 7 selected'), findsOneWidget);
      await capture('edit-ids');
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      expect(find.text('2 of 7 selected'), findsOneWidget);
      await capture('edit-documents');
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(find.text('7 of 7 selected'), findsOneWidget);
      await tester.tap(find.text('IDs'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 7 selected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
