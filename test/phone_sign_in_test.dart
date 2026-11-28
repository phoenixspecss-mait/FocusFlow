import 'package:FocusFlow/services/auth/alternative_sign_in_service.dart';
import 'package:FocusFlow/views/widgets/phone_sign_in_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('checks the phone number, code and resend cooldown', (
    tester,
  ) async {
    final signIn = _PhoneAuthStub();
    bool? result;
    await _showPhoneDialog(tester, signIn, (value) => result = value);

    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(
      find.text('Include the country code, for example +91.'),
      findsOneWidget,
    );
    expect(signIn.requests, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextField, 'Phone number'),
      '+1 (202) 555-0147',
    );
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your SMS code'), findsOneWidget);
    expect(signIn.requests, [(number: '+12025550147', resendToken: null)]);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Resend in 30s'))
          .onPressed,
      isNull,
    );

    final code = find.widgetWithText(TextField, 'Verification code');
    await tester.enterText(code, '111111');
    await tester.tap(find.text('Verify and sign in'));
    await tester.pumpAndSettle();
    expect(find.text('That code is incorrect. Try again.'), findsOneWidget);
    expect(result, isNull);

    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Resend code'));
    await tester.pumpAndSettle();
    expect(signIn.requests.last, (number: '+12025550147', resendToken: 12));

    await tester.enterText(code, '123456');
    await tester.tap(find.text('Verify and sign in'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.byType(PhoneSignInDialog), findsNothing);
  });

  testWidgets('late verification cannot sign in after the dialog is closed', (
    tester,
  ) async {
    final signIn = _PhoneAuthStub();
    await _showPhoneDialog(tester, signIn, (_) {});
    await tester.enterText(
      find.widgetWithText(TextField, 'Phone number'),
      '+1 202 555 0147',
    );
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));

    var authenticated = false;
    signIn.completeAutomatically?.call(() async => authenticated = true);
    await tester.pumpAndSettle();
    expect(authenticated, isFalse);
  });
}

Future<void> _showPhoneDialog(
  WidgetTester tester,
  AlternativeSignInService service,
  ValueChanged<bool?> onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => onResult(
              await showDialog<bool>(
                context: context,
                builder: (_) => PhoneSignInDialog(signIn: service),
              ),
            ),
            child: const Text('Open phone sign-in'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open phone sign-in'));
  await tester.pumpAndSettle();
}

class _PhoneAuthStub extends AlternativeSignInService {
  final requests = <({String number, int? resendToken})>[];
  void Function(Future<void> Function())? completeAutomatically;

  @override
  Future<void> requestPhoneCode({
    required String phoneNumber,
    int? resendToken,
    required void Function(ConfirmSmsCode confirm, int? token) onCodeSent,
    required void Function(Future<void> Function() complete) onAutoVerification,
    required void Function(FirebaseAuthException error) onVerificationFailed,
  }) async {
    requests.add((number: phoneNumber, resendToken: resendToken));
    completeAutomatically = onAutoVerification;
    onCodeSent((code) async {
      if (code != '123456') {
        throw FirebaseAuthException(code: 'invalid-verification-code');
      }
    }, 12);
  }
}
