import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ain_el_share3_mobile/main.dart';
import 'package:ain_el_share3_mobile/screens/settings_screen.dart';
import 'package:ain_el_share3_mobile/screens/emergency_screen.dart';
import 'package:ain_el_share3_mobile/screens/directory_screen.dart';

Widget wrapRtl(Widget child) {
  return ChangeNotifierProvider<AppSettingsController>(
    create: (_) => AppSettingsController(),
    child: MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: child,
      ),
    ),
  );
}

void main() {
  testWidgets('EmergencyScreen renders in RTL without errors', (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const EmergencyScreen()));
    expect(find.byType(EmergencyScreen), findsOneWidget);
    expect(find.textContaining('121'), findsWidgets);
    expect(find.textContaining('125'), findsWidgets);
    expect(find.textContaining('175'), findsWidgets);
    expect(find.textContaining('129'), findsWidgets);
  });

  testWidgets('DirectoryScreen renders in RTL without errors', (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const DirectoryScreen()));
    expect(find.byType(DirectoryScreen), findsOneWidget);
    expect(find.textContaining('19220'), findsWidgets);
  });

  testWidgets('SettingsScreen renders in RTL without errors', (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const SettingsScreen()));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
  });
}
