import 'dart:async';
import 'dart:convert';
import 'dart:typed_data' show BytesBuilder;

import 'package:FocusFlow/services/ai/ai_chat_service.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:FocusFlow/views/widgets/ai_answer.dart';
import 'package:FocusFlow/views/widgets/ai_waiting_indicator.dart';

const _attachmentLimit = (kIsWeb ? 2 : 8) * 1024 * 1024;
const _textLimit = 512 * 1024;
const _welcome =
    'Ask a study question or attach a file to work through it together.';

typedef _Message = ({String text, bool user, String? attachment});
typedef _Attachment = ({String name, Map<String, Object> part});
typedef _Turn = Map<String, Object>;

enum _StudyAction {
  summary('Summarize', 'Summarize the key points of this attachment.'),
  flashcards(
    'Flashcards',
    'Make 8–12 question-and-answer flashcards from this attachment.',
  ),
  quiz(
    'Quiz',
    'Make a six-question multiple-choice quiz from this attachment, with an answer key at the end.',
  ),
  notes(
    'Notes',
    'Turn this attachment into structured study notes with headings and key terms.',
  );

  const _StudyAction(this.label, this.prompt);
  final String label;
  final String prompt;
}

class AiAgentView extends StatefulWidget {
  const AiAgentView({super.key, this.service = const AiChatService()});

  final AiChatService service;

  @override
  State<AiAgentView> createState() => _AiAgentViewState();
}

