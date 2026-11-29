import 'dart:convert';

import 'package:FocusFlow/services/platform/study_video_classifier.dart';
import 'package:FocusFlow/services/web/web_api.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum FocusVideoScope { study, motivation }

class FocusVideo {
  const FocusVideo(
    this.id,
    this.title,
    this.channel,
    this.scope, {
    this.topics = '',
  });

  final String id;
  final String title;
  final String channel;
  final FocusVideoScope scope;
  final String topics;

  String get thumbnailUrl => 'https://img.youtube.com/vi/$id/mqdefault.jpg';
}

typedef FocusVideoPage = ({
  List<FocusVideo> videos,
  String query,
  String? nextPageToken,
});

class FocusVideoSearch {
  FocusVideoSearch({
    http.Client? client,
    String apiKey = kIsWeb
        ? ''
        : const String.fromEnvironment('YOUTUBE_API_KEY'),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _apiKey = apiKey.trim();

  final http.Client _client;
  final bool _ownsClient;
  final String _apiKey;
  final _cache = <(FocusVideoScope, String), (DateTime, FocusVideoPage)>{};

  bool get liveSearchAvailable => kIsWeb || _apiKey.isNotEmpty;

  static const _motivationChannels = {
    'UCAuUUnT6oDeKwE6v1NGQxug', // TED
    'UCsT0YIqwnpJCM-mx7-gSA4Q', // TEDx Talks
    'UCoOae5nYA7VqaXzerajD0lg', // Ali Abdaal
  };

  static const _library = [
    FocusVideo(
      'WUvTyaaNkzM',
      'The essence of calculus',
      '3Blue1Brown',
      FocusVideoScope.study,
      topics: 'math maths mathematics derivatives integrals limits',
    ),
    FocusVideo(
      'fNk_zzaMoSs',
      'Vectors · Essence of linear algebra',
      '3Blue1Brown',
      FocusVideoScope.study,
      topics: 'math maths mathematics vector spaces matrices',
    ),
    FocusVideo(
      'rfscVS0vtbw',
      'Learn Python · Full course for beginners',
      'freeCodeCamp.org',
      FocusVideoScope.study,
      topics: 'coding programming computer science software',
    ),
    FocusVideo(
      'B_ketdzJtY8',
      'Organic chemistry · Basic introduction',
      'The Organic Chemistry Tutor',
      FocusVideoScope.study,
      topics: 'science organic compounds structures nomenclature',
    ),
    FocusVideo(
      'g550H4e5FCY',
      'Newton’s laws of motion',
      'The Organic Chemistry Tutor',
      FocusVideoScope.study,
      topics:
          'physics science mechanics force forces inertia acceleration newton first second third laws motion',
    ),
    FocusVideo(
      'Yocja_N5s1I',
      'The agricultural revolution',
      'CrashCourse',
      FocusVideoScope.study,
      topics: 'world history agriculture early civilizations farming neolithic',
    ),
    FocusVideo(
      'ukLnPbIffxE',
      'How to study for exams · Evidence-based revision',
      'Ali Abdaal',
      FocusVideoScope.study,
      topics: 'study habits learning active recall spaced repetition exam prep',
    ),
    FocusVideo(
      'YsJnbTNRbTg',
      'Register Transfer Language and Micro-operations',
      'T V Nagaraju Technical',
      FocusVideoScope.study,
      topics:
          'mait ipu ggsipu dlcd unit 3 digital logic and computer design basic computer organization rtl',
    ),
    FocusVideo(
      'rOw9Q7PCtHg',
      'Instruction Cycle · Fetch, Decode, Execute',
      'Shanu Kuttan CSE Classes',
      FocusVideoScope.study,
      topics:
          'mait ipu ggsipu dlcd unit 3 digital logic and computer design basic computer organization hindi',
    ),
    FocusVideo(
      'arj7oStGLkU',
      'Inside the mind of a master procrastinator',
      'TED · Tim Urban',
      FocusVideoScope.motivation,
      topics: 'procrastination habits discipline motivation focus study timing',
    ),
    FocusVideo(
      '_X0mgOOSpLU',
      'The power of believing that you can improve',
      'TED · Carol Dweck',
      FocusVideoScope.motivation,
      topics: 'growth mindset motivation learning confidence study',
    ),
    FocusVideo(
      'qp0HIF3SfI4',
      'How great leaders inspire action',
      'TED · Simon Sinek',
      FocusVideoScope.motivation,
      topics: 'purpose motivation leadership inspiration goals',
    ),
  ];

  static final _tokens = RegExp(r'[\p{L}\p{M}\p{N}]+', unicode: true);
  static const _stopWords = {
    'a',
    'an',
    'and',
    'about',
    'basics',
    'beginner',
    'beginners',
    'best',
    'class',
    'course',
    'explain',
    'explained',
    'for',
    'from',
    'how',
    'in',
    'intro',
    'introduction',
    'is',
    'learn',
    'lesson',
    'of',
    'on',
    'the',
    'to',
    'tutorial',
    'video',
    'videos',
    'what',
    'with',
  };
  static final _motivationSignal = RegExp(
    r'\b(motivat\w*|discipline|procrastinat\w*|productivity|focus|mindset|confidence|resilien\w*|inspir\w*|habits?|goals?|self.improvement|improve|perseverance|determination)\b',
    caseSensitive: false,
  );
  static final _offTopic = RegExp(
    r'\b(shorts|pranks?|memes?|gameplay|vlogs?|official trailer|music video|reaction video|celebrity gossip|movie recap|sports highlights)\b',
    caseSensitive: false,
  );
  static final _shortMarker = RegExp(
    r'#shorts?\b|youtube\.com/shorts/',
    caseSensitive: false,
  );
  static final _shortTitle = RegExp(r'\bshorts\b', caseSensitive: false);
  static final _shortTag = RegExp(r'^#?shorts?$', caseSensitive: false);
  static final _id = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static final _duration = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$');
  static final _unit = RegExp(r'\b(unit|chapter|module)[\s–-]*(\d+|[ivx]+)\b');
  static const _ipuNames = {'ipu', 'ggsipu', 'mait'};
  static final _dlcdUnitThreeTopics = RegExp(
    r'\b(computer organi[sz]ation|register transfer|instruction cycle|micro[- ]?operations?|addressing modes?|control unit|microprogrammed control)\b',
    caseSensitive: false,
  );
  static const _romanUnits = {
    'i': '1',
    'ii': '2',
    'iii': '3',
    'iv': '4',
    'v': '5',
    'vi': '6',
    'vii': '7',
    'viii': '8',
    'ix': '9',
    'x': '10',
  };

  List<FocusVideo> curated(FocusVideoScope scope, [String query = '']) =>
      _library
          .where(
            (video) =>
                video.scope == scope &&
                !_hasDifferentUnit(query, video.topics) &&
                ((scope == FocusVideoScope.motivation &&
                        isMotivationQuery(query)) ||
                    _matches(
                      query,
                      video.title,
                      '${video.channel} ${video.topics}',
                      requireTitleMatch: false,
                    )),
          )
          .toList();

  static bool isMotivationQuery(String query) => RegExp(
    r'^(study\s+)?motivat(?:ion|ional)(?:\s+(?:videos?|speeches?|talks?|for study|for students?))?$',
    caseSensitive: false,
  ).hasMatch(query.trim());

  Future<FocusVideoPage> search(
    String query,
    FocusVideoScope scope, {
    String? pageToken,
  }) async {
    query = query.trim();
    final local = pageToken == null ? curated(scope, query) : <FocusVideo>[];
    if (!liveSearchAvailable || query.isEmpty) {
      return (videos: local, query: query, nextPageToken: null);
    }
    if (pageToken != null) {
      return _searchYouTube(query, scope, pageToken: pageToken);
    }
    final cacheKey = (
      scope,
      query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '),
    );
    final cached = _cache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 10)) {
      return cached.$2;
    }

    var remote = await _searchYouTube(query.trim(), scope);
    final expanded = scope == FocusVideoScope.study
        ? _expandStudyQuery(query)
        : null;
    if (remote.videos.isEmpty && expanded != null) {
      final alternative = await _searchYouTube(expanded, scope);
      if (alternative.videos.isNotEmpty || remote.nextPageToken == null) {
        remote = alternative;
      }
    }
    final seen = <String>{};
    final results = [
      ...remote.videos,
      ...local,
    ].where((video) => seen.add(video.id)).toList(growable: false);
    if (_cache.length >= 24) _cache.remove(_cache.keys.first);
    final page = (
      videos: results,
      query: remote.query,
      nextPageToken: remote.nextPageToken,
    );
    _cache[cacheKey] = (DateTime.now(), page);
    return page;
  }

