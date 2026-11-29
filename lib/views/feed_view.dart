import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:FocusFlow/services/platform/focus_videos.dart';
import 'package:FocusFlow/views/widgets/glass_segmented_control.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/views/video_player_view.dart';
import 'package:url_launcher/url_launcher.dart';

class FeedView extends StatefulWidget {
  const FeedView({super.key, this.active = true});

  final bool active;

  @override
  State<FeedView> createState() => _FeedViewState();
}

class _FeedViewState extends State<FeedView> {
  bool _hasOpened = false;
  final _search = FocusVideoSearch();
  final _searchInput = TextEditingController();
  FocusVideoScope _scope = FocusVideoScope.study;
  late List<FocusVideo> _results = _search.curated(_scope);
  bool _searching = false;
  bool _searchUnavailable = false;
  bool _loadingMore = false;
  bool _pageFailed = false;
  String? _nextPageToken;
  String _pageQuery = '';
  String _submittedQuery = '';
  int _searchRevision = 0;

  @override
  void initState() {
    super.initState();
    _hasOpened = widget.active;
  }

  @override
  void didUpdateWidget(covariant FeedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active) _hasOpened = true;
  }

  @override
  void dispose() {
    _searchInput.dispose();
    _search.close();
    super.dispose();
  }

  Future<void> _showVideos(FocusVideoScope scope, String input) async {
    final query = input.trim();
    final revision = ++_searchRevision;
    final fetch = query.isNotEmpty && _search.liveSearchAvailable;
    setState(() {
      _scope = scope;
      _submittedQuery = query;
      _results = _search.curated(scope, query);
      _searchUnavailable = false;
      _searching = fetch;
      _nextPageToken = null;
      _loadingMore = false;
      _pageFailed = false;
    });
    if (!fetch) return;
    try {
      final result = await _search.search(query, scope);
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _results = result.videos;
        _nextPageToken = result.nextPageToken;
        _pageQuery = result.query;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _searchUnavailable = true;
        _searching = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final token = _nextPageToken;
    if (token == null || _loadingMore) return;
    final revision = _searchRevision;
    setState(() {
      _loadingMore = true;
      _pageFailed = false;
    });
    try {
      final page = await _search.search(_pageQuery, _scope, pageToken: token);
      if (!mounted || revision != _searchRevision) return;
      final seen = _results.map((video) => video.id).toSet();
      setState(() {
        _results = [
          ..._results,
          ...page.videos.where((video) => seen.add(video.id)),
        ];
        _nextPageToken = page.nextPageToken == token
            ? null
            : page.nextPageToken;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _pageFailed = true;
        _loadingMore = false;
      });
    }
  }

  void _submitSearch() {
    FocusScope.of(context).unfocus();
    final query = _searchInput.text;
    _showVideos(
      FocusVideoSearch.isMotivationQuery(query)
          ? FocusVideoScope.motivation
          : _scope,
      query,
    );
  }

  Widget _searchControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassSegmentedControl(
            segments: const [GlassSegment('Study'), GlassSegment('Motivation')],
            selectedIndex: _scope.index,
            onSelected: (index) {
              final scope = FocusVideoScope.values[index];
              if (scope != _scope) _showVideos(scope, _submittedQuery);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchInput,
            maxLength: 120,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _submitSearch(),
            decoration: InputDecoration(
              hintText: _scope == FocusVideoScope.study
                  ? 'Search a study topic'
                  : 'Search motivation',
              counterText: '',
              filled: true,
              fillColor: FF.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              suffixIcon: IconButton(
                tooltip: 'Search videos',
                onPressed: _submitSearch,
                icon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          if (_submittedQuery.isNotEmpty &&
              (!_search.liveSearchAvailable || _searchUnavailable))
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 2),
              child: Text(
                _searchUnavailable
                    ? 'Couldn’t reach YouTube. Searching the curated library.'
                    : 'This build searches the curated library only.',
                style: TextStyle(color: FF.textSec, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _searchStatus() {
    final message = _searching
        ? 'Searching videos…'
        : _loadingMore
        ? 'Looking for more lessons…'
        : _nextPageToken != null
        ? 'No matching lessons on this page.'
        : _scope == FocusVideoScope.study
        ? 'No matching lessons. Try the full course name or a topic from the syllabus.'
        : 'No matching videos from the approved channels.';
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: FF.textSec),
        ),
      ),
    );
  }

  Future<void> _openVideo(FocusVideo video) async {
    FocusScope.of(context).unfocus();
    if (kIsWeb) {
      final opened = await launchUrl(
        Uri.https('www.youtube.com', '/watch', {'v': video.id}),
        webOnlyWindowName: '_blank',
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this video.')),
        );
      }
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            VideoPlayerView(videoId: video.id, title: video.title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasOpened) return const SizedBox.shrink();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            floating: true,
            snap: true,
            elevation: 0,
            title: Row(
              children: [
                Icon(Icons.video_library_rounded, color: FF.warning, size: 22),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Study Videos',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: FF.display(22),
                  ),
                ),
              ],
            ),
          ),
          SliverToBoxAdapter(child: _searchControls()),
          if (_searching || _results.isEmpty)
            SliverToBoxAdapter(child: _searchStatus()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, i) => _VideoCard(
                  video: _results[i],
                  onTap: () => _openVideo(_results[i]),
                ),
                childCount: _results.length,
              ),
            ),
          ),
          if (_nextPageToken != null)
            SliverToBoxAdapter(
              child: Center(
                child: TextButton(
                  onPressed: _loadingMore ? null : _loadMore,
                  child: Text(
                    _loadingMore
                        ? 'Loading more…'
                        : _pageFailed
                        ? 'Retry loading more'
                        : 'Load more videos',
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

// ── Video card widget ─────────────────────────────────────────────────────────

class _VideoCard extends StatelessWidget {
  final FocusVideo video;
  final VoidCallback onTap;
  const _VideoCard({required this.video, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final motivation = video.scope == FocusVideoScope.motivation;
    final tagColor = motivation ? FF.purple : FF.accent;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: FF.panel(context, radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Thumbnail
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    child: Image.network(
                      video.thumbnailUrl,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        decoration: BoxDecoration(
                          color: FF.surface,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.play_circle_outline_rounded,
                              color: FF.textSec,
                              size: 52,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              video.channel,
                              style: TextStyle(color: FF.textSec, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Play button overlay
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withOpacity(0.5),
                        ],
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.play_circle_filled_rounded,
                        semanticLabel: 'Play video',
                        color: Colors.white,
                        size: 56,
                        shadows: [
                          Shadow(color: Colors.black54, blurRadius: 12),
                        ],
                      ),
                    ),
                  ),
                ),
                // YouTube badge
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF0000),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.keyboard_arrow_left_rounded,
                          color: FF.accent,
                          size: 16,
                        ),
                        SizedBox(width: 2),
                        Text(
                          'YouTube',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            // Info section
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Person avatar circle
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [tagColor.withOpacity(0.7), tagColor],
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            video.channel.characters.first,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              video.channel,
                              style: TextStyle(
                                color: FF.textSec,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              video.title,
                              style: TextStyle(
                                color: FF.textPri,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                height: 1.3,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      // Tag chip
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tagColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: tagColor.withOpacity(0.3)),
                        ),
                        child: Text(
                          motivation ? 'Motivation' : 'Study',
                          style: TextStyle(
                            color: tagColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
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
  }
}
