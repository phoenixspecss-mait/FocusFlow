import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:FocusFlow/services/ai/ai_chat_service.dart';
import 'package:FocusFlow/services/localization_service.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/views/widgets/ai_answer.dart';
import 'package:FocusFlow/views/widgets/ai_waiting_indicator.dart';
import 'package:FocusFlow/views/widgets/glass_segmented_control.dart';
import 'package:flutter/material.dart';

Stream<String> _studyReply(
  AiChatService service,
  String prompt,
  Completer<void> abort, {
  bool jsonOutput = false,
}) => service.replyWithFallback(
  [
    {
      'role': 'user',
      'parts': <Map<String, Object>>[
        {'text': prompt},
      ],
    },
  ],
  abortTrigger: abort.future,
  isCancelled: () => abort.isCompleted,
  jsonOutput: jsonOutput,
);

List<Map<String, dynamic>> _studyItems(String response) {
  final decoded = jsonDecode(response);
  final items = decoded is Map ? decoded['items'] : null;
  if (items is! List ||
      items.isEmpty ||
      items.any((item) => item is! Map<String, dynamic>)) {
    throw const FormatException('Invalid study response.');
  }
  return List<Map<String, dynamic>>.from(items);
}

String _studyError(Object error) => error is AiChatException
    ? error.message
    : error is FormatException
    ? 'The AI returned an invalid study set. Try generating it again.'
    : 'Could not generate study material. Try again.';

class StudyBuddyView extends StatefulWidget {
  const StudyBuddyView({super.key, this.service = const AiChatService()});

  final AiChatService service;

  @override
  State<StudyBuddyView> createState() => _StudyBuddyViewState();
}

