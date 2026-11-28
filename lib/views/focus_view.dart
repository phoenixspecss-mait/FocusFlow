import 'dart:async';
import 'dart:math' as math;
import 'package:FocusFlow/services/timer_settings_service.dart';
import 'package:FocusFlow/services/platform/stats_service.dart';
import 'package:FocusFlow/services/platform/focus_session_platform.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/views/widgets/glass_segmented_control.dart';
import 'package:FocusFlow/views/timer_settings_view.dart';
import 'package:FocusFlow/services/auth/auth_service.dart';
import 'package:FocusFlow/services/database/database_service.dart';
import 'package:FocusFlow/services/settings_service.dart';
import 'package:FocusFlow/services/localization_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'dart:io';

class FocusView extends StatefulWidget {
  const FocusView({super.key});
  @override
  State<FocusView> createState() => _FocusViewState();
}

class _FocusViewState extends State<FocusView> with WidgetsBindingObserver {
  void _startAppLock(DateTime endTime) {
    focusTimerRunning.value = true;
    unawaited(FocusSessionPlatform.start(endTime));
  }

  void _stopAppLock() {
    if (!focusTimerRunning.value) return;
    focusTimerRunning.value = false;
    unawaited(FocusSessionPlatform.stop());
  }

  // ── Timer state ────────────────────────────────────────────────────────────
  static const int _defaultMinutes = 25;
  int _totalSeconds = _defaultMinutes * 60;
  int _remainSeconds = _defaultMinutes * 60;
  bool _running = false;
  int _sessionsDone = 0;
  Timer? _timer;
  DateTime? _endTime;
  List<_Mode> _modes = [];
  int _modeIndex = 0;

  // ── PDF state ──────────────────────────────────────────────────────────────
  String? _pdfPath;
  String? _pdfName;
  bool _pdfOpen = false;
  int _pdfRevision = 0;
  bool _confirmingExit = false;

  // ── Existing methods (unchanged) ───────────────────────────────────────────
  void _refreshsettings() {
    final settings = TimerSettingsService.instance.settings;
    setState(() {
      _modes = [
        _Mode(LocalizationService.t('pomodoro'), settings.focusMinutes),
        _Mode(LocalizationService.t('short_break'), settings.shortBreakMinutes),
        _Mode(LocalizationService.t('long_break'), settings.longBreakMinutes),
      ];
      _totalSeconds = _modes[_modeIndex].minutes * 60;
      if (!_running) _remainSeconds = _totalSeconds;
    });
  }

