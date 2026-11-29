import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/theme/app_theme.dart';
import 'package:idireksyon_frontend/features/auth/account_form_page.dart';
import 'package:idireksyon_frontend/features/ids/id_details_screen.dart';
import 'package:idireksyon_frontend/models/government_id.dart';

void main() {
  test('theme status icons contrast with light and dark app bars', () {
    expect(
      AppTheme
          .lightTheme
          .appBarTheme
          .systemOverlayStyle!
          .statusBarIconBrightness,
      Brightness.dark,
    );
    expect(
      AppTheme
          .darkTheme
          .appBarTheme
          .systemOverlayStyle!
          .statusBarIconBrightness,
      Brightness.light,
    );
  });

  testWidgets('light account form uses dark icons even in dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const AccountFormPage(
          title: 'Title',
          subtitle: 'Subtitle',
          child: SizedBox(),
        ),
      ),
    );
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('blue record header uses light icons in light mode', (
    tester,
  ) async {
    final record = GovernmentIdDetails.fromJson({
      'id': 1,
      'name': 'Example ID',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: IdDetailsScreen(
          idName: record.name,
          governmentId: 1,
          loadDetail: (_) async => record,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(
      appBar.systemOverlayStyle!.statusBarIconBrightness,
      Brightness.light,
    );
  });
}
