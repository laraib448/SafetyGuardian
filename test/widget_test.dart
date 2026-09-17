import 'package:flutter_test/flutter_test.dart';
import 'package:safety_guardian/main.dart';

void main() {
  testWidgets('login screen shows Google sign-in option', (tester) async {
    await tester.pumpWidget(const SafetyGuardianApp());

    expect(find.text('Continue with Google'), findsOneWidget);
  });
}