  String? get _uid => AuthService.firebase().currentUser?.id;
  final _db = DatabaseService.firebase();
  int _savedTotalSessions = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeData();
  }

  Future<void> _initializeData() async {
    await _loadStats();
    await TimerSettingsService.instance.load();
    if (mounted) _refreshsettings();
  }

  Future<void> _loadStats() async {
    if (_uid == null) return;
    final profile = await _db.getUserProfile(ownerUserId: _uid!);
    if (mounted) {
      setState(() {
        _savedTotalSessions = profile['totalSessions'] ?? 0;
        _sessionsDone = _savedTotalSessions;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _stopAppLock();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _running && _endTime != null) {
      final remaining = _endTime!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _completeTimer();
      } else {
        setState(() => _remainSeconds = remaining);
      }
    }
  }

  void _selectMode(int i) {
    if (i != _modeIndex) HapticFeedback.selectionClick();
    _timer?.cancel();
    _stopAppLock();
    setState(() {
      _modeIndex = i;
      _running = false;
      _endTime = null;
      _totalSeconds = _modes[i].minutes * 60;
      _remainSeconds = _modes[i].minutes * 60;
    });
  }

  Future<bool> _confirmTimerAction(String action) async {
    if (!_running || !SettingsService.instance.strictFocus) return true;
    if (_confirmingExit) return false;
    _confirmingExit = true;
    try {
      return await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: Text('$action this session?'),
              content: const Text(
                'This releases the focus lock before the timer finishes.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep focusing'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text('$action timer'),
                ),
              ],
            ),
          ) ??
          false;
    } finally {
      _confirmingExit = false;
    }
  }

  Future<void> _toggleTimer() async {
    if (_running && SettingsService.instance.strictFocus) {
      if (!await _confirmTimerAction('Pause') || !mounted || !_running) return;
    }
    HapticFeedback.lightImpact();
    if (_running) {
      _timer?.cancel();
      _stopAppLock();
      setState(() {
        _running = false;
        _endTime = null;
      });
      return;
    }

    setState(() {
      if (_remainSeconds == 0) _remainSeconds = _totalSeconds;
      _running = true;
      _endTime = DateTime.now().add(Duration(seconds: _remainSeconds));
    });
    _startAppLock(_endTime!);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = _endTime!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _completeTimer();
      } else {
        setState(() => _remainSeconds = remaining);
      }
    });
  }

  void _completeTimer() {
    _timer?.cancel();
    _stopAppLock();
    setState(() {
      _running = false;
      _remainSeconds = 0;
      _endTime = null;
    });
    HapticFeedback.mediumImpact();
    if (_modeIndex == 0) _onPomodoroComplete();
  }

  Future<void> _onPomodoroComplete() async {
    setState(() => _sessionsDone++);
    if (_uid == null) return;
    await _db.saveTimerSession(
      ownerUserId: _uid!,
      focusMinutes: _modes[0].minutes,
      breakMinutes: _modes[1].minutes,
    );
    await StatsService.recordSession(focusMinutes: _modes[0].minutes);
    if (mounted) _showCompletionSnackbar(_modes[0].minutes);
  }

  void _showCompletionSnackbar(int minutes) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(
              child: Text('$minutes ${LocalizationService.t('session_saved')}'),
            ),
          ],
        ),
        backgroundColor: FF.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(12),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _reset() async {
    if (_running && SettingsService.instance.strictFocus) {
      if (!await _confirmTimerAction('Reset') || !mounted || !_running) return;
    }
    _timer?.cancel();
    _stopAppLock();
    setState(() {
      _running = false;
      _endTime = null;
      _remainSeconds = _totalSeconds;
    });
  }

  String get _timeLabel {
    final m = _remainSeconds ~/ 60;
    final s = _remainSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  double get _progress => 1 - (_remainSeconds / _totalSeconds);
  List<Color> get _modeColors => [FF.accent, FF.success, FF.purple];
  Color get _modeColor => _modeColors[_modeIndex];

  // ── PDF picker ─────────────────────────────────────────────────────────────
  Future<void> _pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (mounted && result != null && result.files.single.path != null) {
      setState(() {
        _pdfPath = result.files.single.path!;
        _pdfRevision++;
        _pdfName = result.files.single.name;
        _pdfOpen = true; // open immediately after picking
      });
    }
  }

  void _openPdf() => setState(() => _pdfOpen = true);
  void _closePdf() => setState(() => _pdfOpen = false);

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_modes.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: CircularProgressIndicator(color: FF.accent)),
      );
    }

    return ListenableBuilder(
      listenable: SettingsService.instance,
      builder: (context, _) {
        return PopScope(
          canPop: !_running && !_pdfOpen, // also block back when PDF is open
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && _pdfOpen) {
              // Back pressed while PDF open — close PDF instead
              _closePdf();
              return;
            }
            if (!didPop && _running) {
              HapticFeedback.heavyImpact();
              unawaited(FocusSessionPlatform.playExitCue());
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    LocalizationService.t('stop_timer_before_leaving'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  backgroundColor: FF.dangerFill,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  margin: const EdgeInsets.all(12),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
          child: Stack(
            children: [
              // ── Main timer scaffold ────────────────────────────────────────
              Scaffold(
                backgroundColor: Colors.transparent,
                appBar: AppBar(
                  elevation: 0,
                  title: Text(
                    LocalizationService.t('focus'),
                    style: FF.display(25),
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: FF.panel(context, radius: 20),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                color: FF.action,
                                size: 16,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$_sessionsDone ${LocalizationService.t('sessions')}',
                                style: TextStyle(
                                  color: FF.textPri,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.settings_outlined,
                        color: _running
                            ? FF.textSec.withValues(alpha: 0.35)
                            : FF.textSec,
                      ),
                      onPressed: _running
                          ? null
                          : () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const TimerSettingsView(),
                                ),
                              );
                              if (mounted) _refreshsettings();
                            },
                    ),
                  ],
                ),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      _buildModeChips(),
                      const SizedBox(height: 40),
                      _buildTimerRing(),
                      const SizedBox(height: 40),
                      _buildControls(),
                      const SizedBox(height: 36),
                      _buildSessionsRow(),
                      const SizedBox(height: 28),
                      _buildPdfCard(), // ← new
                      const SizedBox(height: 16),
                      _buildTipCard(),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),

              if (_pdfPath != null)
                Positioned.fill(
                  child: Offstage(
                    offstage: !_pdfOpen,
                    child: ExcludeFocus(
                      excluding: !_pdfOpen,
                      child: TickerMode(
                        enabled: _pdfOpen,
                        child: _PdfOverlay(
                          key: ValueKey(_pdfRevision),
                          path: _pdfPath!,
                          name: _pdfName ?? 'Document',
                          timerLabel: _timeLabel,
                          modeColor: _modeColor,
                          isRunning: _running,
                          onClose: _closePdf,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ── PDF card (sits between sessions row and tip card) ──────────────────────
  Widget _buildPdfCard() {
    final hasPdf = _pdfPath != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: FF.panel(
        context,
        radius: 14,
        border: Border.all(
          color: hasPdf ? _modeColor.withValues(alpha: 0.4) : FF.divider,
        ),
      ),
      child: hasPdf
          ? Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _modeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.picture_as_pdf_rounded,
                    color: _modeColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pdfName!,
                        style: TextStyle(
                          color: FF.textPri,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        LocalizationService.t('tap_to_read'), // 'Tap to read'
                        style: TextStyle(color: FF.textSec, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                // Open button
                GestureDetector(
                  onTap: _openPdf,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _modeColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      LocalizationService.t('read'), // 'Read'
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Replace PDF button
                GestureDetector(
                  onTap: _pickPdf,
                  child: Icon(
                    Icons.swap_horiz_rounded,
                    color: FF.textSec,
                    size: 20,
                  ),
                ),
              ],
            )
          : GestureDetector(
              onTap: _pickPdf,
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: FF.divider,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.upload_file_rounded,
                      color: FF.textSec,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reading material',
                          style: TextStyle(
                            color: FF.textPri,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Open a PDF during a session',
                          style: TextStyle(color: FF.textSec, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  // ── Unchanged widgets ──────────────────────────────────────────────────────

  Widget _buildModeChips() => GlassSegmentedControl(
    lensKey: const ValueKey('focus-mode-lens'),
    selectedIndex: _modeIndex,
    enabled: !_running,
    segments: [
      for (var index = 0; index < _modes.length; index++)
        GlassSegment(_modes[index].name, color: _modeColors[index]),
    ],
    onSelected: _selectMode,
  );

  Widget _buildTimerRing() {
    return SizedBox.square(
      dimension: 240,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _RingPainter(
                progress: _progress,
                color: _modeColor,
                trackColor: MediaQuery.highContrastOf(context)
                    ? FF.outline
                    : _modeColor.withValues(alpha: 0.15),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 23),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _timeLabel,
                    style: TextStyle(
                      color: FF.textPri,
                      fontSize: 52,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  _modes[_modeIndex].name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: FF.textSec,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 39,
            left: 20,
            right: 20,
            child: ExcludeSemantics(
              excluding: !_running,
              child: AnimatedOpacity(
                opacity: _running ? 1 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 140),
                curve: const Cubic(0.23, 1, 0.32, 1),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      color: FF.action,
                      size: 13,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        LocalizationService.t('focus_lock_on'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: FF.action,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _CircleBtn(
          icon: Icons.replay_rounded,
          label: 'Reset timer',
          size: 52,
          bg: FF.card,
          color: FF.textSec,
          onTap: _reset,
        ),
        const SizedBox(width: 20),
        _CircleBtn(
          icon: _running ? Icons.pause_rounded : Icons.play_arrow_rounded,
          label: _running ? 'Pause timer' : 'Start timer',
          size: 72,
          bg: _modeColor,
          color: FF.isDark ? FF.bg : Colors.white,
          onTap: _toggleTimer,
        ),
        const SizedBox(width: 20),
        _CircleBtn(
          icon: Icons.skip_next_rounded,
          label: 'Next timer mode',
          size: 52,
          bg: FF.card,
          color: _running ? FF.textSec.withValues(alpha: 0.35) : FF.textSec,
          onTap: () => _selectMode((_modeIndex + 1) % _modes.length),
        ),
      ],
    );
  }

  Widget _buildSessionsRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (i) {
        final done = i < _sessionsDone % 4;
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 5),
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? _modeColor : FF.card,
            border: Border.all(color: done ? _modeColor : FF.divider, width: 2),
          ),
        );
      }),
    );
  }

  Widget _buildTipCard() {
    final tips = [
      LocalizationService.t('tip1'),
      LocalizationService.t('tip2'),
      LocalizationService.t('tip3'),
      LocalizationService.t('tip4'),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: FF.panel(context, radius: 14),
      child: Text(
        tips[_sessionsDone % tips.length],
        style: TextStyle(color: FF.textSec, fontSize: 13, height: 1.5),
      ),
    );
  }
}

// ── PDF full-screen overlay widget ────────────────────────────────────────────
class _PdfOverlay extends StatefulWidget {
  final String path;
  final String name;
  final String timerLabel;
  final Color modeColor;
  final bool isRunning;
  final VoidCallback onClose;

  const _PdfOverlay({
    super.key,
    required this.path,
    required this.name,
    required this.timerLabel,
    required this.modeColor,
    required this.isRunning,
    required this.onClose,
  });

  @override
  State<_PdfOverlay> createState() => _PdfOverlayState();
}

class _PdfOverlayState extends State<_PdfOverlay> {
  final _controller = PdfViewerController();
  int _page = 1;
  int _pageCount = 0;

  late final _viewer = SfPdfViewer.file(
    File(widget.path),
    controller: _controller,
    pageLayoutMode: PdfPageLayoutMode.continuous,
    scrollDirection: PdfScrollDirection.vertical,
    pageSpacing: 8,
    canShowScrollHead: true,
    canShowScrollStatus: false,
    enableDoubleTapZooming: true,
    onDocumentLoaded: (_) {
      if (mounted) setState(() => _pageCount = _controller.pageCount);
    },
    onPageChanged: (details) {
      if (mounted && _page != details.newPageNumber) {
        setState(() => _page = details.newPageNumber);
      }
    },
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _jumpToPage() async {
    int? page;
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: 'Page (1–$_pageCount)'),
          onChanged: (value) => page = int.tryParse(value),
          onSubmitted: (value) => Navigator.pop(context, int.tryParse(value)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, page),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    if (!mounted || selected == null) return;
    if (selected < 1 || selected > _pageCount) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enter a page between 1 and $_pageCount.')),
      );
      return;
    }
    _controller.jumpToPage(selected);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FF.bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: widget.onClose,
                    tooltip: 'Back to timer',
                  ),
                  Expanded(
                    child: Text(
                      widget.name,
                      style: TextStyle(
                        color: FF.textPri,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _TimerPill(
                    timerLabel: widget.timerLabel,
                    modeColor: widget.modeColor,
                    isRunning: widget.isRunning,
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
            Expanded(child: _viewer),
            if (_pageCount > 0)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: _jumpToPage,
                    child: Text('Page $_page of $_pageCount'),
                  ),
                  IconButton(
                    tooltip: 'Reset zoom',
                    icon: const Icon(Icons.fit_screen_outlined),
                    onPressed: () => _controller.zoomLevel = 1,
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _TimerPill extends StatelessWidget {
  final String timerLabel;
  final Color modeColor;
  final bool isRunning;

  const _TimerPill({
    required this.timerLabel,
    required this.modeColor,
    required this.isRunning,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isRunning ? modeColor.withValues(alpha: 0.15) : FF.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isRunning ? modeColor.withValues(alpha: 0.5) : FF.divider,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isRunning) ...[
            Icon(Icons.timer_rounded, color: modeColor, size: 13),
            const SizedBox(width: 4),
          ],
          Text(
            timerLabel,
            style: TextStyle(
              color: isRunning ? modeColor : FF.textSec,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Helpers (unchanged) ───────────────────────────────────────────────────────

class _Mode {
  final String name;
  final int minutes;
  const _Mode(this.name, this.minutes);
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.icon,
    required this.label,
    required this.size,
    required this.bg,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final double size;
  final Color bg;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      radius: BorderRadius.circular(size / 2),
      tint: bg,
      child: SizedBox.square(
        dimension: size,
        child: IconButton(
          tooltip: label,
          style: IconButton.styleFrom(
            foregroundColor: color,
            padding: EdgeInsets.zero,
            iconSize: size * 0.44,
          ),
          onPressed: onTap,
          icon: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 130),
            switchInCurve: const Cubic(0.23, 1, 0.32, 1),
            child: Icon(icon, key: ValueKey(icon)),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color, trackColor;
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = (size.width - 16) / 2;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi,
      false,
      Paint()
        ..color = trackColor
        ..strokeWidth = 10
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = color
          ..strokeWidth = 10
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor;
}
