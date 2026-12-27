import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ain_el_share3_mobile/screens/settings_screen.dart';
import 'package:ain_el_share3_mobile/screens/emergency_screen.dart';
import 'package:ain_el_share3_mobile/screens/directory_screen.dart';
import 'package:ain_el_share3_mobile/screens/home_screen.dart';

void main() {
  // Widget tests that don't call sqflite directly
  // Use fallback for OfflineQueueService to avoid DB dependency

  testWidgets('HomeScreen renders in RTL without errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: HomeScreen(),
        ),
      ),
    );
    expect(find.byType(HomeScreen), findsOneWidget);
    // Verify Arabic text is visible
    expect(find.textContaining('عين الشارع'), findsWidgets);
    expect(find.textContaining('دار السلام'), findsWidgets);
    // Verify emergency button text is visible
    expect(find.textContaining('خطر طارئ'), findsWidgets);
  });

  testWidgets('EmergencyScreen renders in RTL without errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: EmergencyScreen(),
        ),
      ),
    );
    expect(find.byType(EmergencyScreen), findsOneWidget);
    // Verify emergency numbers are visible
    expect(find.text('121'), findsOneWidget);
    expect(find.text('129'), findsOneWidget);
    expect(find.text('175'), findsOneWidget);
    expect(find.text('125'), findsOneWidget);
  });

  testWidgets('DirectoryScreen renders in RTL without errors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DirectoryScreen(),
        ),
      ),
    );
    expect(find.byType(DirectoryScreen), findsOneWidget);
    // Verify Arabic labels and phone numbers
    expect(find.text('غرفة عمليات القاهرة'), findsOneWidget);
    expect(find.text('19220'), findsOneWidget);
  });

  testWidgets('SettingsScreen renders in RTL without errors', (
    WidgetTester tester,
  ) async {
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
