import 'dart:convert';

import 'package:FocusFlow/services/platform/focus_videos.dart';
import 'package:FocusFlow/views/feed_view.dart';
import 'package:FocusFlow/views/video_player_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Study results open the FocusFlow video player', (tester) async {
    final navigation = _FeedNavigationObserver();
    await tester.pumpWidget(
      MaterialApp(home: const FeedView(), navigatorObservers: [navigation]),
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.timer_rounded), findsNothing);
    await tester.enterText(find.byType(TextField), 'dlcd unit 3 ipu');
    await tester.tap(find.byTooltip('Search videos'));
    await tester.pumpAndSettle();
    expect(find.text('Search on YouTube'), findsNothing);
    final lesson = find.text('Register Transfer Language and Micro-operations');
    expect(lesson, findsOneWidget);
    await tester.ensureVisible(lesson);
    await tester.pumpAndSettle();
    final context = tester.element(lesson);
    await tester.tap(lesson);
    final route = navigation.last as MaterialPageRoute<dynamic>;
    expect(route.builder(context), isA<VideoPlayerView>());
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test(
    'curated search works without an API key and keeps the two scopes separate',
    () async {
      final service = FocusVideoSearch(
        client: MockClient(
          (_) async => throw StateError('Unexpected network call'),
        ),
        apiKey: '',
      );
      expect(
        (await service.search(
          'history',
          FocusVideoScope.study,
        )).videos.single.channel,
        'CrashCourse',
      );
      expect(
        (await service.search(
          'football highlights',
          FocusVideoScope.study,
        )).videos,
        isEmpty,
      );
      expect(
        (await service.search('motivation', FocusVideoScope.study)).videos,
        isEmpty,
      );
      expect(
        (await service.search('motivation', FocusVideoScope.motivation)).videos,
        isNotEmpty,
      );
    },
  );

  test('Study filters off-topic, short and unembeddable videos', () async {
    final service = _service([
      _video('study000001', 'Black holes explained'),
      _video('study000002', 'Black holes explained', duration: 'PT3M'),
      _video('study000003', 'Black holes explained #shorts'),
      _video(
        'study000004',
        'Black holes explained',
        description: 'Watch youtube.com/shorts/elsewhere',
      ),
      _video('study000005', 'Black holes explained', tags: ['shorts']),
      _video('study000006', 'Planet formation explained'),
      _video('study000007', 'Black holes gameplay'),
      _video('study000008', 'Black holes motivation tutorial'),
      _video('study000009', 'Black holes explained', embeddable: false),
      _video('study000010', 'Black holes explained', duration: ''),
      _video('study000011', 'Black holes lecture', category: '28'),
      _video('study000012', 'Black holes compilation', category: '28'),
    ]);
    final results = await service.search('black holes', FocusVideoScope.study);
    expect(
      results.videos.map((video) => video.id),
      unorderedEquals(['study000001', 'study000004', 'study000011']),
    );
  });

  test('the classifier keeps lessons across fields and categories', () async {
    final service = _service([
      _video(
        'study000021',
        'Reading the margins',
        category: '24',
        description:
            'We examine medieval manuscripts and compare two annotations to understand the author’s historical context. Follow a guided analysis of a primary source.',
      ),
      _video(
        'study000022',
        'Medieval manuscripts cinematic compilation',
        description: 'Dramatic music and relaxing clips in the background.',
      ),
      _video(
        'study000023',
        'Troubleshooting a kiln firing',
        category: '26',
        description:
            'Compare ceramics glaze samples and interpret the results after measuring temperature. A practical demonstration explains how to correct common mistakes.',
      ),
      _video(
        'study000024',
        'Orden de las palabras',
        category: '24',
        description:
            'Lingüística y sintaxis. Ejemplos, ejercicios y explicación del método.',
      ),
    ]);
    for (final (query, id) in [
      ('medieval manuscripts', 'study000021'),
      ('ceramics glaze', 'study000023'),
      ('lingüística sintaxis', 'study000024'),
    ]) {
      final results = await service.search(query, FocusVideoScope.study);
      expect(results.videos.map((video) => video.id), [id], reason: query);
    }
  });

  test(
    'motivation requires an approved channel ID, relevant content, and long-form video',
    () async {
      const ted = 'UCAuUUnT6oDeKwE6v1NGQxug';
      final service = _service([
        _video('motiv000001', 'Build a resilient mindset', channelId: ted),
        _video('motiv000002', 'Build a resilient mindset'),
        _video('motiv000003', 'Focus on your goals #shorts', channelId: ted),
        _video(
          'motiv000004',
          'Astronomy and space exploration',
          channelId: ted,
        ),
      ]);
      final results = await service.search(
        'motivational videos',
        FocusVideoScope.motivation,
      );
      expect(
        results.videos
            .map((video) => video.id)
            .where((id) => id.startsWith('motiv')),
        ['motiv000001'],
      );
    },
  );

  test('the local library recognizes MAIT and IPU DLCD syllabus searches', () {
    final service = FocusVideoSearch(apiKey: '');
    addTearDown(service.close);
    for (final query in ['dlcd unit 3 ipu', 'MAIT DLCD Unit-III']) {
      expect(
        service.curated(FocusVideoScope.study, query).map((video) => video.id),
        ['YsJnbTNRbTg', 'rOw9Q7PCtHg'],
      );
    }
    expect(service.curated(FocusVideoScope.study, 'dlcd unit 4 ipu'), isEmpty);
  });

  test('Study keeps sparse syllabus titles and filters wrong units', () async {
    final service = _service([
      _video('study000031', 'Network Theory Unit-III', category: '24'),
      _video('study000032', 'Network Theory Unit-II Lecture', category: '24'),
      _video('study000033', 'Network Theory Unit-III', duration: 'PT50S'),
      _video('study000034', 'Network Theory Unit-III gameplay compilation'),
      _video('study000035', 'Moisture Analysis Unit-III Lecture'),
    ]);
    final results = await service.search(
      'network theory unit 3 vtu',
      FocusVideoScope.study,
    );
    expect(results.videos.map((video) => video.id), ['study000031']);
  });

  test(
    'DLCD search falls back to the syllabus topics after an empty result',
    () async {
      final searched = <String>[];
      final service = _service(
        [
          _video(
            'study000041',
            'Register Transfer Language',
            description: 'A lecture with worked examples and diagrams.',
          ),
        ],
        onSearch: (query) {
          searched.add(query);
          return searched.length > 1;
        },
      );
      final results = await service.search(
        'dlcd unit 3 ipu',
        FocusVideoScope.study,
      );
      expect(searched, [
        'dlcd unit 3 ipu',
        contains('register transfer language'),
      ]);
      expect(results.videos.first.id, 'study000041');
    },
  );

  test('Study follows the next page token and filters Shorts', () async {
    final requests = <String?>[];
    final service = FocusVideoSearch(
      apiKey: 'test',
      client: MockClient((request) async {
        final params = request.url.queryParameters;
        if (request.url.path.endsWith('/search')) {
          expect(params['safeSearch'], 'strict');
          expect(params['videoEmbeddable'], 'true');
          final token = params['pageToken'];
          requests.add(token);
          return http.Response(
            jsonEncode({
              if (token == null) 'nextPageToken': 'second',
              'items': [
                {
                  'id': {
                    'videoId': token == null ? 'study000051' : 'study000052',
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'items': [
              _video(
                params['id']!,
                'DLCD Unit III',
                duration: params['id'] == 'study000051' ? 'PT10M' : 'PT50S',
              ),
            ],
          }),
          200,
        );
      }),
    );
    final first = await service.search(
      'dlcd unit 3 ipu',
      FocusVideoScope.study,
    );
    expect(first.videos.first.id, 'study000051');
    expect(first.nextPageToken, 'second');
    final next = await service.search(
      first.query,
      FocusVideoScope.study,
      pageToken: first.nextPageToken,
    );
    expect(next.videos, isEmpty);
    expect(next.nextPageToken, isNull);
    expect(requests, [null, 'second']);
  });
}

class _FeedNavigationObserver extends NavigatorObserver {
  Route<dynamic>? last;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    last = route;
  }
}

FocusVideoSearch _service(
  List<Map<String, Object>> items, {
  bool Function(String)? onSearch,
}) => FocusVideoSearch(
  apiKey: 'test-api-key',
  client: MockClient((request) async {
    expect(request.headers['x-goog-api-key'], 'test-api-key');
    final query = request.url.queryParameters['q'];
    final data = request.url.path.endsWith('/search')
        ? (onSearch != null && !onSearch(query!))
              ? []
              : [
                  for (final item in items)
                    {
                      'id': {'videoId': item['id']},
                    },
                ]
        : items;
    return http.Response.bytes(
      utf8.encode(jsonEncode({'items': data})),
      200,
      headers: {'content-type': 'application/json'},
    );
  }),
);

Map<String, Object> _video(
  String id,
  String title, {
  String duration = 'PT8M',
  String channelId = 'unlisted-channel',
  String description = '',
  List<String> tags = const [],
  bool embeddable = true,
  String category = '27',
}) => {
  'id': id,
  'snippet': {
    'title': title,
    'channelTitle': 'TED',
    'channelId': channelId,
    'categoryId': category,
    'liveBroadcastContent': 'none',
    'description': description,
    'tags': tags,
  },
  'contentDetails': {'duration': duration},
  'status': {'embeddable': embeddable, 'privacyStatus': 'public'},
};
