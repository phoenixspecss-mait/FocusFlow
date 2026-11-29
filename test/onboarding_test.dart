import 'package:FocusFlow/firebase_options.dart';
import 'package:FocusFlow/main.dart';
import 'package:FocusFlow/services/settings_service.dart';
import 'package:FocusFlow/views/Register_Login_View.dart';
import 'package:FocusFlow/views/ai_agent_view.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/views/focus_view.dart';
import 'package:FocusFlow/views/onboarding_view.dart';
import 'package:FocusFlow/views/profile_view.dart';
import 'package:FocusFlow/views/progress_view.dart';
import 'package:FocusFlow/views/study_buddy_view.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('first launch requires the full intro and remembers completion', (
    tester,
  ) async {
    _mockSignedOutPhone(tester);
    final haptics = _captureHaptics(tester);

    final settings = SettingsService.instance;
    await settings.load();
    await tester.pumpWidget(const FocusFlowApp());
    await tester.pumpAndSettle();

    expect(find.text('Make time for focus'), findsOneWidget);
    expect(find.byType(Register_Login_View), findsNothing);
    expect(find.text('Get started'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Give your work a plan'), findsOneWidget);
    expect(find.text('Tasks and progress'), findsOneWidget);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
    expect(find.byType(Register_Login_View), findsNothing);
    expect(settings.hasCompletedOnboarding, isFalse);

    await tester.tap(find.byTooltip('Previous page'));
    await tester.pumpAndSettle();
    expect(find.text('Make time for focus'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Give your work a plan'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Study tools'), findsOneWidget);
    expect(find.text('Make review easier'), findsOneWidget);
    expect(find.byType(Register_Login_View), findsNothing);
    expect(settings.hasCompletedOnboarding, isFalse);

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(Register_Login_View), findsOneWidget);
    expect(find.byType(OnboardingView), findsNothing);
    expect(settings.hasCompletedOnboarding, isTrue);
    expect(haptics.last, 'HapticFeedbackType.lightImpact');

    await tester.pumpWidget(const SizedBox.shrink());
    SharedPreferences.resetStatic();
    await settings.load();
    await tester.pumpWidget(const FocusFlowApp());
    await tester.pumpAndSettle();
    expect(find.byType(Register_Login_View), findsOneWidget);
    expect(find.byType(OnboardingView), findsNothing);
  });

  testWidgets('entry screens honor an explicitly saved dark theme', (
    tester,
  ) async {
    _mockSignedOutPhone(tester);
    final settings = SettingsService.instance;
    await settings.load();
    expect(settings.theme, 'Light');

    SharedPreferences.setMockInitialValues({'theme_mode': 'Dark'});
    await settings.load();
    expect(settings.theme, 'Dark');

    await tester.pumpWidget(const FocusFlowApp());
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Make time for focus'))).brightness,
      Brightness.dark,
    );

    await settings.completeOnboarding();
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Sign in'))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('one form preserves registration and existing-account fallback', (
    tester,
  ) async {
    _mockSignedOutPhone(tester);
    SharedPreferences.setMockInitialValues({'onboarding_completed': true});
    await SettingsService.instance.load();
    await tester.pumpWidget(const FocusFlowApp());
    await tester.pumpAndSettle();

    final email = find.widgetWithText(TextField, 'Email address');
    final password = find.widgetWithText(TextField, 'Password');
    final submit = find.widgetWithText(FilledButton, 'Continue with email');
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Name (optional)'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Google'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Phone'), findsOneWidget);
    expect(find.byType(SegmentedButton), findsNothing);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Please enter email and password'), findsOneWidget);
    expect(_authStub.attempts, isEmpty);

    await tester.enterText(email, 'student@example.com');
    await tester.enterText(password, 'short');
    await tester.tap(find.byTooltip('Show password'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(password).obscureText, isFalse);
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Password must be at least 6 characters'), findsOneWidget);
    expect(_authStub.attempts, ['register:student@example.com']);

    await tester.enterText(password, 'sample-pass');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Incorrect password. Try again.'), findsOneWidget);
    expect(_authStub.attempts, [
      'register:student@example.com',
      'register:student@example.com',
      'login:student@example.com',
    ]);
  });

  testWidgets(
    'Google sign-in handles cancellation and passes credentials to Firebase',
    (tester) async {
      _mockSignedOutPhone(tester);
      SharedPreferences.setMockInitialValues({'onboarding_completed': true});
      final originalGoogle = GoogleSignInPlatform.instance;
      final google = _GooglePickerStub();
      GoogleSignInPlatform.instance = google;
      addTearDown(() => GoogleSignInPlatform.instance = originalGoogle);
      await SettingsService.instance.load();
      await tester.pumpWidget(const FocusFlowApp());
      await tester.pumpAndSettle();

      final button = find.widgetWithText(TextButton, 'Google');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(_authStub.credential, isNull);
      expect(find.byType(Register_Login_View), findsOneWidget);

      google.cancel = false;
      google.idToken = null;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(_authStub.credential, isNull);
      expect(
        find.text(
          'Google sign-in setup is incomplete for this Android build. Use email or phone for now.',
        ),
        findsOneWidget,
      );

      google.idToken = 'mock-id-token';
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(_authStub.credential?.providerId, 'google.com');
      expect(
        find.text('Google sign-in is unavailable for FocusFlow right now.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('glass navigation overlays Profile, AI and Study Buddy content', (
    tester,
  ) async {
    _mockSignedOutPhone(tester);
    FlutterSecureStorage.setMockInitialValues({});
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await SettingsService.instance.load();
    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    final shell = tester.state<AppShellState>(find.byType(AppShell));
    final nav = find.byKey(const ValueKey('navigation-lens'));
    for (final (destination, screen, viewport) in [
      (AppDestination.profile, ProfileView, SingleChildScrollView),
      (AppDestination.ai, AiAgentView, ListView),
      (AppDestination.study, StudyBuddyView, TabBarView),
    ]) {
      shell.openDestination(destination);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final content = find.descendant(
        of: find.byType(screen),
        matching: find.byType(viewport),
      );
      expect(
        tester.getBottomLeft(content).dy,
        greaterThan(tester.getCenter(nav).dy),
      );
      if (destination == AppDestination.ai) {
        final composer = find.descendant(
          of: find.byType(AiAgentView),
          matching: find.byType(TextField),
        );
        expect(
          tester.getBottomLeft(composer).dy,
          lessThan(tester.getTopLeft(nav).dy),
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await tester.pumpAndSettle();
        expect(nav, findsNothing);
        expect(tester.getBottomLeft(composer).dy, lessThanOrEqualTo(400));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide navigation respects focus and preserves state on resize', (
    tester,
  ) async {
    _mockSignedOutPhone(tester);
    FlutterSecureStorage.setMockInitialValues({});
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await SettingsService.instance.load();
    final view = tester.view;
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(1440, 900);
    addTearDown(view.reset);
    addTearDown(() => focusTimerRunning.value = false);

    await tester.pumpWidget(
      MaterialApp(theme: FF.theme(), home: const AppShell()),
    );
    await tester.pumpAndSettle();

    Finder tile(String label) => find.widgetWithText(ListTile, label);
    expect(find.byType(ListTile), findsNWidgets(8));
    expect(
      tester.getTopLeft(find.text('All tasks')).dx,
      lessThan(tester.getTopLeft(find.text('Focus this week')).dx),
    );

    await tester.tap(tile('Focus'));
    await tester.pumpAndSettle();
    final focus = tester.state(find.byType(FocusView));
    expect(tester.widget<ListTile>(tile('Focus')).selected, isTrue);

    final play = find.byIcon(Icons.play_arrow_rounded);
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump();
    expect(focusTimerRunning.value, isTrue);
    expect(tester.widget<ListTile>(tile('Study Buddy')).enabled, isTrue);

    await SettingsService.instance.setStrictFocus(true);
    await tester.pump();
    expect(tester.widget<ListTile>(tile('Home')).enabled, isFalse);
    expect(tester.widget<ListTile>(tile('Study Buddy')).enabled, isFalse);
    expect(tester.widget<ListTile>(tile('Focus')).enabled, isTrue);

    view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('More'), findsOneWidget);
    expect(tester.state(find.byType(FocusView)), same(focus));

    view.physicalSize = const Size(1200, 800);
    await tester.pumpAndSettle();
    expect(tester.widget<ListTile>(tile('Focus')).selected, isTrue);
    expect(tester.state(find.byType(FocusView)), same(focus));

    final pause = find.byIcon(Icons.pause_rounded);
    await tester.ensureVisible(pause);
    await tester.tap(pause);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Pause timer'));
    await tester.pumpAndSettle();
    expect(focusTimerRunning.value, isFalse);
    expect(tester.widget<ListTile>(tile('Home')).enabled, isTrue);
  });

  testWidgets('compact navigation keeps Progress and respects the focus lock', (
    tester,
  ) async {
    _mockSignedOutPhone(tester);
    final haptics = _captureHaptics(tester);
    FlutterSecureStorage.setMockInitialValues({});
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await SettingsService.instance.load();
    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Home').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Focus').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Progress').hitTestable(), findsOneWidget);
    expect(find.byTooltip('More').hitTestable(), findsOneWidget);
    expect(find.text('Study Buddy').hitTestable(), findsNothing);
    expect(find.text('Feed').hitTestable(), findsNothing);

    final lens = find.byKey(const ValueKey('navigation-lens'));
    final homePosition = tester.getCenter(lens);
    final progressPosition = tester.getCenter(find.byTooltip('Progress'));
    final canceledDrag = await tester.startGesture(homePosition);
    await canceledDrag.moveBy(const Offset(48, 0));
    await tester.pump();
    await canceledDrag.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.getCenter(lens).dx, closeTo(homePosition.dx, 2));
    expect(haptics, isEmpty);

    final drag = await tester.startGesture(homePosition);
    await drag.moveBy(const Offset(35, 0));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getCenter(lens).dx, closeTo(homePosition.dx + 35, 2));
    expect(find.byType(ProgressView).hitTestable(), findsNothing);
    await drag.moveTo(progressPosition);
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('No accounts connected').hitTestable(), findsOneWidget);
    expect(tester.getCenter(lens).dx, closeTo(progressPosition.dx, 2));
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start a focus session'));
    await tester.pump();
    expect(find.byType(FocusView).hitTestable(), findsOneWidget);
    final modeLens = find.byKey(const ValueKey('focus-mode-lens'));
    final pomodoro = find.byTooltip('Pomodoro').hitTestable();
    final shortBreak = find.byTooltip('Short Break').hitTestable();
    final modeOrigin = tester.getCenter(modeLens);
    final modeDrag = await tester.startGesture(modeOrigin);
    await modeDrag.moveBy(const Offset(34, 0));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getCenter(modeLens).dx, closeTo(modeOrigin.dx + 34, 2));
    expect(find.text('25:00').hitTestable(), findsOneWidget);
    await modeDrag.moveTo(tester.getCenter(shortBreak));
    await tester.pump(const Duration(milliseconds: 100));
    await modeDrag.up();
    await tester.pumpAndSettle();
    expect(find.text('05:00').hitTestable(), findsOneWidget);
    expect(haptics.last, 'HapticFeedbackType.selectionClick');

    await tester.tap(pomodoro);
    await tester.pumpAndSettle();
    final play = find.byIcon(Icons.play_arrow_rounded);
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump();
    expect(focusTimerRunning.value, isTrue);
    expect(haptics.last, 'HapticFeedbackType.lightImpact');

    await tester.ensureVisible(find.byTooltip('Pomodoro'));
    await tester.pump();
    await tester.dragFrom(
      tester.getCenter(modeLens),
      tester.getCenter(shortBreak) - tester.getCenter(modeLens),
    );
    await tester.pump();
    expect(tester.getCenter(modeLens).dx, closeTo(modeOrigin.dx, 2));
    expect(focusTimerRunning.value, isTrue);
    expect(haptics.last, 'HapticFeedbackType.lightImpact');

    final lockedDrag = await tester.startGesture(tester.getCenter(lens));
    await lockedDrag.moveTo(tester.getCenter(find.byTooltip('Progress')));
    await tester.pump(const Duration(milliseconds: 100));
    await lockedDrag.up();
    await tester.pump();
    expect(find.byType(ProgressView).hitTestable(), findsNothing);
    expect(haptics.last, 'HapticFeedbackType.lightImpact');

    await tester.tap(find.byTooltip('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'Feed')).enabled,
      isFalse,
    );
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'AI')).enabled,
      isTrue,
    );
    await tester.tap(find.text('Study Buddy').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(StudyBuddyView).hitTestable(), findsOneWidget);
    expect(focusTimerRunning.value, isTrue);

    await tester.tap(find.byTooltip('Focus'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(focusTimerRunning.value, isTrue);
    expect(haptics.last, 'HapticFeedbackType.heavyImpact');
    expect(tester.takeException(), isNull, reason: 'blocked back');

    await SettingsService.instance.setStrictFocus(true);
    await tester.pump();
    await tester.tap(find.byTooltip('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.widget<ListTile>(find.widgetWithText(ListTile, 'AI')).enabled,
      isFalse,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'closing strict navigation');

    final pause = find.byIcon(Icons.pause_rounded);
    await tester.ensureVisible(pause);
    await tester.tap(pause);
    await tester.pumpAndSettle();
    expect(find.text('Pause this session?'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'strict confirmation');
    await tester.tap(find.text('Keep focusing'));
    await tester.pumpAndSettle();
    expect(focusTimerRunning.value, isTrue);
    await tester.tap(pause);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'reopened confirmation');
    await tester.tap(find.text('Pause timer').hitTestable());
    await tester.pumpAndSettle();
    expect(focusTimerRunning.value, isFalse);
    expect(
      tester.takeException(),
      isNull,
      reason: 'pausing after confirmation',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

List<String> _captureHaptics(WidgetTester tester) {
  final events = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') {
      events.add(call.arguments as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return events;
}

final _authStub = _SignedOutAuth();

void _mockSignedOutPhone(WidgetTester tester) {
  TestFirebaseCoreHostApi.setUp(_FirebaseCoreStub());
  final originalAuth = FirebaseAuthPlatform.instance;
  FirebaseAuthPlatform.instance = _authStub;
  _authStub.attempts.clear();
  _authStub.credential = null;
  addTearDown(() => FirebaseAuthPlatform.instance = originalAuth);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 640);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  SharedPreferences.setMockInitialValues({});
}

class _FirebaseCoreStub extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [];

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions options,
  ) async => CoreInitializeResponse(
    name: appName,
    options: options,
    pluginConstants: {},
  );
}

class _SignedOutAuth extends FirebaseAuthPlatform {
  final attempts = <String>[];
  AuthCredential? credential;

  @override
  UserPlatform? get currentUser => null;

  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) => this;

  @override
  FirebaseAuthPlatform setInitialValues({
    PigeonUserDetails? currentUser,
    String? languageCode,
  }) => this;

  @override
  Future<UserCredentialPlatform> createUserWithEmailAndPassword(
    String email,
    String password,
  ) async {
    attempts.add('register:$email');
    throw FirebaseAuthException(
      code: password.length < 6 ? 'weak-password' : 'email-already-in-use',
    );
  }

  @override
  Future<UserCredentialPlatform> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    attempts.add('login:$email');
    throw FirebaseAuthException(code: 'wrong-password');
  }

  @override
  Future<UserCredentialPlatform> signInWithCredential(
    AuthCredential credential,
  ) async {
    this.credential = credential;
    throw FirebaseAuthException(code: 'operation-not-allowed');
  }
}

class _GooglePickerStub extends GoogleSignInPlatform {
  bool cancel = true;
  String? idToken = 'mock-id-token';

  @override
  Future<void> initWithParams(SignInInitParameters params) async {}

  @override
  Future<bool> isSignedIn() async => false;

  @override
  Future<GoogleSignInUserData?> signIn() async => cancel
      ? null
      : GoogleSignInUserData(email: 'student@example.com', id: 'demo-google');

  @override
  Future<GoogleSignInTokenData> getTokens({
    required String email,
    bool? shouldRecoverAuth,
  }) async => GoogleSignInTokenData(idToken: idToken);
}