  Future<FocusVideoPage> _searchYouTube(
    String query,
    FocusVideoScope scope, {
    String? pageToken,
  }) async {
    final matches = await _request('search', {
      'part': 'snippet',
      'type': 'video',
      'q': scope == FocusVideoScope.motivation
          ? '${query.trim()} motivation'
          : query.trim(),
      'videoEmbeddable': 'true',
      'safeSearch': 'strict',
      if (pageToken != null) 'pageToken': pageToken,
      'maxResults': scope == FocusVideoScope.study ? '50' : '25',
      'fields': 'nextPageToken,items(id/videoId)',
    });
    final ids = matches.items
        .map((item) => item['id'])
        .whereType<Map>()
        .map((item) => item['videoId'])
        .whereType<String>()
        .where(_id.hasMatch)
        .toSet();

    final remote = <(FocusVideo, double, int)>[];
    if (ids.isNotEmpty) {
      final videos = await _request('videos', {
        'part': 'snippet,contentDetails,status',
        'id': ids.join(','),
        'fields':
            'items(id,snippet(title,description,tags,categoryId,channelId,channelTitle,liveBroadcastContent),contentDetails(duration),status(embeddable,privacyStatus))',
      });
      for (final (index, item) in videos.items.indexed) {
        if (!ids.contains(item['id'])) continue;
        final result = _qualifiedVideo(item, query, scope);
        if (result != null) remote.add((result.$1, result.$2, index));
      }
    }
    if (scope == FocusVideoScope.study) {
      remote.sort((a, b) {
        final byScore = b.$2.compareTo(a.$2);
        return byScore != 0 ? byScore : a.$3.compareTo(b.$3);
      });
    }
    return (
      videos: remote.map((result) => result.$1).toList(growable: false),
      query: query,
      nextPageToken: scope == FocusVideoScope.study
          ? matches.nextPageToken
          : null,
    );
  }

