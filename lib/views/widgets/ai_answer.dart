import 'package:FocusFlow/views/widgets/focusflow_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:gpt_markdown/gpt_markdown.dart';

final _markdownTokens = RegExp(
  r'```[\s\S]*?(?:```|$)|`[^`\n]*(?:`|$)|'
  r'(?<!\\)\$\$([\s\S]*?)(?:\$\$|$)|'
  r'\\\[([\s\S]*?)(?:\\\]|$)|\\\(([\s\S]*?)(?:\\\)|$)|'
  r'(?<![\\$])\$(?![\s$])(.*?)(?<![\s\\])\$(?!\$)',
  multiLine: false,
);

String normalizeAiMath(String text, {required bool hideIncomplete}) {
  return text.replaceAllMapped(_markdownTokens, (match) {
    final token = match[0]!;
    if (token.startsWith('`')) return token;
    final block = match[1] != null || match[2] != null;
    final closing = match[1] != null
        ? r'$$'
        : match[2] != null
        ? r'\]'
        : match[3] != null
        ? r'\)'
        : r'$';
    final body = (match[1] ?? match[2] ?? match[3] ?? match[4])!.trim();
    if (token.length <= 2 || !token.endsWith(closing)) {
      return hideIncomplete ? '' : token;
    }
    if (body.isEmpty) return '';
    return block ? '\n\n\\[$body\\]\n\n' : '\\($body\\)';
  });
}

class AiAnswer extends StatelessWidget {
  const AiAnswer(this.text, {super.key, this.streaming = false});

  final String text;
  final bool streaming;

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: GptMarkdown(
        normalizeAiMath(text, hideIncomplete: streaming),
        style: TextStyle(color: FF.textPri, fontSize: 15, height: 1.55),
        latexBuilder: _buildEquation,
        imageBuilder: (_, _) => const Text('Image link'),
      ),
    );
  }

  Widget _buildEquation(
    BuildContext context,
    String tex,
    TextStyle style,
    bool inline,
  ) {
    final math = Math.tex(
      tex,
      textStyle: style,
      mathStyle: inline ? MathStyle.text : MathStyle.display,
      onErrorFallback: (_) => Text(tex, style: style),
    );
    if (inline) return math;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        primary: false,
        child: math,
      ),
    );
  }
}
