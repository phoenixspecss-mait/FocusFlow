import 'package:FocusFlow/services/auth/auth_service.dart';
import 'package:FocusFlow/services/database/database_service.dart';
import 'package:FocusFlow/services/platform/focus_session_platform.dart';
import 'package:FocusFlow/views/progress_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:FocusFlow/views/widgets/glass_segmented_control.dart';
import 'package:FocusFlow/views/widgets/focusflow_theme.dart';
import 'package:FocusFlow/views/widgets/profile_details_dialog.dart';
import 'package:FocusFlow/views/focus_view.dart';
import 'package:FocusFlow/views/tasks_view.dart';
import 'package:FocusFlow/views/ai_agent_view.dart';
import 'package:FocusFlow/views/profile_view.dart';
import 'package:FocusFlow/views/notes_view.dart';
import 'package:FocusFlow/views/feed_view.dart';
import 'package:FocusFlow/views/study_buddy_view.dart';
import 'package:FocusFlow/services/settings_service.dart';
import 'package:FocusFlow/services/localization_service.dart';

export 'package:FocusFlow/views/widgets/focusflow_theme.dart';

// Global notifier — true when a Focus timer is actively running
final ValueNotifier<bool> focusTimerRunning = ValueNotifier(false);

enum AppDestination {
  home,
  focus,
  progress,
  feed,
  ai,
  study,
  profile,
  tasks;

  bool get availableDuringFocus =>
      this == focus ||
      (!SettingsService.instance.strictFocus && (this == ai || this == study));
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> with WidgetsBindingObserver {
  AppDestination _destination = AppDestination.home;
  bool _showExitWarning = false;
  int _progressRefreshTrigger = 0;
  bool _initialProfileSaved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerProfileSetup());
  }

  Future<void> _offerProfileSetup() async {
    if (!mounted) return;
    final user = AuthService.firebase().currentUser;
    if (user == null ||
        (!user.isEmailVeified && (user.phoneNumber?.isEmpty ?? true))) {
      return;
    }

    final saved = await promptForMissingProfileDetails(
      context,
      database: DatabaseService.firebase(),
      ownerUserId: user.id,
      verifiedPhoneNumber: user.phoneNumber,
    );
    if (mounted && saved) setState(() => _initialProfileSaved = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (focusTimerRunning.value &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive)) {
      setState(() => _showExitWarning = true);
    }
    if (state == AppLifecycleState.resumed) {
      setState(() => _showExitWarning = false);
    }
  }

  void openDestination(AppDestination destination) {
    if (focusTimerRunning.value && !destination.availableDuringFocus) {
      FocusSessionPlatform.playExitCue();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(LocalizationService.t('stop_timer_before_leaving')),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    if (_destination != destination) {
      FocusManager.instance.primaryFocus?.unfocus();
      HapticFeedback.selectionClick();
    }
    setState(() {
      _destination = destination;
      if (destination == AppDestination.progress) _progressRefreshTrigger++;
    });
  }

  Future<void> _showMore() async {
    HapticFeedback.selectionClick();
    final destination = await showGlassSheet<AppDestination>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => _MoreDestinations(selected: _destination),
    );
    if (mounted && destination != null) openDestination(destination);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SettingsService.instance,
      builder: (context, _) {
        return Stack(
          children: [
            Scaffold(
              backgroundColor: FF.bg,
              extendBody: true,
              body: FocusFlowBackdrop(
                child: IndexedStack(
                  index: _destination.index,
                  sizing: StackFit.expand,
                  children: [
                    for (final destination in AppDestination.values)
                      TickerMode(
                        enabled: _destination == destination,
                        child: switch (destination) {
                          AppDestination.home => NotesView(),
                          AppDestination.focus => _AboveNavigation(
                            child: FocusView(),
                          ),
                          AppDestination.progress => ProgressView(
                            key: ValueKey(_progressRefreshTrigger),
                          ),
                          AppDestination.feed => _AboveNavigation(
                            child: FeedView(
                              active: _destination == destination,
                            ),
                          ),
                          AppDestination.ai => AiAgentView(),
                          AppDestination.study => StudyBuddyView(),
                          AppDestination.profile => ProfileView(
                            key: ValueKey(_initialProfileSaved),
                          ),
                          AppDestination.tasks => _AboveNavigation(
                            child: TasksView(),
                          ),
                        },
                      ),
                  ],
                ),
              ),
              bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
                  ? null
                  : ValueListenableBuilder<bool>(
                      valueListenable: focusTimerRunning,
                      builder: (context, isRunning, _) => _BottomNav(
                        destination: _destination,
                        isLocked: isRunning,
                        onSelect: openDestination,
                        onMore: _showMore,
                      ),
                    ),
            ),
            if (_showExitWarning)
              _FocusExitWarningOverlay(
                onDismiss: () => setState(() => _showExitWarning = false),
              ),
          ],
        );
      },
    );
  }
}

