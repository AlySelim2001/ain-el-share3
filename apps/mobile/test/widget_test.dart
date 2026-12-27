import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ain_el_share3_mobile/screens/settings_screen.dart';

void main() {
  testWidgets('SettingsScreen renders in RTL without errors', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SettingsScreen(),
        ),
      ),
    );
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
  });
}
