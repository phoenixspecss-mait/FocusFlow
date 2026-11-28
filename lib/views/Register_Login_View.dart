import 'dart:async';

import 'package:FocusFlow/services/auth/alternative_sign_in_service.dart';
import 'package:FocusFlow/services/auth/auth_exceptions.dart';
import 'package:FocusFlow/services/auth/auth_service.dart';
import 'package:FocusFlow/views/widgets/entry_surface.dart';
import 'package:FocusFlow/views/widgets/focusflow_wordmark.dart';
import 'package:FocusFlow/views/widgets/phone_sign_in_dialog.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Register_Login_View extends StatefulWidget {
  const Register_Login_View({super.key});

  @override
  State<Register_Login_View> createState() => _FocusFlowState();
}

class _FocusFlowState extends State<Register_Login_View> {
  final _alternativeSignIn = AlternativeSignInService();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _hidePassword = true;
  bool _googleLoading = false;
  bool _phoneOpen = false;
  String? _error;

  bool get _busy => _loading || _googleLoading || _phoneOpen;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EntryBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 860;
          final gutter = wide ? 40.0 : 20.0;
          final formGap = wide
              ? ((constraints.maxHeight - 550) * 0.26).clamp(36.0, 78.0)
              : ((constraints.maxHeight - 500) * 0.27).clamp(28.0, 100.0);
          final form = GlassSurface(
            child: Padding(
              padding: EdgeInsets.all(wide ? 28 : 16),
              child: _buildAuthForm(context),
            ),
          );
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(gutter, 16, gutter, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1040 : 410),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FocusFlowWordmark(compact: true),
                    ),
                    const SizedBox(height: 16),
                    Divider(height: 1, color: EntryPalette.line),
                    SizedBox(height: formGap),
                    if (wide)
                      Row(
                        children: [
                          const Expanded(flex: 6, child: _LoginIntro()),
                          const SizedBox(width: 72),
                          Expanded(flex: 5, child: form),
                        ],
                      )
                    else
                      form,
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAuthForm(BuildContext context) {
    final showGoogle = AlternativeSignInService.supportsGoogle;
    final showPhone = AlternativeSignInService.supportsPhone;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Sign in', style: EntryPalette.display(52)),
          ),
          const SizedBox(height: 10),
          Text(
            'Use your email to sign in or create an account.',
            style: EntryPalette.body,
          ),
          const SizedBox(height: 28),
          _buildField(
            controller: _email,
            label: 'Email address',
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
          const SizedBox(height: 16),
          _buildField(
            controller: _password,
            label: 'Password',
            isPassword: true,
            autofillHints: const [AutofillHints.password],
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(
                  color: EntryPalette.error,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            style: EntryPalette.primaryButton(context, loading: _loading),
            onPressed: _busy ? null : _handleSubmit,
            child: Row(
              children: [
                const SizedBox(width: 18),
                Expanded(
                  child: Text(
                    _loading ? 'Signing in…' : 'Continue with email',
                    textAlign: TextAlign.center,
                  ),
                ),
                if (_loading)
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                else
                  const Icon(Icons.arrow_forward_rounded, size: 18),
              ],
            ),
          ),
          if (showGoogle || showPhone) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: Divider(color: EntryPalette.line)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or',
                    style: TextStyle(
                      color: EntryPalette.secondary,
                      fontSize: 14,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: EntryPalette.line)),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (showGoogle)
                  Expanded(
                    child: _AlternativeLoginButton(
                      label: 'Google',
                      onPressed: _busy ? null : _handleGoogleSignIn,
                      loading: _googleLoading,
                      icon: Image.asset(
                        'assets/images/google_sign_in_mark.png',
                        width: 18,
                        height: 18,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                if (showGoogle && showPhone) const SizedBox(width: 12),
                if (showPhone)
                  Expanded(
                    child: _AlternativeLoginButton(
                      label: 'Phone',
                      onPressed: _busy ? null : _handlePhoneSignIn,
                      icon: const Icon(Icons.phone_outlined, size: 18),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required List<String> autofillHints,
    bool isPassword = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: EntryPalette.fieldBorder),
    );

    return TextField(
      controller: controller,
      enabled: !_busy,
      obscureText: isPassword && _hidePassword,
      autocorrect: false,
      enableSuggestions: !isPassword,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      textInputAction: isPassword ? TextInputAction.done : TextInputAction.next,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: isPassword ? (_) => _handleSubmit() : null,
      style: EntryPalette.body.copyWith(color: EntryPalette.ink, height: 1.2),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: EntryPalette.body.copyWith(fontSize: 15, height: 1.2),
        floatingLabelStyle: TextStyle(color: EntryPalette.accent),
        suffixIcon: isPassword
            ? IconButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _hidePassword = !_hidePassword),
                tooltip: _hidePassword ? 'Show password' : 'Hide password',
                icon: Icon(
                  _hidePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 21,
                ),
                color: EntryPalette.accent,
              )
            : null,
        filled: true,
        fillColor: EntryPalette.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 17,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: EntryPalette.accent, width: 2),
        ),
      ),
    );
  }

  Future<void> _handleSubmit() async {
    if (_busy) return;
    final email = _email.text.trim();
    final password = _password.text;

    if (email.isEmpty || password.isEmpty) {
      _showError('Please enter email and password');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _loading = true;
    });

    try {
      // Try registering first
      await AuthService.firebase().createUser(email: email, password: password);

      await AuthService.firebase().sendEmailVerification();
      if (mounted) {
        HapticFeedback.lightImpact();
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const VerifyEmailView()));
      }
    } on EmailAlreadyInUseException {
      // Already registered → try login
      try {
        await AuthService.firebase().logIn(email: email, password: password);
        final user = await AuthService.firebase().getupdateduser();
        if (user.isEmailVeified) {
          _enterHome();
        } else {
          await AuthService.firebase().Logout();
          _showError(
            'Open the verification link in your email, then try again.',
          );
        }
      } on WrongPassAuthException {
        _showError('Incorrect password. Try again.');
      } catch (_) {
        _showError('Something went wrong. Try again.');
      }
    } on WeakPassowrdExcetion {
      _showError('Password must be at least 6 characters');
    } on InvalidEmailException {
      _showError('Please enter a valid email');
    } catch (_) {
      _showError('Something went wrong. Try again.');
    }

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _handleGoogleSignIn() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _googleLoading = true;
    });
    try {
      if (await _alternativeSignIn.signInWithGoogle()) _enterHome();
    } on FirebaseAuthException catch (error) {
      final message = switch (error.code) {
        'google-android-configuration' =>
          'Google sign-in setup is incomplete for this Android build. Use email or phone for now.',
        'operation-not-allowed' || 'configuration-not-found' =>
          'Google sign-in is unavailable for FocusFlow right now.',
        'account-exists-with-different-credential' =>
          'This email already has an account. Sign in with its original method.',
        'network-request-failed' =>
          'Check your internet connection and try again.',
        _ => 'Couldn’t sign in with Google. Try again or use your email.',
      };
      _showError(message);
    } catch (_) {
      _showError('Couldn’t sign in with Google. Try again or use your email.');
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  Future<void> _handlePhoneSignIn() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _phoneOpen = true;
    });
    final signedIn = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PhoneSignInDialog(signIn: _alternativeSignIn),
    );
    if (!mounted) return;
    setState(() => _phoneOpen = false);
    if (signedIn == true) _enterHome();
  }

  void _enterHome() {
    if (!mounted) return;
    HapticFeedback.lightImpact();
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }
}