  // IPU's affiliated B.Tech. DLCD syllabus calls Unit III Basic Computer
  // Organization. Search for the unit's concepts when the course label is rare.
  static bool _isIpuDlcdUnitThree(String query) {
    final words = _words(query);
    return words.contains('dlcd') &&
        words.intersection(_ipuNames).isNotEmpty &&
        _unitLabel(query) == 'unit 3';
  }

  static String? _expandStudyQuery(String query) => _isIpuDlcdUnitThree(query)
      ? 'basic computer organization register transfer language instruction cycle lecture'
      : null;

  Future<({List<Map<String, dynamic>> items, String? nextPageToken})> _request(
    String endpoint,
    Map<String, String> query,
  ) async {
    final Uri url;
    final Map<String, String> headers;
    if (kIsWeb) {
      final token = await webApiToken();
      if (token == null || token.isEmpty)
        throw const FocusVideoSearchException();
      url = webApiUri('youtube', {
        'resource': endpoint,
        for (final name in ['q', 'pageToken', 'maxResults', 'id'])
          if (query.containsKey(name)) name: query[name]!,
      });
      headers = {'Authorization': 'Bearer $token'};
    } else {
      url = Uri.https('www.googleapis.com', '/youtube/v3/$endpoint', query);
      headers = {'x-goog-api-key': _apiKey};
    }
    final response = await _client
        .get(url, headers: headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw const FocusVideoSearchException();
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map || decoded['items'] is! List)
      throw const FocusVideoSearchException();
    final token = decoded['nextPageToken'];
    return (
      items: (decoded['items'] as List)
          .whereType<Map<String, dynamic>>()
          .toList(),
      nextPageToken: token is String && token.isNotEmpty ? token : null,
    );
  }

