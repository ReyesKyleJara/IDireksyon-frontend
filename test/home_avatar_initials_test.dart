import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/core/profile/profile_avatar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final entry in {
    '  Juan   dela Cruz ': 'JC',
    'Maria': 'M',
    '': '',
  }.entries) {
    testWidgets('home avatar uses initials for ${entry.key}', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ProfileAvatar(homeStyle: true, name: entry.key)),
        ),
      );
      await tester.pumpAndSettle();
      if (entry.value.isEmpty) {
        expect(
          find.byKey(const ValueKey('home-avatar-initials')),
          findsNothing,
        );
        expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      } else {
        expect(find.text(entry.value), findsOneWidget);
      }
    });
  }
}
