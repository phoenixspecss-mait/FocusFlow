import 'dart:async';

import 'package:FocusFlow/services/auth/alternative_sign_in_service.dart';
import 'package:FocusFlow/views/widgets/entry_surface.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PhoneSignInDialog extends StatefulWidget {
  const PhoneSignInDialog({super.key, required this.signIn});

  final AlternativeSignInService signIn;

  @override
  State<PhoneSignInDialog> createState() => _PhoneSignInDialogState();
}

class _PhoneSignInDialogState extends State<PhoneSignInDialog> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  ConfirmSmsCode? _confirm;
  int? _resendToken;
  int _attempt = 0;
  int _resendIn = 0;
  Timer? _cooldown;
  Timer? _requestTimeout;
  bool _sending = false;
  bool _verifying = false;
  bool _completed = false;
  String? _error;

  bool get _busy => _sending || _verifying;

  @override
  void dispose() {
    _cooldown?.cancel();
    _requestTimeout?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  bool _isCurrent(int attempt) => mounted && !_completed && attempt == _attempt;

  Future<void> _sendCode() async {
    if (_busy || (_confirm != null && _resendIn > 0)) return;
    final number = _phone.text.trim().replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(number)) {
      setState(() => _error = 'Include the country code, for example +91.');
      return;
    }

    FocusScope.of(context).unfocus();
    final attempt = ++_attempt;
    setState(() {
      _sending = true;
      _error = null;
    });
    _requestTimeout?.cancel();
    _requestTimeout = Timer(const Duration(seconds: 75), () {
      if (_isCurrent(attempt) && _sending) {
        _attempt++;
        _showFailure('The request timed out. Try sending a new code.');
      }
    });

    try {
      await widget.signIn.requestPhoneCode(
        phoneNumber: number,
        resendToken: _resendToken,
        onCodeSent: (confirm, token) {
          if (!_isCurrent(attempt) || _verifying) return;
          _requestTimeout?.cancel();
          _cooldown?.cancel();
          setState(() {
            _confirm = confirm;
            _resendToken = token;
            _resendIn = 30;
            _sending = false;
            _code.clear();
          });
          _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
            setState(() => _resendIn--);
            if (_resendIn == 0) timer.cancel();
          });
        },
        onAutoVerification: (complete) => _finish(attempt, complete),
        onVerificationFailed: (error) {
          if (_isCurrent(attempt) && !_verifying) {
            _showFailure(_messageFor(error, confirming: false));
          }
        },
      );
    } catch (error) {
      if (_isCurrent(attempt) && !_verifying) {
        _showFailure(_messageFor(error, confirming: false));
      }
    }
  }

  Future<void> _verifyCode() async {
    final confirm = _confirm;
    if (_busy || confirm == null) return;
    final code = _code.text;
    if (code.length != 6) {
      setState(() => _error = 'Enter the six-digit code.');
      return;
    }

    FocusScope.of(context).unfocus();
    await _finish(_attempt, () => confirm(code));
  }

  Future<void> _finish(
    int attempt,
    Future<void> Function() authenticate,
  ) async {
    if (!_isCurrent(attempt) || _verifying) return;
    _requestTimeout?.cancel();
    setState(() {
      _sending = false;
      _verifying = true;
      _error = null;
    });

    try {
      await authenticate();
      if (!_isCurrent(attempt)) return;
      _completed = true;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (_isCurrent(attempt))
        _showFailure(_messageFor(error, confirming: true));
    }
  }

  void _showFailure(String message) {
    _requestTimeout?.cancel();
    setState(() {
      _sending = false;
      _verifying = false;
      _error = message;
    });
  }

  void _changeNumber() {
    _attempt++;
    _cooldown?.cancel();
    setState(() {
      _confirm = null;
      _resendToken = null;
      _resendIn = 0;
      _code.clear();
      _error = null;
    });
  }

  String _messageFor(Object error, {required bool confirming}) {
    return switch (error) {
      FirebaseAuthException(code: 'invalid-phone-number') =>
        'Check the phone number and country code.',
      FirebaseAuthException(code: 'invalid-verification-code') =>
        'That code is incorrect. Try again.',
      FirebaseAuthException(code: 'session-expired' || 'code-expired') =>
        'This code expired. Request a new one.',
      FirebaseAuthException(code: 'too-many-requests' || 'quota-exceeded') =>
        'Too many SMS requests. Try again later.',
      FirebaseAuthException(
        code: 'operation-not-allowed' || 'configuration-not-found',
      ) =>
        'Phone sign-in is unavailable for FocusFlow right now.',
      FirebaseAuthException(code: 'network-request-failed') =>
        'Check your internet connection and try again.',
      _ =>
        confirming
            ? 'Couldn’t verify the code. Try again.'
            : 'Couldn’t send an SMS code. Try again.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final codeSent = _confirm != null;
    return PopScope(
      canPop: !_verifying,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _completed = true;
      },
      child: AlertDialog(
        scrollable: true,
        backgroundColor: EntryPalette.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          codeSent ? 'Enter your SMS code' : 'Sign in with phone',
          style: TextStyle(
            color: EntryPalette.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 345,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                codeSent
                    ? 'Enter the six-digit code sent to ${_phone.text.trim()}.'
                    : 'We’ll text you a verification code. Message and data rates may apply.',
                style: EntryPalette.body,
              ),
              const SizedBox(height: 17),
              TextField(
                key: ValueKey(codeSent),
                controller: codeSent ? _code : _phone,
                enabled: !_busy,
                keyboardType: codeSent
                    ? TextInputType.number
                    : TextInputType.phone,
                textInputAction: TextInputAction.done,
                style: TextStyle(color: EntryPalette.ink),
                autofillHints: codeSent
                    ? const [AutofillHints.oneTimeCode]
                    : const [AutofillHints.telephoneNumber],
                inputFormatters: codeSent
                    ? [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ]
                    : null,
                onSubmitted: (_) => codeSent ? _verifyCode() : _sendCode(),
                decoration: InputDecoration(
                  labelText: codeSent ? 'Verification code' : 'Phone number',
                  hintText: codeSent ? null : '+91',
                  labelStyle: TextStyle(color: EntryPalette.secondary),
                  prefixIcon: Icon(
                    codeSent ? Icons.sms_outlined : Icons.phone_outlined,
                    color: EntryPalette.accent,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
              if (_error case final message?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: const TextStyle(color: Color(0xFFAA2639)),
                  ),
                ),
              ],
              const SizedBox(height: 17),
              FilledButton(
                style: EntryPalette.primaryButton(context, loading: _busy),
                onPressed: _busy ? null : (codeSent ? _verifyCode : _sendCode),
                child: _busy
                    ? Text(_verifying ? 'Verifying…' : 'Sending…')
                    : Text(codeSent ? 'Verify and sign in' : 'Send code'),
              ),
              if (codeSent)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : _changeNumber,
                      style: TextButton.styleFrom(
                        foregroundColor: EntryPalette.accent,
                      ),
                      child: const Text('Change number'),
                    ),
                    TextButton(
                      onPressed: _busy || _resendIn > 0 ? null : _sendCode,
                      style: TextButton.styleFrom(
                        foregroundColor: EntryPalette.accent,
                      ),
                      child: Text(
                        _resendIn > 0
                            ? 'Resend in ${_resendIn}s'
                            : 'Resend code',
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _verifying ? null : () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(
              foregroundColor: EntryPalette.secondary,
            ),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
