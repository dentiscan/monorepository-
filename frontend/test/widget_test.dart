import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/main.dart';

void main() {
  testWidgets('DentiScanApp smoke test - renders login screen O-001',
      (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const ProviderScope(child: DentiScanApp()));
    await tester.pumpAndSettle();

    // Verify that DentiScan portal title is displayed
    expect(find.text('DentiScan'), findsOneWidget);
    expect(find.text('Portal de Gestión DentiScan'), findsOneWidget);
    expect(find.text('DENTIST EMAIL'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);
    expect(find.text('Registrarse como Odontólogo'), findsOneWidget);
  });
}
