import 'package:flutter_test/flutter_test.dart';
import 'package:ain_el_share3_mobile/main.dart';

void main() {
  testWidgets('AinElShare3App loads without errors', (WidgetTester tester) async {
    await tester.pumpWidget(const AinElShare3App());
    expect(find.byType(AinElShare3App), findsOneWidget);
  });
}
