import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

abstract final class FocusSessionPlatform {
  static const _channel = MethodChannel('com.example.FocusFlow/lockTask');

  static bool get supportsAudio =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> start(DateTime endsAt) async {
    try {
      await _channel.invokeMethod<void>(
        'startLockTask',
        endsAt.millisecondsSinceEpoch,
      );
    } on PlatformException {
      // The in-app focus lock still works if Android declines screen pinning.
    } on MissingPluginException {
      // This platform does not expose screen pinning.
    }
  }

  static Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stopLockTask');
    } on PlatformException {
      // Android may already have released the pin.
    } on MissingPluginException {
      // This platform does not expose screen pinning.
    }
  }

  static Future<void> playExitCue() async {
    if (!supportsAudio) return;
    try {
      await _channel.invokeMethod<void>('playExitCue');
    } on PlatformException {
      // A missing or unavailable audio file must not block navigation.
    } on MissingPluginException {
      // The native audio channel is unavailable.
    }
  }

  static Future<void> previewAudio() =>
      _channel.invokeMethod<void>('previewFocusAudio');

  static Future<String?> audioName() =>
      _channel.invokeMethod<String>('getFocusAudio');
  static Future<String?> chooseAudio() =>
      _channel.invokeMethod<String>('chooseFocusAudio');
  static Future<void> removeAudio() =>
      _channel.invokeMethod<void>('removeFocusAudio');
}