class _StudyBuddyViewState extends State<StudyBuddyView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          LocalizationService.t('study_buddy'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: FF.display(25),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) => GlassSegmentedControl(
                selectedIndex: _tabController.index,
                segments: const [
                  GlassSegment('Flashcards', icon: Icons.style_rounded),
                  GlassSegment('Quiz', icon: Icons.quiz_rounded),
                  GlassSegment('Notes', icon: Icons.notes_rounded),
                ],
                onSelected: (index) {
                  final reducedMotion = MediaQuery.disableAnimationsOf(context);
                  _tabController.animateTo(
                    index,
                    duration: reducedMotion ? Duration.zero : null,
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                FlashcardsTab(service: widget.service),
                QuizTab(service: widget.service),
                NotesTab(service: widget.service),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SHARED TOPIC INPUT WIDGET
// ═══════════════════════════════════════════════════════════════════════════════

class _TopicInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool loading;
  final VoidCallback onGenerate;

  const _TopicInput({
    required this.controller,
    required this.hint,
    required this.loading,
    required this.onGenerate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              style: TextStyle(color: FF.textPri, fontSize: 14),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: FF.textSec, fontSize: 14),
                filled: true,
                fillColor: FF.card,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: FF.divider),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: FF.divider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: FF.accent),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: loading ? null : onGenerate,
            style: ElevatedButton.styleFrom(
              backgroundColor: FF.accentFill,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Visibility(
                  visible: !loading,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 16),
                      SizedBox(width: 6),
                      Text(
                        'Generate',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (loading)
                  Semantics(
                    liveRegion: true,
                    label: 'Generating study material',
                    child: AiWaitingIndicator(color: FF.textSec),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// FLASHCARDS TAB
// ═══════════════════════════════════════════════════════════════════════════════

class FlashcardsTab extends StatefulWidget {
  const FlashcardsTab({super.key, this.service = const AiChatService()});

  final AiChatService service;

  @override
  State<FlashcardsTab> createState() => _FlashcardsTabState();
}

class _FlashcardsTabState extends State<FlashcardsTab> {
  final _topicCtrl = TextEditingController();
  List<Map<String, String>> _cards = [];
  int _current = 0;
  bool _flipped = false;
  bool _loading = false;
  Completer<void>? _generation;
  String? _error;

  @override
  void dispose() {
    _generation?.complete();
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty || _loading) return;
    final generation = _generation = Completer<void>();
    setState(() {
      _loading = true;
      _error = null;
      _cards = [];
      _current = 0;
      _flipped = false;
    });

    try {
      final prompt =
          '''
Generate exactly 8 flashcards about: "$topic"

Return a JSON object with a single "items" array. No markdown or commentary.
Each item must have exactly two keys: "front" and "back".
The "front" is a concise question or term (max 15 words).
The "back" is a clear answer or definition (max 40 words).

Example format:
{"items": [
  {"front": "What is photosynthesis?", "back": "The process by which plants use sunlight, water, and CO2 to produce oxygen and glucose."}
]}
''';

      final raw = await _studyReply(
        widget.service,
        prompt,
        generation,
        jsonOutput: true,
      ).join();
      if (!mounted) return;
      final cards = _studyItems(raw)
          .map<Map<String, String>>(
            (e) => {
              'front': (e['front'] ?? e['question'] ?? '').toString().trim(),
              'back': (e['back'] ?? e['answer'] ?? '').toString().trim(),
            },
          )
          .where((c) => c['front']!.isNotEmpty && c['back']!.isNotEmpty)
          .toList();
      if (cards.isEmpty) throw const FormatException('Empty flashcards.');
      setState(() {
        _cards = cards;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _studyError(error);
      });
    } finally {
      if (!generation.isCompleted) generation.complete();
      _generation = null;
    }
  }

  void _next() {
    setState(() {
      _flipped = false;
      _current = (_current + 1) % _cards.length;
    });
  }

  void _prev() {
    setState(() {
      _flipped = false;
      _current = (_current - 1 + _cards.length) % _cards.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopicInput(
          controller: _topicCtrl,
          hint: 'Enter topic (e.g. Photosynthesis)',
          loading: _loading,
          onGenerate: _generate,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '⚠️ $_error',
              style: TextStyle(color: FF.danger, fontSize: 12),
            ),
          ),
        if (_cards.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Card ${_current + 1} of ${_cards.length}',
                  style: TextStyle(
                    color: FF.textSec,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Tap card to reveal answer',
                  style: TextStyle(color: FF.textSec, fontSize: 11),
                ),
              ],
            ),
          ),
          // Progress bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (_current + 1) / _cards.length,
                backgroundColor: FF.card,
                color: FF.accent,
                minHeight: 4,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _flipped = !_flipped),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: _FlipCard(
                  front: _cards[_current]['front']!,
                  back: _cards[_current]['back']!,
                  flipped: _flipped,
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _prev,
                    icon: const Icon(Icons.arrow_back_ios_rounded, size: 14),
                    label: const Text('Prev'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: FF.textPri,
                      side: BorderSide(color: FF.divider),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _next,
                    icon: const Text('Next'),
                    label: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FF.accentFill,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else if (!_loading)
          Expanded(
            child: _EmptyPrompt(
              icon: Icons.style_rounded,
              label: 'Enter a topic above to generate flashcards',
            ),
          ),
      ],
    );
  }
}

// Flip Card widget
class _FlipCard extends StatefulWidget {
  final String front;
  final String back;
  final bool flipped;

  const _FlipCard({
    required this.front,
    required this.back,
    required this.flipped,
  });

  @override
  State<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<_FlipCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _anim = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void didUpdateWidget(_FlipCard old) {
    super.didUpdateWidget(old);
    if (widget.flipped != old.flipped) {
      if (widget.flipped) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final angle = _anim.value * pi;
        final isFront = angle < pi / 2;
        final displayAngle = isFront ? angle : angle - pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..rotateY(displayAngle),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: isFront
                  ? LinearGradient(
                      colors: [FF.surface, FF.accentSoft],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : LinearGradient(
                      colors: [FF.accentFill, const Color(0xFF875792)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              borderRadius: BorderRadius.circular(24),
              border: isFront ? Border.all(color: FF.divider) : null,
              boxShadow: [
                BoxShadow(
                  color: (isFront ? FF.accent : FF.purple).withOpacity(0.15),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isFront
                          ? Icons.help_outline_rounded
                          : Icons.lightbulb_rounded,
                      color: isFront ? FF.textSec : Colors.white70,
                      size: 32,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      isFront ? widget.front : widget.back,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isFront ? FF.textPri : Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isFront ? 'TAP TO FLIP' : 'ANSWER',
                      style: TextStyle(
                        color: isFront
                            ? FF.textSec.withOpacity(0.5)
                            : Colors.white54,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// QUIZ TAB
// ═══════════════════════════════════════════════════════════════════════════════

class QuizQuestion {
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  QuizQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
  });
}

class QuizTab extends StatefulWidget {
  const QuizTab({super.key, this.service = const AiChatService()});

  final AiChatService service;

  @override
  State<QuizTab> createState() => _QuizTabState();
}

class _QuizTabState extends State<QuizTab> {
  final _topicCtrl = TextEditingController();
  List<QuizQuestion> _questions = [];
  int _current = 0;
  int? _selected;
  bool _answered = false;
  int _score = 0;
  bool _finished = false;
  bool _loading = false;
  Completer<void>? _generation;
  String? _error;

  @override
  void dispose() {
    _generation?.complete();
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty || _loading) return;
    final generation = _generation = Completer<void>();
    setState(() {
      _loading = true;
      _error = null;
      _questions = [];
      _current = 0;
      _selected = null;
      _answered = false;
      _score = 0;
      _finished = false;
    });

    try {
      final prompt =
          '''
Generate exactly 6 multiple-choice quiz questions about: "$topic"

Return a JSON object with a single "items" array. No markdown or commentary.
Each item must have:
  - "question": the question string (max 20 words)
  - "options": array of exactly 4 answer strings (keep each under 12 words)
  - "correct": integer index (0-3) of the correct option
  - "explanation": one sentence explaining why the correct answer is right (max 30 words)

Example:
{"items": [
  {
    "question": "What organelle performs photosynthesis?",
    "options": ["Mitochondria", "Chloroplast", "Nucleus", "Ribosome"],
    "correct": 1,
    "explanation": "Chloroplasts contain chlorophyll that absorbs sunlight to drive the photosynthesis reaction."
  }
]}
''';

      final raw = await _studyReply(
        widget.service,
        prompt,
        generation,
        jsonOutput: true,
      ).join();
      if (!mounted) return;
      final questions = _studyItems(raw).map((item) {
        final options = item['options'];
        final correct = item['correct'];
        final question = item['question'];
        if (options is! List ||
            options.length != 4 ||
            options.any(
              (option) => option is! String || option.trim().isEmpty,
            ) ||
            correct is! int ||
            correct < 0 ||
            correct >= options.length ||
            question is! String ||
            question.trim().isEmpty) {
          throw const FormatException('Invalid quiz question.');
        }
        return QuizQuestion(
          question: question,
          options: List<String>.from(options),
          correctIndex: correct,
          explanation: (item['explanation'] ?? '').toString(),
        );
      }).toList();
      setState(() {
        _questions = questions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _studyError(error);
      });
    } finally {
      if (!generation.isCompleted) generation.complete();
      _generation = null;
    }
  }

  void _answer(int idx) {
    if (_answered) return;
    setState(() {
      _selected = idx;
      _answered = true;
      if (idx == _questions[_current].correctIndex) _score++;
    });
  }

  void _next() {
    if (_current + 1 >= _questions.length) {
      setState(() => _finished = true);
    } else {
      setState(() {
        _current++;
        _selected = null;
        _answered = false;
      });
    }
  }

  void _restart() {
    setState(() {
      _current = 0;
      _selected = null;
      _answered = false;
      _score = 0;
      _finished = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopicInput(
          controller: _topicCtrl,
          hint: 'Enter topic (e.g. World War II)',
          loading: _loading,
          onGenerate: _generate,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '⚠️ $_error',
              style: TextStyle(color: FF.danger, fontSize: 12),
            ),
          ),
        if (_questions.isNotEmpty && !_finished) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Question ${_current + 1}/${_questions.length}',
                  style: TextStyle(
                    color: FF.textSec,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: FF.success.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Score: $_score',
                    style: TextStyle(
                      color: FF.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (_current + 1) / _questions.length,
                backgroundColor: FF.card,
                color: FF.accent,
                minHeight: 4,
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                _answered ? 16 : MediaQuery.paddingOf(context).bottom + 16,
              ),
              child: _QuizCard(
                question: _questions[_current],
                selected: _selected,
                answered: _answered,
                onAnswer: _answer,
              ),
            ),
          ),
          if (_answered)
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                MediaQuery.paddingOf(context).bottom + 24,
              ),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _next,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FF.accentFill,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _current + 1 >= _questions.length
                        ? 'See Results'
                        : 'Next Question',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
        ] else if (_finished)
          Expanded(
            child: _QuizResults(
              score: _score,
              total: _questions.length,
              onRetry: _restart,
              onNew: _generate,
            ),
          )
        else if (!_loading)
          Expanded(
            child: _EmptyPrompt(
              icon: Icons.quiz_rounded,
              label: 'Enter a topic above to generate a quiz',
            ),
          ),
      ],
    );
  }
}

class _QuizCard extends StatelessWidget {
  final QuizQuestion question;
  final int? selected;
  final bool answered;
  final ValueChanged<int> onAnswer;

  const _QuizCard({
    required this.question,
    required this.selected,
    required this.answered,
    required this.onAnswer,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: FF.panel(context, radius: 18),
          child: Text(
            question.question,
            style: TextStyle(
              color: FF.textPri,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...List.generate(question.options.length, (i) {
          Color bg = FF.card;
          Color border = FF.divider;
          Color text = FF.textPri;
          IconData? icon;

          if (answered) {
            if (i == question.correctIndex) {
              bg = FF.success.withOpacity(0.12);
              border = FF.success;
              text = FF.success;
              icon = Icons.check_circle_rounded;
            } else if (i == selected) {
              bg = FF.danger.withOpacity(0.12);
              border = FF.danger;
              text = FF.danger;
              icon = Icons.cancel_rounded;
            }
          } else if (selected == i) {
            bg = FF.accentSoft;
            border = FF.accent;
          }

          return GestureDetector(
            onTap: () => onAnswer(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border, width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: border.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        ['A', 'B', 'C', 'D'][i],
                        style: TextStyle(
                          color: text,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      question.options[i],
                      style: TextStyle(
                        color: text,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(icon, color: text, size: 20),
                  ],
                ],
              ),
            ),
          );
        }),
        if (answered) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: FF.accentSoft.withOpacity(0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: FF.accentSoft),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_rounded, color: FF.accent, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    question.explanation,
                    style: TextStyle(
                      color: FF.textSec,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _QuizResults extends StatelessWidget {
  final int score;
  final int total;
  final VoidCallback onRetry;
  final VoidCallback onNew;

  const _QuizResults({
    required this.score,
    required this.total,
    required this.onRetry,
    required this.onNew,
  });

  @override
  Widget build(BuildContext context) {
    final pct = score / total;
    final emoji = pct == 1.0
        ? '🏆'
        : pct >= 0.7
        ? '🎉'
        : pct >= 0.5
        ? '😊'
        : '📚';
    final msg = pct == 1.0
        ? 'Perfect score!'
        : pct >= 0.7
        ? 'Great job!'
        : pct >= 0.5
        ? 'Good effort!'
        : 'Keep studying!';

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          32,
          32,
          32,
          MediaQuery.paddingOf(context).bottom + 32,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 56)),
            const SizedBox(height: 16),
            Text(
              msg,
              style: TextStyle(
                color: FF.textPri,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'You scored $score out of $total',
              style: TextStyle(color: FF.textSec, fontSize: 15),
            ),
            const SizedBox(height: 24),
            // Score ring
            SizedBox(
              width: 100,
              height: 100,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: pct,
                    strokeWidth: 8,
                    backgroundColor: FF.card,
                    color: pct >= 0.7 ? FF.success : FF.warning,
                  ),
                  Text(
                    '${(pct * 100).toInt()}%',
                    style: TextStyle(
                      color: FF.textPri,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.replay_rounded, size: 18),
                label: const Text('Retry Same Quiz'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: FF.accentFill,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onNew,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: const Text('Generate New Quiz'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: FF.textPri,
                  side: BorderSide(color: FF.divider),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// NOTES TAB
// ═══════════════════════════════════════════════════════════════════════════════

class NotesTab extends StatefulWidget {
  const NotesTab({super.key, this.service = const AiChatService()});

  final AiChatService service;

  @override
  State<NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<NotesTab> {
  final _topicCtrl = TextEditingController();
  String _notes = '';
  bool _loading = false;
  Completer<void>? _generation;
  String? _error;
  String _style = 'Summary';

  final _styles = ['Summary', 'Bullet Points', 'Mind Map', 'Study Sheet'];

  @override
  void dispose() {
    _generation?.complete();
    _topicCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty || _loading) return;
    final generation = _generation = Completer<void>();
    setState(() {
      _loading = true;
      _error = null;
      _notes = '';
    });

    try {
      final styleInstruction = switch (_style) {
        'Summary' =>
          'Write a clear, well-structured summary with 3-4 short paragraphs covering the key concepts.',
        'Bullet Points' =>
          'Write organized bullet-point notes using • for main points and  – for sub-points. Group related points under bold headings.',
        'Mind Map' =>
          'Create a text-based mind map. Put the central topic at the top, then use indented levels (→, ••, --) to show branches and sub-branches of related concepts.',
        'Study Sheet' =>
          'Create a structured study sheet with sections: KEY CONCEPTS, IMPORTANT FACTS, DEFINITIONS, and REMEMBER THIS. Use clear headings.',
        _ => 'Write clear, concise notes.',
      };

      final prompt =
          '''
Create study notes about: "$topic"

Format: $_style
$styleInstruction

Keep under 400 words. Student-friendly, accurate, easy to review.
Do not add preamble — start content directly.
''';

      final notes = StringBuffer();
      await for (final chunk in _studyReply(
        widget.service,
        prompt,
        generation,
      )) {
        if (!mounted) return;
        notes.write(chunk);
        setState(() => _notes = notes.toString());
      }
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _studyError(error);
      });
    } finally {
      if (!generation.isCompleted) generation.complete();
      _generation = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _TopicInput(
          controller: _topicCtrl,
          hint: 'Enter topic (e.g. Newton\'s Laws)',
          loading: _loading,
          onGenerate: _generate,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: GlassSegmentedControl(
            selectedIndex: _styles.indexOf(_style),
            enabled: !_loading,
            segments: [for (final style in _styles) GlassSegment(style)],
            onSelected: (index) => setState(() => _style = _styles[index]),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '⚠️ $_error',
              style: TextStyle(color: FF.danger, fontSize: 12),
            ),
          ),
        if (_notes.isNotEmpty)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: FF.panel(context, radius: 18),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  MediaQuery.paddingOf(context).bottom + 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: FF.accentSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _style,
                            style: TextStyle(
                              color: FF.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _topicCtrl.text.trim(),
                          style: TextStyle(color: FF.textSec, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    AiAnswer(_notes, streaming: _loading || _error != null),
                  ],
                ),
              ),
            ),
          )
        else if (!_loading)
          Expanded(
            child: _EmptyPrompt(
              icon: Icons.notes_rounded,
              label: 'Pick a style, enter a topic, and generate notes',
            ),
          ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// SHARED EMPTY STATE
// ═══════════════════════════════════════════════════════════════════════════════

class _EmptyPrompt extends StatelessWidget {
  final IconData icon;
  final String label;

  const _EmptyPrompt({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: FF.card,
              shape: BoxShape.circle,
              border: Border.all(color: FF.divider),
            ),
            child: Icon(icon, color: FF.textSec, size: 30),
          ),
          const SizedBox(height: 16),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: FF.textSec, fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }
}