  (FocusVideo, double)? _qualifiedVideo(
    Map<String, dynamic> item,
    String query,
    FocusVideoScope scope,
  ) {
    final snippet = item['snippet'];
    final details = item['contentDetails'];
    final status = item['status'];
    if (snippet is! Map ||
        details is! Map ||
        status is! Map ||
        status['privacyStatus'] != 'public' ||
        status['embeddable'] != true ||
        snippet['liveBroadcastContent'] != 'none' ||
        _seconds(details['duration']) <= 180) {
      return null;
    }
    final title = snippet['title'];
    final channel = snippet['channelTitle'];
    final rawDescription = snippet['description'];
    final description = rawDescription is String ? rawDescription : '';
    final rawTags = snippet['tags'];
    final tags = rawTags is List
        ? rawTags.whereType<String>()
        : const <String>[];
    final metadata = '${tags.join(' ')} $description';
    if (title is! String ||
        title.trim().isEmpty ||
        channel is! String ||
        channel.trim().isEmpty) {
      return null;
    }

    if (_shortTitle.hasMatch(title) ||
        _shortMarker.hasMatch(title) ||
        tags.any((tag) => _shortTag.hasMatch(tag.trim()))) {
      return null;
    }

    final video = FocusVideo(item['id'] as String, title, channel, scope);
    if (scope == FocusVideoScope.motivation) {
      if (_shortMarker.hasMatch(description) ||
          !_motivationChannels.contains(snippet['channelId']) ||
          _offTopic.hasMatch(title) ||
          !_motivationSignal.hasMatch(title)) {
        return null;
      }
      if (!isMotivationQuery(query) && !_matches(query, title, metadata)) {
        return null;
      }
      return (video, 0);
    }

    if (_hasDifferentUnit(query, title)) return null;
    final normalized = _normalizeUnits(query);
    final unit = _unit.firstMatch(normalized);
    final unitLabel = unit?[0];
    final titleUnit = unit == null ? null : _unitLabel(title);
    final coversSyllabusTopic =
        _isIpuDlcdUnitThree(query) && _dlcdUnitThreeTopics.hasMatch(title);
    if (titleUnit == null &&
        _isIpuDlcdUnitThree(query) &&
        !coversSyllabusTopic) {
      return null;
    }
    final topic = _queryTerms(query);
    final subject = unitLabel == null
        ? topic
        : topic.difference({...unitLabel.split(' '), ..._ipuNames});
    final relevantTerms = subject.isEmpty ? topic : subject;
    final heading = _words(title);
    final matched = heading
        .union(_words(metadata))
        .intersection(relevantTerms)
        .length;
    if (matched == 0 && !coversSyllabusTopic) return null;
    final teachingScore = StudyVideoClassifier.shared.score(
      title: title,
      description: description,
      tags: tags,
      educationCategory: snippet['categoryId'] == '27',
    );
    // Some syllabus videos list just the subject and unit in the title.
    final prefix = unit == null
        ? const <String>{}
        : _queryTerms(
            normalized.substring(0, unit.start),
          ).difference(_ipuNames);
    final course = prefix.isEmpty ? subject : prefix;
    final sameCourseUnit =
        unitLabel != null &&
        titleUnit == unitLabel &&
        course.isNotEmpty &&
        heading.containsAll(course);
    if (teachingScore < 0.45 && !(sameCourseUnit && teachingScore >= -0.75)) {
      return null;
    }

    final topicalScore =
        (matched + heading.intersection(relevantTerms).length) /
        relevantTerms.length;
    return (
      video,
      teachingScore * 0.25 + topicalScore * 2 + (sameCourseUnit ? 1 : 0),
    );
  }

  static int _seconds(Object? value) {
    if (value is! String) return 0;
    final m = _duration.firstMatch(value);
    if (m == null) return 0;
    int part(int i) => int.tryParse(m[i] ?? '') ?? 0;
    return part(1) * 3600 + part(2) * 60 + part(3);
  }

  static String _normalizeUnits(String value) =>
      value.toLowerCase().replaceAllMapped(
        _unit,
        (match) => '${match[1]} ${_romanUnits[match[2]] ?? match[2]}',
      );

  static String? _unitLabel(String value) =>
      _unit.firstMatch(_normalizeUnits(value))?[0];

  static bool _hasDifferentUnit(String query, String candidate) {
    final requested = _unitLabel(query);
    if (requested == null) return false;
    final advertised = _unitLabel(candidate);
    if (advertised == null || advertised == requested) return false;
    return advertised.split(' ').first == requested.split(' ').first;
  }

  static Set<String> _words(String value) => _tokens
      .allMatches(_normalizeUnits(value))
      .map((match) => match[0]!)
      .toSet();

  static Set<String> _queryTerms(String query) {
    final all = _words(query);
    final meaningful = all.difference(_stopWords);
    return meaningful.isEmpty ? all : meaningful;
  }

  static bool _matches(
    String query,
    String title,
    String metadata, {
    bool requireTitleMatch = true,
  }) {
    final wanted = _queryTerms(query);
    if (wanted.isEmpty) return query.trim().isEmpty;
    final titleWords = _words(title);
    final allWords = titleWords.union(_words(metadata));
    return (!requireTitleMatch || titleWords.intersection(wanted).isNotEmpty) &&
        allWords.intersection(wanted).length * 5 >= wanted.length * 3;
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class FocusVideoSearchException implements Exception {
  const FocusVideoSearchException();
}
