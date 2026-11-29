import 'package:FocusFlow/services/auth/auth_service.dart';
import 'package:FocusFlow/services/database/database_service.dart';
import 'package:FocusFlow/services/database/database_task.dart';
import 'package:FocusFlow/services/localization_service.dart';
import 'package:FocusFlow/services/weekly_stats_service.dart';
import 'package:FocusFlow/views/app_shell.dart';
import 'package:FocusFlow/views/widgets/focusflow_wordmark.dart';
import 'package:flutter/material.dart';

class NotesView extends StatefulWidget {
  const NotesView({super.key, this.showAppBar = true});

  final bool showAppBar;

  @override
  State<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<NotesView> {
  late final Stream<Map<String, dynamic>> _profile;
  late final Stream<List<DatabaseTask>> _tasks;
  Future<List<DayStats>>? _week;
  int? _weekSessionCount;

  @override
  void initState() {
    super.initState();
    final uid = AuthService.firebase().currentUser?.id;
    if (uid == null) {
      _profile = const Stream.empty();
      _tasks = const Stream.empty();
    } else {
      final database = DatabaseService.firebase();
      _profile = database.userStatsStream(ownerUserId: uid);
      _tasks = database.tasksStream(ownerUserId: uid);
    }
  }

  void _open(AppDestination destination) {
    context.findAncestorStateOfType<AppShellState>()?.openDestination(
      destination,
    );
  }

  String _greeting(DateTime now, String name) {
    final greeting = switch (now.hour) {
      < 12 => 'Good morning',
      < 17 => 'Good afternoon',
      _ => 'Good evening',
    };
    return name.isEmpty ? greeting : '$greeting, $name';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>>(
      stream: _profile,
      builder: (context, snapshot) {
        final stats = snapshot.data ?? const <String, dynamic>{};
        final name = (stats['name'] as String? ?? '').trim();
        final firstName = name.split(RegExp(r'\s+')).first;
        final sessions = (stats['totalSessions'] as num?)?.toInt() ?? 0;
        if (_weekSessionCount != sessions) {
          _weekSessionCount = sessions;
          _week = WeeklyStatsService.fetchCurrentWeek();
        }
        final now = DateTime.now();

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: !widget.showAppBar
              ? null
              : AppBar(
                  titleSpacing: 20,
                  surfaceTintColor: Colors.transparent,
                  scrolledUnderElevation: 0,
                  title: const FocusFlowWordmark(compact: true),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: IconButton(
                        tooltip: LocalizationService.t('profile'),
                        onPressed: () => _open(AppDestination.profile),
                        icon: CircleAvatar(
                          radius: 15,
                          backgroundColor: FF.accentSoft,
                          foregroundColor: FF.action,
                          child: name.isEmpty
                              ? const Icon(
                                  Icons.person_outline_rounded,
                                  size: 19,
                                )
                              : Text(
                                  firstName.characters.first.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
          body: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              widget.showAppBar ? 18 : 32,
              20,
              MediaQuery.paddingOf(context).bottom + 20,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showColumns =
                    !widget.showAppBar && constraints.maxWidth >= 800;
                final tasks = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _heading('Tasks')),
                        TextButton(
                          onPressed: () => _open(AppDestination.tasks),
                          style: TextButton.styleFrom(
                            foregroundColor: FF.action,
                          ),
                          child: const Text('All tasks'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _buildTasks(),
                  ],
                );
                final focusStats = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _heading('Focus this week'),
                    const SizedBox(height: 12),
                    _buildWeek(now),
                    const SizedBox(height: 25),
                    _heading('All-time focus'),
                    const SizedBox(height: 12),
                    _buildTotals(stats, sessions),
                  ],
                );
                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: showColumns ? 1040 : 620,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(now),
                          style: TextStyle(
                            color: FF.textSec,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Semantics(
                          header: true,
                          child: Text(
                            _greeting(now, firstName),
                            style: FF.display(36),
                          ),
                        ),
                        const SizedBox(height: 22),
                        _FocusShortcut(
                          onTap: () => _open(AppDestination.focus),
                        ),
                        const SizedBox(height: 20),
                        if (showColumns)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: tasks),
                              const SizedBox(width: 24),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 11),
                                  child: focusStats,
                                ),
                              ),
                            ],
                          )
                        else ...[
                          tasks,
                          const SizedBox(height: 27),
                          focusStats,
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _heading(String label) {
    return Semantics(
      header: true,
      child: Text(
        label,
        style: TextStyle(
          color: FF.textPri,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
    );
  }

  Widget _buildTasks() {
    return StreamBuilder<List<DatabaseTask>>(
      stream: _tasks,
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <DatabaseTask>[];
        final tasks = [
          ...all.where((task) => !task.completed),
          ...all.where((task) => task.completed),
        ].take(4).toList();

        return _DashboardPanel(
          child: tasks.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  child: Text(
                    snapshot.hasError
                        ? 'Couldn’t load tasks.'
                        : snapshot.connectionState == ConnectionState.waiting
                        ? 'Loading tasks…'
                        : 'No tasks yet.',
                    style: TextStyle(color: FF.textSec, fontSize: 14),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < tasks.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 48,
                          endIndent: 16,
                          color: FF.divider,
                        ),
                      _TaskSummary(task: tasks[i]),
                    ],
                  ],
                ),
        );
      },
    );
  }

  Widget _buildWeek(DateTime now) {
    return FutureBuilder<List<DayStats>>(
      future: _week,
      builder: (context, snapshot) {
        final days =
            snapshot.data ??
            List.generate(
              7,
              (i) => DayStats(
                label: const [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun',
                ][i],
                minutes: 0,
                isToday: i == now.weekday - 1,
              ),
            );
        final maxMinutes = days
            .map((day) => day.minutes)
            .fold(1, (max, minutes) => minutes > max ? minutes : max);
        final total = days.fold(0, (sum, day) => sum + day.minutes);

        return _DashboardPanel(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  snapshot.hasError ? 'Couldn’t load focus time' : '$total min',
                  style: TextStyle(
                    color: FF.textPri,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final day in days)
                      Expanded(
                        child: Semantics(
                          label: '${day.label}, ${day.minutes} minutes',
                          excludeSemantics: true,
                          child: Column(
                            children: [
                              Container(
                                width: 15,
                                height: 4 + day.minutes / maxMinutes * 48,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: day.isToday
                                      ? FF.accent
                                      : day.minutes == 0
                                      ? FF.divider
                                      : FF.accentSoft,
                                ),
                              ),
                              const SizedBox(height: 7),
                              Text(
                                day.label.substring(0, 1),
                                style: TextStyle(
                                  color: day.isToday ? FF.action : FF.textSec,
                                  fontSize: 12,
                                  fontWeight: day.isToday
                                      ? FontWeight.w700
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTotals(Map<String, dynamic> stats, int sessions) {
    final focusHours = (stats['focusHours'] as num?)?.toInt() ?? 0;
    final streak = (stats['streak'] as num?)?.toInt() ?? 0;
    final metrics = [
      (value: '$focusHours h', label: 'Focus time'),
      (value: '$sessions', label: 'Sessions'),
      (value: '$streak d', label: 'Streak'),
    ];

    return _DashboardPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final metric in metrics)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      metric.value,
                      style: TextStyle(
                        color: FF.textPri,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      metric.label,
                      style: TextStyle(color: FF.textSec, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FocusShortcut extends StatelessWidget {
  const _FocusShortcut({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      tint: FF.accentSoft,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: FF.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      Icons.timer_outlined,
                      color: FF.action,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start a focus session',
                        style: TextStyle(
                          color: FF.textPri,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Pomodoro and break timers',
                        style: TextStyle(color: FF.textSec, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, color: FF.action, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: FF.panel(context, radius: 17),
      child: child,
    );
  }
}

class _TaskSummary extends StatelessWidget {
  const _TaskSummary({required this.task});

  final DatabaseTask task;

  static final _prefix = RegExp(r'^\[(.*?)\]\[(.*?)\]\s*');

  @override
  Widget build(BuildContext context) {
    final metadata = task.isTrackable ? null : _prefix.firstMatch(task.title);
    final title = metadata == null
        ? task.title
        : task.title.substring(metadata.end);
    final details = [
      if (task.isTrackable) task.platform!,
      if (metadata != null) ...[metadata.group(1)!, metadata.group(2)!],
      if (task.isPOTD) 'POTD',
      if (task.verified) 'Verified',
    ].where((part) => part.isNotEmpty).join(' · ');
    final complete = task.completed || task.verified;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      child: Row(
        children: [
          Icon(
            complete
                ? Icons.check_circle_outline_rounded
                : Icons.circle_outlined,
            size: 19,
            color: complete ? FF.action : FF.textSec,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: complete ? FF.textSec : FF.textPri,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    decoration: complete ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    details,
                    style: TextStyle(color: FF.textSec, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
