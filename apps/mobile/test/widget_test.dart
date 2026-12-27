import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:ain_el_share3_mobile/main.dart';
import 'package:ain_el_share3_mobile/screens/settings_screen.dart';
import 'package:ain_el_share3_mobile/screens/emergency_screen.dart';
import 'package:ain_el_share3_mobile/screens/directory_screen.dart';
import 'package:ain_el_share3_mobile/screens/community_screen.dart';
import 'package:ain_el_share3_mobile/screens/badges_screen.dart';
import 'package:ain_el_share3_mobile/screens/guide_screen.dart';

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
  testWidgets('EmergencyScreen renders in RTL without errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const EmergencyScreen()));
    expect(find.byType(EmergencyScreen), findsOneWidget);
    expect(find.textContaining('121'), findsWidgets);
    expect(find.textContaining('125'), findsWidgets);
    expect(find.textContaining('175'), findsWidgets);
    expect(find.textContaining('129'), findsWidgets);
  });

  testWidgets('DirectoryScreen renders in RTL without errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const DirectoryScreen()));
    expect(find.byType(DirectoryScreen), findsOneWidget);
    expect(find.textContaining('19220'), findsWidgets);
  });

  testWidgets('SettingsScreen renders in RTL without errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const SettingsScreen()));
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(4));
  });

  testWidgets('CommunityScreen renders in RTL without errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const CommunityScreen()));
    expect(find.byType(CommunityScreen), findsOneWidget);
  });

  testWidgets('BadgesScreen renders in RTL without errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const BadgesScreen()));
    expect(find.byType(BadgesScreen), findsOneWidget);
  });

  testWidgets('GuideScreen renders in RTL without errors',
      (WidgetTester tester) async {
    await tester.pumpWidget(wrapRtl(const GuideScreen()));
    expect(find.byType(GuideScreen), findsOneWidget);
  });
}