class _AiAgentViewState extends State<AiAgentView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _composerKey = GlobalKey();
  double _composerHeight = 65;
  bool _measureScheduled = false;
  final _history = <_Turn>[];
  final _messages = <_Message>[];
  _Attachment? _attachment;
  _Attachment? _sharedAttachment;
  Completer<void>? _active;
  Timer? _flushTimer;
  StringBuffer? _reply;
  String _visibleReply = '';
  String? _notice;
  bool _picking = false;
  bool _usingFallback = false;
  bool _scrollScheduled = false;

  bool get _sending => _active != null;
  _Attachment? get _document => _attachment ?? _sharedAttachment;

  Future<void> _pickAttachment() async {
    if (_sending || _picking) return;
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'txt', 'md', 'png', 'jpg', 'jpeg', 'webp'],
        withReadStream: true,
      );
      if (!mounted || result == null) return;
      final file = result.files.single;
      final mime = switch (file.extension?.toLowerCase()) {
        'pdf' => 'application/pdf',
        'txt' || 'md' => 'text/plain',
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        _ => throw const AiChatException(
          'Choose a PDF, TXT, Markdown, PNG, JPEG, or WebP file.',
        ),
      };
      final limit = mime == 'text/plain' ? _textLimit : _attachmentLimit;
      final limitLabel = mime == 'text/plain'
          ? '512 KB'
          : kIsWeb
          ? '2 MB'
          : '8 MB';
      if (file.size > limit) {
        throw AiChatException('Choose a file smaller than $limitLabel.');
      }
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in file.readStream ?? file.xFile.openRead()) {
        if (!mounted) return;
        if (buffer.length + chunk.length > limit) {
          throw AiChatException('Choose a file smaller than $limitLabel.');
        }
        buffer.add(chunk);
      }
      final bytes = buffer.takeBytes();
      if (bytes.isEmpty) throw const AiChatException('This file is empty.');
      final Map<String, Object> part = mime == 'text/plain'
          ? {'text': 'Attachment: ${file.name}\n\n${utf8.decode(bytes)}'}
          : {
              'inlineData': {'mimeType': mime, 'data': base64Encode(bytes)},
            };
      if (mounted) {
        setState(() {
          _attachment = (name: file.name, part: part);
          _notice = null;
        });
      }
    } on AiChatException catch (error) {
      if (mounted) setState(() => _notice = error.message);
    } on FormatException {
      if (mounted)
        setState(() => _notice = 'Save the text file as UTF-8 and try again.');
    } catch (_) {
      if (mounted)
        setState(() => _notice = 'Could not open that file. Try another file.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pasteText() async {
    if (_sending || _picking) return;
    final text = await showDialog<String>(
      context: context,
      builder: (_) => const _ChatTextDialog(isKey: false),
    );
    if (!mounted || text == null || _sending) return;
    if (utf8.encode(text).length > _textLimit) {
      setState(() => _notice = 'Paste up to 512 KB of text.');
      return;
    }
    setState(() {
      _attachment = (
        name: 'Pasted text',
        part: {'text': 'Pasted attachment:\n\n$text'},
      );
      _notice = null;
    });
  }

  Future<void> _configureFallback() async {
    try {
      final wasSet = await AiFallbackSettings.hasSavedKey();
      if (!mounted) return;
      final result = await showDialog<String>(
        context: context,
        builder: (_) => _ChatTextDialog(isKey: true, canRemove: wasSet),
      );
      if (result == null) return;
      await AiFallbackSettings.save(result);
      if (mounted)
        setState(
          () => _notice = result.isNotEmpty
              ? 'OpenAI fallback is ready.'
              : AiFallbackSettings.hasBuildKey
              ? 'Saved key removed. The build’s OpenAI key is active.'
              : 'OpenAI fallback removed.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () => _notice = 'Could not update the fallback key on this device.',
        );
    }
  }

  _Turn _turn(String role, List<Map<String, Object>> parts) => {
    'role': role,
    'parts': parts,
  };

  Future<void> _send({String? prompt}) async {
    if (_sending || _picking) return;
    final draft = _input.text.trim();
    final attachment = _document;
    final newlyAttached = _attachment;
    final question =
        prompt ?? (draft.isNotEmpty ? draft : 'Summarize this attachment.');
    if (prompt == null && draft.isEmpty && attachment == null) return;

    final active = Completer<void>();
    final reply = StringBuffer();
    final questionPart = {'text': question};
    final userTurn = _turn('user', [
      questionPart,
      if (attachment != null) attachment.part,
    ]);
    // Prior turns hold text only. Include the active document once per request.
    final turns = [..._history, userTurn];
    if (prompt == null) _input.clear();
    setState(() {
      _active = active;
      _reply = reply;
      _visibleReply = '';
      _notice = null;
      _usingFallback = false;
      _messages.add((
        text: question,
        user: true,
        attachment: newlyAttached?.name,
      ));
    });
    _followLatest(force: true);

    bool isCurrent() => mounted && identical(_active, active);

    Future<void> consume(Stream<String> chunks) async {
      await for (final chunk in chunks) {
        if (!isCurrent()) return;
        reply.write(chunk);
        if (_visibleReply.isEmpty && reply.toString().trim().isNotEmpty) {
          _publishReply();
        } else {
          _flushTimer ??= Timer(
            const Duration(milliseconds: 48),
            _publishReply,
          );
        }
      }
    }

    try {
      await consume(
        widget.service.replyWithFallback(
          turns,
          abortTrigger: active.future,
          isCancelled: () => !isCurrent(),
          onFallback: () {
            reply.clear();
            setState(() => _usingFallback = true);
          },
        ),
      );
      if (!isCurrent()) return;
      final answer = reply.toString().trim();
      _history
        ..add(
          _turn('user', [
            if (attachment != null)
              {'text': 'Attachment referenced: ${attachment.name}'},
            questionPart,
          ]),
        )
        ..add(
          _turn('model', [
            {'text': answer},
          ]),
        );
      setState(() {
        _sharedAttachment = attachment;
        _attachment = null;
        _notice = _usingFallback
            ? 'Answered by OpenAI · ${AiChatService.fallbackModelLabel}'
            : null;
      });
      _finishReply();
    } catch (error) {
      if (!isCurrent()) return;
      if (reply.toString().trim().isEmpty) {
        setState(() => _messages.removeLast());
        if (prompt == null && _input.text.isEmpty) _input.text = draft;
      }
      _finishReply(
        notice: error is AiChatException
            ? error.message
            : 'Could not connect. Check your connection and try again.',
        interrupted: true,
      );
    } finally {
      if (!active.isCompleted) active.complete();
    }
  }

  void _publishReply() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (!mounted || _reply == null) return;
    _followLatest();
    setState(() => _visibleReply = _reply.toString().trimLeft());
  }

  void _finishReply({String? notice, bool interrupted = false}) {
    _followLatest();
    _flushTimer?.cancel();
    _flushTimer = null;
    final text = _reply?.toString().trim() ?? '';
    final active = _active;
    setState(() {
      if (text.isNotEmpty) {
        _messages.add((
          text: interrupted
              ? normalizeAiMath(text, hideIncomplete: true)
              : text,
          user: false,
          attachment: null,
        ));
      }
      _active = null;
      _reply = null;
      _visibleReply = '';
      if (notice != null) _notice = notice;
    });
    if (active != null && !active.isCompleted) active.complete();
  }

  void _measureComposer() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) return;
      final height = _composerKey.currentContext?.size?.height;
      if (height == null || height == _composerHeight) return;
      _followLatest();
      setState(() => _composerHeight = height);
    });
  }

  void _followLatest({bool force = false}) {
    if (_scrollScheduled ||
        (!force && _scroll.hasClients && _scroll.position.extentAfter > 72))
      return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (mounted && _scroll.hasClients)
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _flushTimer?.cancel();
    final active = _active;
    _active = null;
    if (active != null && !active.isCompleted) active.complete();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    _measureComposer();
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Focus AI'),
        actions: [
          if (!kIsWeb)
            IconButton(
              tooltip: 'OpenAI fallback settings',
              onPressed: _sending ? null : _configureFallback,
              icon: const Icon(Icons.settings_outlined),
            ),
          IconButton(
            tooltip: 'Clear chat',
            onPressed:
                _sending || _picking || (_messages.isEmpty && _document == null)
                ? null
                : () => setState(() {
                    _messages.clear();
                    _history.clear();
                    _attachment = null;
                    _sharedAttachment = null;
                    _notice = null;
                  }),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          ListView.builder(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              _composerHeight + bottomInset + 8,
            ),
            itemCount: 1 + _messages.length + (_sending ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == 0) return const _ChatBubble(text: _welcome);
              if (index > _messages.length) {
                return _visibleReply.trim().isEmpty
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          decoration: FF.panel(context, radius: 16),
                          child: AiWaitingIndicator(color: FF.action),
                        ),
                      )
                    : _ChatBubble(text: _visibleReply, live: true);
              }
              final message = _messages[index - 1];
              return _ChatBubble(
                text: message.text,
                user: message.user,
                attachment: message.attachment,
              );
            },
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: bottomInset,
            child: NotificationListener<SizeChangedLayoutNotification>(
              onNotification: (_) {
                _measureComposer();
                return false;
              },
              child: SizeChangedLayoutNotifier(
                child: Column(
                  key: _composerKey,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_document case final document?)
                      _buildAttachment(document),
                    if (_sending || _notice != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 3, 20, 6),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: AnimatedSwitcher(
                            duration: reducedMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 150),
                            switchInCurve: const Cubic(0.23, 1, 0.32, 1),
                            layoutBuilder: (current, _) =>
                                current ?? const SizedBox.shrink(),
                            child: _buildStatus(),
                          ),
                        ),
                      ),
                    _buildComposer(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatus() {
    final label = _sending
        ? (_usingFallback
              ? 'Using OpenAI fallback'
              : _visibleReply.isNotEmpty
              ? 'Writing reply'
              : _document != null
              ? 'Reading attachment'
              : 'Waiting for Gemini')
        : _notice!;
    return Semantics(
      key: ValueKey(label),
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            _sending ? Icons.auto_awesome_outlined : Icons.info_outline,
            size: 16,
            color: FF.action,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: FF.textSec, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachment(_Attachment document) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 5),
      padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
      decoration: FF.panel(context, radius: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.description_outlined, color: FF.action, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  document.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: 'Remove attachment',
                onPressed: _sending || _picking
                    ? null
                    : () => setState(() {
                        if (_attachment != null) {
                          _attachment = null;
                        } else {
                          _sharedAttachment = null;
                        }
                      }),
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
            ],
          ),
          if (_attachment != null && !_sending)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final action in _StudyAction.values)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ActionChip(
                        label: Text(action.label),
                        onPressed: _picking
                            ? null
                            : () => _send(prompt: action.prompt),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      padding: const EdgeInsets.fromLTRB(4, 5, 6, 5),
      decoration: FF.panel(context, radius: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          PopupMenuButton<String>(
            tooltip: 'Attach document',
            enabled: !_sending && !_picking,
            icon: const Icon(Icons.attach_file_rounded),
            onSelected: (value) =>
                value == 'file' ? _pickAttachment() : _pasteText(),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'file',
                child: Text('Choose PDF, text, or image'),
              ),
              PopupMenuItem(value: 'paste', child: Text('Paste text')),
            ],
          ),
          Expanded(
            child: TextField(
              controller: _input,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: _picking
                    ? 'Opening file…'
                    : _document == null
                    ? 'Ask a question…'
                    : 'Ask about this file…',
                filled: true,
                fillColor: FF.card,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          ValueListenableBuilder(
            valueListenable: _input,
            builder: (_, value, _) => IconButton.filled(
              tooltip: _sending ? 'Stop response' : 'Send message',
              style: IconButton.styleFrom(
                backgroundColor: FF.accentFill,
                foregroundColor: Colors.white,
              ),
              onPressed: _sending
                  ? () => _finishReply(
                      notice: 'Response stopped.',
                      interrupted: true,
                    )
                  : !_picking &&
                        (value.text.trim().isNotEmpty || _document != null)
                  ? () => _send()
                  : null,
              icon: Icon(
                _sending ? Icons.stop_rounded : Icons.arrow_upward_rounded,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTextDialog extends StatefulWidget {
  const _ChatTextDialog({required this.isKey, this.canRemove = false});

  final bool isKey;
  final bool canRemove;

  @override
  State<_ChatTextDialog> createState() => _ChatTextDialogState();
}

class _ChatTextDialogState extends State<_ChatTextDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isKey = widget.isKey;
    return AlertDialog(
      title: Text(isKey ? 'OpenAI fallback' : 'Paste text'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isKey) ...[
            const Text(
              'If Gemini fails before answering, OpenAI can receive the same question and attachment and bill your API account. The key is stored on this device.',
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _text,
            autofocus: true,
            maxLines: isKey ? 1 : 7,
            obscureText: isKey,
            autocorrect: !isKey,
            enableSuggestions: !isKey,
            decoration: InputDecoration(
              labelText: isKey ? 'New OpenAI API key' : 'Document text',
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        if (widget.canRemove)
          TextButton(
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('Remove key'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ValueListenableBuilder(
          valueListenable: _text,
          builder: (_, value, _) {
            final text = value.text.trim();
            final valid = isKey
                ? text.startsWith('sk-') && !RegExp(r'\s').hasMatch(text)
                : text.isNotEmpty;
            return FilledButton(
              onPressed: valid ? () => Navigator.pop(context, text) : null,
              child: Text(isKey ? 'Save key' : 'Attach'),
            );
          },
        ),
      ],
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({
    required this.text,
    this.user = false,
    this.live = false,
    this.attachment,
  });

  final String text;
  final bool user;
  final bool live;
  final String? attachment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: user
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: LayoutBuilder(
        builder: (context, constraints) => ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (constraints.maxWidth * (user ? 0.83 : 1)).clamp(0, 720),
          ),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: user
                ? BoxDecoration(
                    color: FF.accentFill,
                    borderRadius: BorderRadius.circular(16),
                  )
                : FF.panel(context, radius: 16),
            child: user
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (attachment case final name?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      Text(
                        text,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                    ],
                  )
                : AiAnswer(text, streaming: live),
          ),
        ),
      ),
    );
  }
}
