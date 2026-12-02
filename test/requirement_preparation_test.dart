import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idireksyon_frontend/core/auth/auth_service.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/ids/requirements_tab.dart';
import 'package:idireksyon_frontend/features/ids/inventory_readiness_card.dart';
import 'package:idireksyon_frontend/features/profile/my_ids_documents_screen.dart';
import 'package:idireksyon_frontend/models/government_id.dart';

GovernmentIdDetails fixture({int id = 55, String type = 'government_id'}) =>
    GovernmentIdDetails.fromJson({
      'id': id,
      'record_type': type,
      'name': 'Target $id',
      'requirement_sets': [
        {
          'id': id,
          'application_type': 'new',
          'applicant_type': 'all',
          'groups': [
            {
              'id': id,
              'title': 'Supporting requirements',
              'condition_type': 'always',
              'ways': [
                {
                  'id': id,
                  'required_count': 2,
                  'items': [
                    {
                      'id': id * 10,
                      'type': 'government_id',
                      'government_id_id': 1,
                      'name': 'National ID',
                    },
                    {
                      'id': id * 10 + 1,
                      'type': 'custom',
                      'name': 'Completed application form',
                      'instructions': 'Bring the completed and signed form.',
                    },
                  ],
                },
              ],
            },
          ],
        },
      ],
    });

