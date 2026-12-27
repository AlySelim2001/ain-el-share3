import 'package:flutter/material.dart';
import 'package:ain_el_share3_mobile/main.dart';

void main() {
  testWidgets('AinElShare3App loads without errors', (WidgetTester tester) async {
    // Build the app.
    await tester.pumpWidget(const AinElShare3App());

    // Verify that the app shows the correct title.
    expect(find.text('عين الشارع'), findsOneWidget);
    expect(find.text('دار السلام'), findsOneWidget);
  });
}
