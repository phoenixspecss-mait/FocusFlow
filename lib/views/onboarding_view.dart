import 'package:FocusFlow/views/widgets/entry_surface.dart';
import 'package:FocusFlow/views/widgets/focusflow_wordmark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

typedef _IntroPage = ({
  String artwork,
  String category,
  String title,
  String description,
  Color tint,
});

const List<_IntroPage> _introPages = [
  (
    artwork: 'assets/images/onboarding_focus.webp',
    category: 'Focus timer',
    title: 'Make time for focus',
    description:
        'Set a timer for work and breaks. Keep a PDF open alongside it.',
    tint: Color(0xFFF3E9D6),
  ),
  (
    artwork: 'assets/images/onboarding_plan.webp',
    category: 'Tasks and progress',
    title: 'Give your work a plan',
    description:
        'Keep assignments and goals together. View activity from LeetCode, GitHub, or Codeforces.',
    tint: Color(0xFFECE6F5),
  ),
  (
    artwork: 'assets/images/onboarding_study.webp',
    category: 'Study tools',
    title: 'Make review easier',
    description:
        'Make flashcards, take quizzes, or ask the AI study agent to explain a topic.',
    tint: Color(0xFFF3E7E3),
  ),
];

class OnboardingView extends StatefulWidget {
  const OnboardingView({super.key, required this.onComplete});

  final Future<void> Function() onComplete;

  @override
  State<OnboardingView> createState() => _OnboardingViewState();
}

class _OnboardingViewState extends State<OnboardingView> {
  final _pageController = PageController();
  int _page = 0;
  int _settledPage = 0;
  bool _isMoving = false;
  bool _isSaving = false;

  bool get _isLastPage => _page == _introPages.length - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _goToPage(int page) async {
    if (_isMoving || _isSaving || _pageController.page != _page) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(page);
      return;
    }

    setState(() => _isMoving = true);
    await _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
    if (mounted) setState(() => _isMoving = false);
  }

  Future<void> _continue() async {
    if (_isMoving || _isSaving || _pageController.page != _page) return;
    if (!_isLastPage) {
      await _goToPage(_page + 1);
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.onComplete();
      HapticFeedback.lightImpact();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t save your progress. Try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  bool _onPageSettled(ScrollEndNotification notification) {
    final metrics = notification.metrics;
    if (notification.depth == 0 && metrics is PageMetrics) {
      final page = metrics.page?.round();
      if (page != null && page != _settledPage) {
        _settledPage = page;
        HapticFeedback.selectionClick();
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = _isMoving || _isSaving;

    return EntryBackdrop(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 820;
          final gutter = wide ? 40.0 : 24.0;

          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1120 : 540),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 4),
                    child: Row(
                      children: [
                        const Expanded(child: FocusFlowWordmark(compact: true)),
                        if (_page > 0)
                          Tooltip(
                            message: 'Previous page',
                            excludeFromSemantics: true,
                            child: TextButton.icon(
                              onPressed: isBusy
                                  ? null
                                  : () => _goToPage(_page - 1),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 17,
                              ),
                              label: const Text('Back'),
                            ),
                          )
                        else
                          const SizedBox(height: 48),
                      ],
                    ),
                  ),
                  Expanded(
                    child: NotificationListener<ScrollEndNotification>(
                      onNotification: _onPageSettled,
                      child: PageView.builder(
                        controller: _pageController,
                        itemCount: _introPages.length,
                        physics: _isSaving
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        onPageChanged: (page) => setState(() => _page = page),
                        itemBuilder: (context, index) => _IntroSlide(
                          page: _introPages[index],
                          wide: wide,
                          gutter: gutter,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 16),
                    child: Column(
                      children: [
                        Divider(height: 1, color: EntryPalette.line),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Semantics(
                              label:
                                  'Step ${_page + 1} of ${_introPages.length}',
                              liveRegion: true,
                              child: Row(
                                children: [
                                  for (
                                    var index = 0;
                                    index < _introPages.length;
                                    index++
                                  )
                                    Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        end: 5,
                                      ),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: index == _page
                                              ? EntryPalette.accent
                                              : EntryPalette.line,
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                        ),
                                        child: const SizedBox(
                                          width: 23,
                                          height: 5,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 158,
                                  ),
                                  child: FilledButton(
                                    onPressed: isBusy ? null : _continue,
                                    style: EntryPalette.primaryButton(
                                      context,
                                      loading: _isSaving,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            _isLastPage
                                                ? 'Get started'
                                                : 'Next',
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        if (_isSaving)
                                          const SizedBox.square(
                                            dimension: 16,
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                              semanticsLabel: 'Saving progress',
                                            ),
                                          )
                                        else
                                          const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 18,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _IntroSlide extends StatelessWidget {
  const _IntroSlide({
    required this.page,
    required this.wide,
    required this.gutter,
  });

  final _IntroPage page;
  final bool wide;
  final double gutter;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = !wide && constraints.maxHeight < 500;
        final artworkHeight = wide
            ? (constraints.maxHeight * 0.8).clamp(200.0, 442.0)
            : ((constraints.maxHeight - 450) * 0.56 + 192).clamp(126.0, 336.0);
        final top = wide
            ? 10.0
            : ((constraints.maxHeight - 450) * 0.26).clamp(10.0, 64.0);
        final artwork = GlassSurface(
          tint: EntryPalette.artworkTint(page.tint),
          child: SizedBox(
            height: artworkHeight,
            width: double.infinity,
            child: Padding(
              padding: EdgeInsets.all(wide ? 30 : 9),
              child: Image.asset(
                page.artwork,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
            ),
          ),
        );

        final copy = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(page.category, style: EntryPalette.eyebrow),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(
                page.title,
                style: EntryPalette.display(wide ? 64 : (compact ? 36 : 43)),
              ),
            ),
            const SizedBox(height: 12),
            Text(page.description, style: EntryPalette.body),
          ],
        );

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(gutter, top, gutter, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - top - 16).clamp(
                0.0,
                double.infinity,
              ),
            ),
            child: Column(
              mainAxisAlignment: wide
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(
                    children: [
                      Expanded(flex: 4, child: copy),
                      const SizedBox(width: 64),
                      Expanded(flex: 5, child: artwork),
                    ],
                  )
                else ...[
                  artwork,
                  SizedBox(height: compact ? 18 : 24),
                  copy,
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