class _LoginIntro extends StatelessWidget {
  const _LoginIntro();

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      tint: EntryPalette.artworkTint(const Color(0xFFF3E9D6)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 20, 28, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.asset(
                'assets/images/onboarding_focus.webp',
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
            const SizedBox(height: 12),
            Text('Make room for focus.', style: EntryPalette.display(38)),
            const SizedBox(height: 8),
            Text(
              'Plan your work, set a timer, and pick up where you left off.',
              style: EntryPalette.body,
            ),
          ],
        ),
      ),
    );
  }
}

class _AlternativeLoginButton extends StatelessWidget {
  const _AlternativeLoginButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final Widget icon;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: EntryPalette.ink,
        backgroundColor: EntryPalette.surface,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: EntryPalette.fieldBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                color: EntryPalette.accent,
                strokeWidth: 2,
                semanticsLabel: 'Opening Google sign-in',
              ),
            )
          else
            icon,
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class VerifyEmailView extends StatefulWidget {
  const VerifyEmailView({super.key});
  @override
  State<VerifyEmailView> createState() => _VerifyEmailViewState();
}

class _VerifyEmailViewState extends State<VerifyEmailView> {
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      final user = await AuthService.firebase().getupdateduser();
      if (mounted && user.isEmailVeified) {
        _timer?.cancel();
        Navigator.of(context).pushReplacementNamed('/home');
      }
    } catch (_) {
      // A temporary reload failure can be retried on the next tick.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return EntryBackdrop(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 390),
            child: GlassSurface(
              child: Padding(
                padding: const EdgeInsets.all(26),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FocusFlowMark(size: 56),
                    const SizedBox(height: 20),
                    Text(
                      'Verify your email',
                      textAlign: TextAlign.center,
                      style: EntryPalette.display(29),
                    ),
                    const SizedBox(height: 11),
                    Text(
                      'Open the link we sent to your email. This screen will check for verification automatically.',
                      textAlign: TextAlign.center,
                      style: EntryPalette.body,
                    ),
                    const SizedBox(height: 23),
                    SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(
                        color: EntryPalette.accent,
                        strokeWidth: 2,
                        semanticsLabel: 'Checking verification',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Back'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
