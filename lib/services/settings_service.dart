import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

class SettingsService extends ChangeNotifier {
  static final SettingsService instance = SettingsService._();
  SettingsService._();

  static const _keyNotifications = 'notifications_enabled';
  static const _keySounds        = 'sounds_enabled';
  static const _keyTheme         = 'theme_mode'; // 'Dark' | 'Light'
  static const _keyLanguage      = 'language';   // 'English' | 'Hindi'
  static const _keyStrictFocus = 'strict_focus';
  static const _keyOnboarding    = 'onboarding_completed';

  bool   _notifications = true;
  bool   _sounds        = true;
  String _theme         = 'Light';
  String _language      = 'English';
  bool _hasCompletedOnboarding = false;
  bool _strictFocus = false;

  bool   get notifications => _notifications;
  bool   get sounds        => _sounds;
  String get theme         => _theme;
  String get language      => _language;
  bool get hasCompletedOnboarding => _hasCompletedOnboarding;
  bool get strictFocus => _strictFocus;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _notifications = p.getBool(_keyNotifications) ?? true;
    _sounds        = p.getBool(_keySounds)        ?? true;
    _theme         = p.getString(_keyTheme)       ?? 'Light';
    _language      = p.getString(_keyLanguage)    ?? 'English';
    _hasCompletedOnboarding = p.getBool(_keyOnboarding) ?? false;
    _strictFocus = p.getBool(_keyStrictFocus) ?? false;
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    if (_hasCompletedOnboarding) return;
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setBool(_keyOnboarding, true)) {
      throw StateError('Could not save onboarding completion');
    }
    _hasCompletedOnboarding = true;
    notifyListeners();
  }

  Future<void> setStrictFocus(bool value) async {
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setBool(_keyStrictFocus, value)) {
      throw StateError('Could not save Strict Focus.');
    }
    _strictFocus = value;
    notifyListeners();
  }

  Future<void> setNotifications(bool v) async {
    _notifications = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool(_keyNotifications, v);
  }

  Future<void> setSounds(bool v) async {
    _sounds = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool(_keySounds, v);
  }

  Future<void> setTheme(String v) async {
    _theme = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_keyTheme, v);
  }

  Future<void> setLanguage(String v) async {
    _language = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setString(_keyLanguage, v);
  }
}
