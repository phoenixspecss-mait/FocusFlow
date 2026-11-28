import 'package:FocusFlow/services/database/database_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

typedef ConfirmSmsCode = Future<void> Function(String code);

class AlternativeSignInService {
  static bool get supportsGoogle =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  static bool get supportsPhone =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  Future<bool> signInWithGoogle() async {
    final auth = FirebaseAuth.instance;
    try {
      final UserCredential credential;
      if (kIsWeb) {
        credential = await auth.signInWithPopup(GoogleAuthProvider());
      } else {
        final apple =
            defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS;
        final appleClientId = Firebase.app().options.iosClientId;
        if (apple && (appleClientId?.isEmpty ?? true)) {
          throw FirebaseAuthException(code: 'configuration-not-found');
        }
        final google = GoogleSignIn(clientId: apple ? appleClientId : null);
        if (await google.isSignedIn()) await google.signOut();
        final account = await google.signIn();
        if (account == null) return false;

        final token = await account.authentication;
        if (defaultTargetPlatform == TargetPlatform.android &&
            (token.idToken?.isEmpty ?? true)) {
          throw FirebaseAuthException(code: 'google-android-configuration');
        }
        credential = await auth.signInWithCredential(
          GoogleAuthProvider.credential(
            idToken: token.idToken,
            accessToken: token.accessToken,
          ),
        );
      }
      await _finishSignIn(credential);
      return true;
    } on FirebaseAuthException catch (error) {
      if (error.code == 'popup-closed-by-user' ||
          error.code == 'user-cancelled') {
        return false;
      }
      rethrow;
    } on PlatformException catch (error) {
      if (error.code == GoogleSignIn.kSignInCanceledError) return false;
      if (defaultTargetPlatform == TargetPlatform.android &&
          error.code == GoogleSignIn.kSignInFailedError &&
          RegExp(r'ApiException:\s*10\b').hasMatch(error.message ?? '')) {
        throw FirebaseAuthException(code: 'google-android-configuration');
      }
      rethrow;
    }
  }

  Future<void> requestPhoneCode({
    required String phoneNumber,
    int? resendToken,
    required void Function(ConfirmSmsCode confirm, int? token) onCodeSent,
    required void Function(Future<void> Function() complete) onAutoVerification,
    required void Function(FirebaseAuthException error) onVerificationFailed,
  }) async {
    final auth = FirebaseAuth.instance;
    if (kIsWeb) {
      final confirmation = await auth.signInWithPhoneNumber(phoneNumber);
      onCodeSent(
        (code) async => _finishSignIn(await confirmation.confirm(code)),
        null,
      );
      return;
    }

    var codeDelivered = false;
    void deliverCode(String id, int? token) {
      if (codeDelivered) return;
      codeDelivered = true;
      onCodeSent((code) async {
        final credential = PhoneAuthProvider.credential(
          verificationId: id,
          smsCode: code,
        );
        await _finishSignIn(await auth.signInWithCredential(credential));
      }, token);
    }

    await auth.verifyPhoneNumber(
      phoneNumber: phoneNumber,
      forceResendingToken: resendToken,
      verificationCompleted: (credential) => onAutoVerification(
        () async => _finishSignIn(await auth.signInWithCredential(credential)),
      ),
      verificationFailed: onVerificationFailed,
      codeSent: deliverCode,
      codeAutoRetrievalTimeout: (id) => deliverCode(id, null),
    );
  }

  Future<void> _finishSignIn(UserCredential credential) async {
    final user = credential.user;
    if (user == null)
      throw StateError('Firebase did not return a signed-in user.');

    try {
      await DatabaseService.firebase()
          .ensureUserProfile(ownerUserId: user.uid)
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Authentication has succeeded even if the profile database is offline.
      debugPrint('Could not initialize the FocusFlow profile.');
    }
  }
}
