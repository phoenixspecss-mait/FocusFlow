import 'package:flutter/material.dart';
import 'package:FocusFlow/services/auth/auth_service.dart';
import 'package:FocusFlow/services/streak_service.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/views/Register_Login_View.dart';
import 'package:FocusFlow/views/onboarding_view.dart';
import 'package:FocusFlow/services/settings_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsService.instance.load();
  runApp(const FocusFlowApp());
}

class FocusFlowApp extends StatefulWidget {
  const FocusFlowApp({super.key});

  @override
  State<FocusFlowApp> createState() => _FocusFlowAppState();
}

class _FocusFlowAppState extends State<FocusFlowApp> {
  late final Future<void> _authInitialization;

  @override
  void initState() {
    super.initState();
    _authInitialization = _initializeAuth();
  }

  Future<void> _initializeAuth() async {
    final auth = AuthService.firebase();
    await auth.initialize();
    final user = auth.currentUser;
    if (user != null) {
      StreakService.checkAndUpdate();
      try {
        await SettingsService.instance.completeOnboarding();
      } catch (error) {
        debugPrint('Could not save onboarding completion: $error');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SettingsService.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'FocusFlow',
          debugShowCheckedModeBanner: false,
          theme: FF.theme(),
          routes: {
            '/home': (context) => const AppShell(),
            '/login': (context) => const Register_Login_View(),
          },
          home: FutureBuilder(
            future: _authInitialization,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const FocusFlowScaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              final user = AuthService.firebase().currentUser;
              if (user != null) {
                return const AppShell();
              }
              final settings = SettingsService.instance;
              if (!settings.hasCompletedOnboarding) {
                return OnboardingView(onComplete: settings.completeOnboarding);
              }
              return const Register_Login_View();
            },
          ),
        );
      },
    );
  }
}