void main() {
  late AuthService previous;
  late AuthService auth;
  late Map<String, Map<int, bool>> stored;
  late List<http.Request> writes;
  late List<int> owned;
  Completer<http.Response>? pending;
  var fail = false;

  setUp(() {
    previous = AuthService.instance;
    stored = {};
    writes = [];
    owned = [];
    fail = false;
    pending = null;
    auth = AuthService(
      baseUrl: 'http://localhost/api',
      client: MockClient((request) async {
        if (request.url.path.endsWith('/journeys/1/resolution')) {
          if (fail) return http.Response('{}', 503);
          final change = jsonDecode(request.body)['resolution'];
          stored.putIfAbsent(
            'government_id:55',
            () => {},
          )[change['item_id'] as int] = change['unconfirm'] != true;
          return http.Response(jsonEncode({'data': <String, dynamic>{}}), 200);
        }
        if (request.url.path.endsWith('/inventory')) {
          expectSync(
            request.method,
            'GET',
          ); // Ownership is added atomically by the preparation endpoint.
          return http.Response(
            jsonEncode({
              'data': {
                'government_ids': [
                  {'id': 1, 'name': 'National ID', 'owned': owned.contains(1)},
                ],
                'documents': [],
              },
            }),
            200,
          );
        }
        final parts = request.url.pathSegments;
        expectSync(parts[2], 'requirement-preparation');
        final type = parts[3];
        final id = int.parse(parts[4]);
        final key = '$type:$id';
        final selections = stored.putIfAbsent(key, () => {});
        var inventoryUpdated = false;
        if (request.method == 'PUT') {
          writes.add(request);
          if (pending != null) return pending!.future;
          if (fail) return http.Response('{}', 503);
          final body = jsonDecode(request.body);
          selections[body['item_id'] as int] = body['prepared'] as bool;
          if (body['item_id'] == id * 10 &&
              body['prepared'] == true &&
              body['add_to_inventory'] == true &&
              !owned.contains(1)) {
            owned.add(1);
            inventoryUpdated = true;
          }
        }
        final effective = <int, bool>{
          if (owned.contains(1)) id * 10: true,
          ...selections,
        };
        return http.Response(
          jsonEncode({
            'data': {
              'record_type': type,
              'record_id': id,
              'inventory_updated': inventoryUpdated,
              'items': [
                for (final entry in effective.entries)
                  {'item_id': entry.key, 'prepared': entry.value},
              ],
            },
          }),
          200,
        );
      }),
    )..token = 'resident';
    AuthService.instance = auth;
  });

  tearDown(() {
    AuthService.instance = previous;
    auth.dispose();
  });

  Future<void> openGroup(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('Supporting requirements').hitTestable(),
      100,
      scrollable: find
          .descendant(
            of: find.byType(RequirementsTab),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Supporting requirements').hitTestable());
    await tester.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester tester, {
    int id = 55,
    String type = 'government_id',
    bool overview = false,
    double scale = 1,
  }) async {
    final record = fixture(id: id, type: type);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          // In the app the card scrolls inside the Overview tab's list; here
          // it scrolls within at most half the screen, above the checklist.
          body: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                if (overview)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight / 2,
                    ),
                    child: SingleChildScrollView(
                      child: ApplicationPreparationCard(record: record),
                    ),
                  ),
                Expanded(child: RequirementsTab(governmentId: record)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openGroup(tester);
  }

  Checkbox box(WidgetTester tester, int id) =>
      tester.widget<Checkbox>(find.byKey(ValueKey('prepare-item-$id')));
  Future<void> tapItem(WidgetTester tester, int id) async {
    final control = find.byKey(ValueKey('prepare-item-$id'));
    await tester.scrollUntilVisible(
      control.hitTestable(),
      100,
      scrollable: find
          .descendant(
            of: find.byType(RequirementsTab),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester, {bool remove = false}) async {
    final action = find.text(
      remove ? 'Remove from checklist' : 'Yes, mark as prepared',
    );
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    if (find.text('Yes, add it').evaluate().isNotEmpty) {
      await tester.tap(find.text('Yes, add it'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'both confirmation dialogs match the compact white and navy app styling',
    (tester) async {
      final font = FontLoader('Google Sans')
        ..addFont(rootBundle.load('assets/fonts/GoogleSans-Regular.woff2'));
      await font.load();
      await show(tester);
      for (final prepared in [false, true]) {
        await tapItem(tester, 550);
        final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
        expect(dialog.backgroundColor, Colors.white);
        expect(dialog.surfaceTintColor, Colors.transparent);
        expect(dialog.titleTextStyle!.color, AppTheme.navy);
        expect(dialog.titleTextStyle!.fontSize, 20);
        expect(dialog.contentTextStyle!.fontSize, 14);
        expect(
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(AlertDialog),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .width,
          lessThanOrEqualTo(420),
        );
        final primary = tester.widget<FilledButton>(
          find.widgetWithText(
            FilledButton,
            prepared ? 'Remove from checklist' : 'Yes, mark as prepared',
          ),
        );
        expect(
          primary.style!.backgroundColor!.resolve({}),
          AppTheme.primaryBlue,
        );
        expect(primary.style!.foregroundColor!.resolve({}), Colors.white);
        await confirm(tester, remove: prepared);
      }
    },
  );

  testWidgets(
    'Cancel preserves state; confirming saves preparation and linked inventory together',
    (tester) async {
      await show(tester);
      expect(find.text('In your inventory'), findsNothing);
      expect(box(tester, 550).value, isFalse);
      await tapItem(tester, 550);
      expect(find.text('Confirm requirement'), findsOneWidget);
      expect(
        find.text(
          'Are you sure you already have this requirement and want to mark it as prepared for this application?',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'This updates preparation in your checklist and ID Journeys for this application. Items already in My IDs & Documents stay saved.',
        ),
        findsOneWidget,
      );
      expect(writes, isEmpty);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(box(tester, 550).value, isFalse);
      expect(find.text('To prepare'), findsOneWidget);
      await tapItem(tester, 550);
      await confirm(tester);
      expect(box(tester, 550).value, isTrue);
      expect(find.text('1 of 2 prepared'), findsOneWidget);
      expect(writes, hasLength(1));
      expect(auth.inventoryRevision, 1);
      expect(owned, [1]);
      expect(find.text('In your inventory'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await show(tester);
      expect(box(tester, 550).value, isTrue);
      expect(find.text('1 of 2 prepared'), findsOneWidget);
    },
  );

  testWidgets(
    'owned defaults refresh both the checklist and yellow percentage',
    (tester) async {
      owned = [1];
      await show(tester, overview: true);
      expect(box(tester, 550).value, isTrue);
      expect(find.text('50%'), findsOneWidget);
      owned = [];
      auth.inventoryRevision++;
      auth.user = {'id': 1};
      await tester.pumpAndSettle();
      expect(box(tester, 550).value, isFalse);
      expect(find.text('0%'), findsOneWidget);
      expect(writes, isEmpty);
    },
  );

  testWidgets(
    'unchecking requires confirmation and autosaves while retaining owned Inventory',
    (tester) async {
      owned = [1];
      await show(tester);
      expect(box(tester, 550).value, isTrue);
      expect(writes, isEmpty);
      expect(find.text('In your inventory'), findsOneWidget);
      await tapItem(tester, 550);
      expect(find.text('Remove from checklist?'), findsOneWidget);
      expect(
        find.text(
          'This requirement is already added to your Own IDs/Documents. Unchecking it only removes it from this application’s checklist.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'This updates preparation in your checklist and ID Journeys for this application. Items already in My IDs & Documents stay saved.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(box(tester, 550).value, isTrue);
      expect(writes, isEmpty);
      await tapItem(tester, 550);
      await confirm(tester, remove: true);
      expect(box(tester, 550).value, isFalse);
      expect(find.text('In your inventory'), findsOneWidget);
      expect(owned, [1]);
      expect(stored['government_id:55']![550], isFalse);
      await tester.pumpWidget(const SizedBox());
      await show(tester);
      expect(box(tester, 550).value, isFalse);
      expect(owned, [1]);
    },
  );

  testWidgets(
    'custom preparation persists and Overview refreshes immediately after saved changes',
    (tester) async {
      stored['government_id:55'] = {550: true};
      await show(tester, overview: true);
      expect(find.text('50%'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .color,
        AppTheme.accentGold,
      );
      expect(find.text('0 of 1 required groups prepared'), findsOneWidget);
      expect(find.text('0 of 1 prepared'), findsOneWidget);
      await tapItem(tester, 551);
      await confirm(tester);
      expect(box(tester, 551).value, isTrue);
      expect(find.text('1 of 1 required groups prepared'), findsOneWidget);
      expect(find.text('1 of 1 prepared'), findsOneWidget);
      expect(stored['government_id:55']![551], isTrue);
      expect(find.text('100%'), findsOneWidget);
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .value,
        1,
      );
      await tester.pumpWidget(const SizedBox());
      await show(tester);
      expect(box(tester, 551).value, isTrue);
      expect(box(tester, 551).value, isTrue);
    },
  );

  testWidgets(
    'different targets and target types preserve separate selections',
    (tester) async {
      stored['government_id:55'] = {550: true};
      await show(tester);
      expect(box(tester, 550).value, isTrue);
      await show(tester, id: 56);
      expect(box(tester, 560).value, isFalse);
      await show(tester, type: 'document');
      expect(box(tester, 550).value, isFalse);
      await show(tester);
      expect(box(tester, 550).value, isTrue);
      expect(writes, isEmpty);
    },
  );

  testWidgets(
    'failed autosave rolls back optimistic state and leaves inventory and saved readiness unchanged',
    (tester) async {
      await show(tester);
      pending = Completer<http.Response>();
      await tapItem(tester, 551);
      await tester.tap(find.text('Yes, mark as prepared'));
      await tester.pumpAndSettle();
      expect(box(tester, 551).value, isTrue);
      expect(find.text('Saving…'), findsOneWidget);
      expect(box(tester, 550).onChanged, isNull);
      pending!.complete(http.Response('{}', 503));
      await tester.pumpAndSettle();
      expect(box(tester, 551).value, isFalse);
      expect(find.text('To prepare'), findsOneWidget);
      expect(
        find.text(
          'Could not save your checklist. Your previous selection was restored. Please try again.',
        ),
        findsOneWidget,
      );
      expect(stored['government_id:55'], isEmpty);
      expect(auth.preparationRevision, 0);
      expect(owned, isEmpty);
    },
  );

  testWidgets('failed uncheck restores the previous prepared selection', (
    tester,
  ) async {
    stored['government_id:55'] = {550: true};
    await show(tester);
    fail = true;
    await tapItem(tester, 550);
    await confirm(tester, remove: true);
    expect(box(tester, 550).value, isTrue);
    expect(stored['government_id:55']![550], isTrue);
    expect(owned, isEmpty);
  });

  testWidgets(
    'checking a requirement refreshes an already mounted My IDs and Documents screen',
    (tester) async {
      final selected = ValueNotifier(0);
      addTearDown(selected.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ValueListenableBuilder<int>(
            valueListenable: selected,
            builder: (context, index, child) => IndexedStack(
              index: index,
              children: [
                Scaffold(body: RequirementsTab(governmentId: fixture())),
                const MyIdsDocumentsScreen(),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openGroup(tester);
      await tapItem(tester, 550);
      await confirm(tester);
      expect(box(tester, 550).value, isTrue);
      selected.value = 1;
      await tester.pumpAndSettle();
      expect(find.text('National ID'), findsOneWidget);
      expect(owned, [1]);
      expect(auth.inventoryRevision, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'declining inventory still saves preparation, while dismissing cancels',
    (tester) async {
      await show(tester);
      await tapItem(tester, 550);
      await tester.tap(find.text('Yes, mark as prepared'));
      await tester.pumpAndSettle();
      expect(find.text('Add to My IDs & Documents?'), findsOneWidget);
      expect(writes, isEmpty);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(box(tester, 550).value, isFalse);
      expect(writes, isEmpty);
      await tapItem(tester, 550);
      await tester.tap(find.text('Yes, mark as prepared'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No, just mark prepared'));
      await tester.pumpAndSettle();
      expect(box(tester, 550).value, isTrue);
      expect(owned, isEmpty);
      expect(auth.inventoryRevision, 0);
      expect(auth.preparationRevision, 1);
      expect(jsonDecode(writes.single.body)['add_to_inventory'], isFalse);
    },
  );

  testWidgets(
    'journey preparation and undo refresh a mounted checklist and Overview',
    (tester) async {
      await show(tester, overview: true);
      for (final prepared in [true, false]) {
        await auth.resolveJourneyStep(1, {
          'key': 'government_id:55:set:55:group:55',
          'item_id': 551,
          if (!prepared) 'unconfirm': true,
        });
        await tester.pumpAndSettle();
        expect(box(tester, 551).value, prepared);
        expect(find.text(prepared ? '50%' : '0%'), findsOneWidget);
      }
      final revision = auth.preparationRevision;
      fail = true;
      await expectLater(
        auth.resolveJourneyStep(1, {'item_id': 551}),
        throwsA(isA<AuthException>()),
      );
      expect(auth.preparationRevision, revision);
      expect(auth.inventoryRevision, 0);
    },
  );

  testWidgets('narrow large-text layout and both dialogs remain usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await show(tester, scale: 2, overview: true);
    await tapItem(tester, 551);
    await confirm(tester);
    await tapItem(tester, 551);
    await confirm(tester, remove: true);
    expect(box(tester, 551).value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