class _AboveNavigation extends StatelessWidget {
  const _AboveNavigation({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(top: false, left: false, right: false, child: child);
  }
}

// ── Exit-warning full-screen overlay ──────────────────────────────────────────

class _FocusExitWarningOverlay extends StatefulWidget {
  final VoidCallback onDismiss;
  const _FocusExitWarningOverlay({required this.onDismiss});

  @override
  State<_FocusExitWarningOverlay> createState() =>
      _FocusExitWarningOverlayState();
}

class _FocusExitWarningOverlayState extends State<_FocusExitWarningOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    )..forward();
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: Container(
        color: Colors.black.withValues(alpha: 0.85),
        child: Center(
          child: ScaleTransition(
            scale: _scale,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 32),
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: FF.card,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: FF.danger.withValues(alpha: 0.6),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: FF.danger.withValues(alpha: 0.25),
                    blurRadius: 40,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: FF.danger.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: FF.danger.withValues(alpha: 0.4),
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      color: FF.danger,
                      size: 36,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Focus Session Active!',
                    style: TextStyle(
                      color: FF.textPri,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'You tried to leave while your Pomodoro timer is running.\n\nStay focused — you\'re almost there! 💪',
                    style: TextStyle(
                      color: FF.textSec,
                      fontSize: 14,
                      height: 1.55,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: GestureDetector(
                      onTap: widget.onDismiss,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [FF.accentFill, const Color(0xFF875792)],
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.timer_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Back to Focus',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () {
                      focusTimerRunning.value = false;
                      widget.onDismiss();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'Stop timer and exit session',
                        style: TextStyle(
                          color: FF.textSec,
                          fontSize: 12,
                          decoration: TextDecoration.underline,
                          decorationColor: FF.textSec,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.destination,
    required this.isLocked,
    required this.onSelect,
    required this.onMore,
  });

  final AppDestination destination;
  final bool isLocked;
  final ValueChanged<AppDestination> onSelect;
  final VoidCallback onMore;

  static const _destinations = [
    AppDestination.home,
    AppDestination.focus,
    AppDestination.progress,
  ];

  @override
  Widget build(BuildContext context) {
    final selected = _destinations.indexOf(destination);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: GlassSegmentedControl(
            lensKey: const ValueKey('navigation-lens'),
            navigation: true,
            selectedIndex: selected == -1 ? 3 : selected,
            segments: [
              GlassSegment(
                LocalizationService.t('home'),
                icon: Icons.home_outlined,
                enabled: !isLocked,
              ),
              GlassSegment(
                LocalizationService.t('focus'),
                icon: Icons.timer_outlined,
              ),
              GlassSegment(
                LocalizationService.t('progress'),
                icon: Icons.bar_chart_rounded,
                enabled: !isLocked,
              ),
              GlassSegment(
                LocalizationService.t('more'),
                icon: Icons.more_horiz_rounded,
                selects: false,
              ),
            ],
            onSelected: (index) =>
                index == 3 ? onMore() : onSelect(_destinations[index]),
            onUnavailable: (index) => onSelect(_destinations[index]),
          ),
        ),
      ),
    );
  }
}

class _MoreDestinations extends StatelessWidget {
  const _MoreDestinations({required this.selected});

  final AppDestination selected;

  static const _items = [
    (
      destination: AppDestination.tasks,
      label: 'tasks',
      icon: Icons.task_alt_rounded,
    ),
    (
      destination: AppDestination.study,
      label: 'study_buddy',
      icon: Icons.school_outlined,
    ),
    (
      destination: AppDestination.ai,
      label: 'ai',
      icon: Icons.chat_bubble_outline_rounded,
    ),
    (
      destination: AppDestination.feed,
      label: 'feed',
      icon: Icons.dynamic_feed_outlined,
    ),
    (
      destination: AppDestination.profile,
      label: 'profile',
      icon: Icons.person_outline_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ValueListenableBuilder<bool>(
        valueListenable: focusTimerRunning,
        builder: (context, locked, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 32,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 14),
                    decoration: ShapeDecoration(
                      color: FF.outline,
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: Text(
                    LocalizationService.t('more'),
                    style: FF.display(25),
                  ),
                ),
                if (locked)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Text(
                      LocalizationService.t(
                        SettingsService.instance.strictFocus
                            ? 'stop_timer_before_leaving'
                            : 'focus_tools_available',
                      ),
                      style: TextStyle(color: FF.textSec, fontSize: 13),
                    ),
                  ),
                for (final item in _items)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    minTileHeight: 54,
                    selected: selected == item.destination,
                    selectedColor: FF.textPri,
                    selectedTileColor: FF.accentSoft,
                    enabled: !locked || item.destination.availableDuringFocus,
                    leading: Icon(item.icon, size: 22),
                    title: Text(LocalizationService.t(item.label)),
                    trailing: locked && !item.destination.availableDuringFocus
                        ? const Icon(Icons.lock_outline, size: 17)
                        : selected == item.destination
                        ? const Icon(Icons.check_rounded, size: 20)
                        : const Icon(Icons.chevron_right_rounded, size: 20),
                    onTap: () => Navigator.pop(context, item.destination),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
