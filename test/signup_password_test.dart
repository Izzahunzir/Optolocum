import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:optolocum/features/auth/signup_password.dart';

void main() {
  testWidgets('narrow checklist tracks typing and deletion', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: SignupPasswordChecklist(controller: controller),
            ),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.circle_outlined), findsNWidgets(5));
    controller.text = 'Abcdef1!';
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(5));
    controller.text = 'Abcdef12';
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('signup requires all five password criteria', () {
    for (final value in [
      'Aa1!',
      'abcdef1!',
      'ABCDEF1!',
      'Abcdefg!',
      'Abcdef12 ',
    ]) {
      expect(validateSignupPassword(value), isNotNull);
    }
    expect(validateSignupPassword('Abcdef1!'), isNull);
    expect(validateSignupPassword('Abcdef1_'), isNull);
  });
}
