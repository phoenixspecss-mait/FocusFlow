import 'dart:async';
import 'dart:convert';

import 'package:FocusFlow/services/ai/ai_chat_service.dart';
import 'package:FocusFlow/views/ai_agent_view.dart';
import 'package:FocusFlow/views/study_buddy_view.dart';
import 'package:FocusFlow/views/widgets/ai_waiting_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('OpenAI fallback can use the build key without a saved key', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const buildKey = String.fromEnvironment('OPENAI_API_KEY');

    expect(
      await AiFallbackSettings.readKey(),
      buildKey.isEmpty ? null : buildKey,
    );
  });

  testWidgets('streams fallback text and renders the attached physics equation', (
    tester,
  ) async {
    const question = 'Explain this equation';
    const source = 'Notes on the Schrödinger equation';
    const equation =
        r'i\hbar \frac{\partial}{\partial t}\Psi({r}, t) = ( -\frac{\hbar^{2}}{2m}\nabla^{2} + V({r}, t) ) \Psi({r}, t)';
    final chunks = StreamController<List<int>>();
    final requests = <Map<String, dynamic>>[];
    FlutterSecureStorage.setMockInitialValues({
      'focus_ai_openai_fallback_key': 'sk-test-fixture',
    });
    final client = MockClient.streaming((request, body) async {
      final data =
          jsonDecode(await utf8.decoder.bind(body).join())
              as Map<String, dynamic>;
      requests.add(data);
      if (request.url.host == 'generativelanguage.googleapis.com') {
        expect(request.url.queryParameters['alt'], 'sse');
        return http.StreamedResponse(const Stream.empty(), 429);
      }
      expect(request.url.host, 'api.openai.com');
      expect(data['model'], 'gpt-6-luna');
      expect(data['store'], false);
      expect(jsonEncode(data), contains(source));
      expect(jsonEncode(data), contains(question));
      return http.StreamedResponse(chunks.stream, 200);
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AiAgentView(
          service: AiChatService(client: client, apiKey: 'test'),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Attach document'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, source);
    await tester.pump();
    await tester.tap(find.text('Attach'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(find.text('Pasted text'), findsOneWidget);

    await tester.enterText(find.byType(TextField), question);
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(requests, hasLength(2));
    expect(find.text('Using OpenAI fallback'), findsOneWidget);
    final waiting = find.byType(AiWaitingIndicator);
    final dots = find.descendant(
      of: waiting,
      matching: find.byType(DecoratedBox),
    );
    Color? firstDotColor() =>
        (tester.widget<DecoratedBox>(dots.first).decoration as BoxDecoration)
            .color;
    final beforePulse = firstDotColor();
    await tester.pump(const Duration(milliseconds: 150));
    expect(firstDotColor(), isNot(beforePulse));

    void delta(String text) {
      chunks.add(
        utf8.encode(
          'data: ${jsonEncode({'type': 'response.output_text.delta', 'delta': text})}\r\n\r\n',
        ),
      );
    }

    delta(
      r'The equation looks like this:'
      '\n\n'
      r'$$i\hbar',
    );
    await tester.pump(const Duration(milliseconds: 60));
    expect(
      find.text('The equation looks like this:', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(Math), findsNothing);
    expect(waiting, findsNothing);
    expect(find.byTooltip('Stop response'), findsOneWidget);

    delta(equation.substring(r'i\hbar'.length) + r'$$');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(Math), findsOneWidget);

    chunks.add(utf8.encode('data: {"type":"response.completed"}\r\n\r\n'));
    unawaited(chunks.close());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Answered by OpenAI · GPT-6 Luna'), findsOneWidget);
    expect(find.byType(Math), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'Gemini emits only visible parts and handles fragmented UTF-8',
    () async {
      final event =
          'data: ${jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'hidden', 'thought': true},
                    {'text': 'Step 1 · '},
                    {'text': 'Step 2'},
                  ],
                },
                'finishReason': 'STOP',
              },
            ],
          })}\n\n';
      final bytes = utf8.encode(event);
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          Stream.fromIterable(bytes.map((byte) => [byte])),
          200,
        ),
      );
      addTearDown(client.close);
      final service = AiChatService(client: client, apiKey: 'test');
      expect(
        await service
            .reply([], abortTrigger: Completer<void>().future)
            .toList(),
        ['Step 1 · ', 'Step 2'],
      );
    },
  );
  test('OpenAI stream ends after a completed response', () async {
    final client = MockClient.streaming(
      (_, _) async => http.StreamedResponse(
        Stream.value(
          utf8.encode(
            'data: {"type":"response.output_text.delta","delta":"Answer"}\n\n'
            'data: {"type":"response.completed"}\n\n',
          ),
        ),
        200,
      ),
    );
    addTearDown(client.close);
    final service = AiChatService(client: client);
    expect(
      await service
          .openAiReply([], key: 'test', abortTrigger: Completer<void>().future)
          .toList()
          .timeout(const Duration(seconds: 2)),
      ['Answer'],
    );
  });
  testWidgets('Study Buddy makes flashcards with the same OpenAI fallback', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'focus_ai_openai_fallback_key': 'sk-test-fixture',
    });
    final hosts = <String>[];
    final client = MockClient.streaming((request, body) async {
      final payload = jsonDecode(await utf8.decoder.bind(body).join()) as Map;
      hosts.add(request.url.host);
      if (request.url.host == 'generativelanguage.googleapis.com') {
        expect(
          payload['generationConfig']['responseMimeType'],
          'application/json',
        );
        return http.StreamedResponse(const Stream.empty(), 503);
      }
      expect(payload['model'], 'gpt-6-luna');
      expect(payload['text']['format']['type'], 'json_object');
      expect(jsonEncode(payload['input']), contains('cell division'));
      final content = jsonEncode({
        'items': [
          {'front': 'What is mitosis?', 'back': 'Division of a cell nucleus.'},
        ],
      });
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            'data: ${jsonEncode({'type': 'response.output_text.delta', 'delta': content})}\n\n'
            'data: {"type":"response.completed"}\n\n',
          ),
        ),
        200,
      );
    });
    addTearDown(client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: StudyBuddyView(
          service: AiChatService(client: client, apiKey: 'test'),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'cell division');
    await tester.tap(find.text('Generate').first);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(hosts, ['generativelanguage.googleapis.com', 'api.openai.com']);
    expect(find.text('What is mitosis?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
