import 'package:flutter/material.dart';
import '../services/storage_service.dart';
import '../widgets/streak_ring.dart';

/// Progress (Stats) v4 — cleaner, bigger, real data only.
///
///   * Big streak ring + streak / best / this-week hero.
///   * Weekly bars: taller (160), gradient fill, value on top of
///     every bar, today highlighted, a dashed goal line across the
///     chart at the daily goal.
///   * Totals grid (2x2): total push-ups, alarms completed, best
///     day, average per active day — all from storage, nothing invented.
///   * Daily goal chips (5/10/15/20/30).
///   * Counting toggles moved to Settings (v4) — this screen is
///     progress only.
///   * Tip card updated for FRONT camera counting.
class StatsScreen extends StatefulWidget {
  final bool embedded;
  const StatsScreen({super.key, this.embedded = false});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _storage = StorageService();
  int _streak = 0;
  int _best = 0;
  int _totalPushUps = 0;
  int _totalAlarms = 0;
  int _dailyGoal = 10;
  int _bestDay = 0;
  Map<DateTime, int> _daily = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final streak = await _storage.loadStreak();
    final best = await _storage.loadBestStreak();
    final total = await _storage.loadTotalPushUps();
    final alarms = await _storage.loadTotalAlarmsCompleted();
    final goal = await _storage.loadDailyGoal();
    final bestDay = await _storage.loadBestDayPushUps();
    final daily = await _storage.loadDailyPushUps(days: 7);
    if (!mounted) return;
    setState(() {
      _streak = streak;
      _best = best;
      _totalPushUps = total;
      _totalAlarms = alarms;
      _dailyGoal = goal;
      _bestDay = bestDay;
      _daily = daily;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final weeklyTotal = _daily.values.fold<int>(0, (a, b) => a + b);
    final activeDays = _daily.values.where((v) => v > 0).length;
    final avg = activeDays == 0 ? 0 : (weeklyTotal / activeDays).round();

    final content = ListView(
      padding: EdgeInsets.fromLTRB(
          16, widget.embedded ? 8 : 16, 16, widget.embedded ? 96 : 24),
      children: [
        if (!widget.embedded)
          Text('Progress', style: theme.textTheme.titleLarge),
        if (!widget.embedded) const SizedBox(height: 16),
        _heroCard(context, weeklyTotal),
        const SizedBox(height: 24),
        _sectionTitle(context, 'This week'),
        const SizedBox(height: 12),
        _weeklyBars(context),
        const SizedBox(height: 8),
        Text(
          'Push-ups per day, last 7 days. The dashed line is your daily goal ($_dailyGoal).',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Totals'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.6,
          children: [
            _totalCard(context, Icons.fitness_center, 'Total push-ups',
                '$_totalPushUps'),
            _totalCard(context, Icons.alarm_on, 'Alarms completed',
                '$_totalAlarms'),
            _totalCard(context, Icons.emoji_events_outlined, 'Best day',
                '$_bestDay reps'),
            _totalCard(context, Icons.show_chart, 'Avg / active day',
                '$avg reps'),
          ],
        ),
        const SizedBox(height: 24),
        _sectionTitle(context, 'Daily goal'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [5, 10, 15, 20, 30].map((g) {
            final selected = _dailyGoal == g;
            return ChoiceChip(
              label: Text('$g / day'),
              selected: selected,
              onSelected: (_) async {
                await _storage.setDailyGoal(g);
                await _load();
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        Card(
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Tip: for camera counting, put the phone on the floor '
              'IN FRONT of you, 1.5–2 m away, front camera, full body '
              'in frame, good light. Hold the top position during the '
              '3-2-1 countdown so the app learns your baseline. Only '
              'full reps count — half reps do not. In the dark, use '
              'the tap backup instead.',
            ),
          ),
        ),
      ],
    );

    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: SafeArea(child: content),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
          ),
    );
  }

  Widget _heroCard(BuildContext context, int weeklyTotal) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF86307), Color(0xFFF2500E), Color(0xFFEB3714)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.25),
              shape: BoxShape.circle,
            ),
            child: StreakRing(streak: _streak, best: _best),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_streak day streak',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  _streak == 0
                      ? 'Finish one morning challenge to start.'
                      : _streak >= 7
                          ? 'A full week. Keep it going.'
                          : '${7 - _streak} more day${7 - _streak == 1 ? '' : 's'} to a full week.',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.85),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Best: $_best days  •  This week: $weeklyTotal reps',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalCard(
      BuildContext context, IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: Theme.of(context).colorScheme.outline.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: const Color(0xFFFFB300)),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withOpacity(0.62),
            ),
          ),
        ],
      ),
    );
  }

  Widget _weeklyBars(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _daily.entries.toList();
    if (entries.isEmpty) {
      return const Text('No workouts yet this week.');
    }
    final maxValue = entries
        .map((e) => e.value)
        .fold<int>(_dailyGoal, (a, b) => a > b ? a : b);
    const dayLetters = {1: 'M', 2: 'T', 3: 'W', 4: 'T', 5: 'F', 6: 'S', 7: 'S'};
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);
    // Goal line position (fraction from the top of the 110px bar area).
    final goalFrac = 1 - (_dailyGoal / maxValue);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline.withOpacity(0.5)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 150,
            child: Stack(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: entries.map((e) {
                    final isToday = e.key == todayKey;
                    final height = 10.0 + (e.value / maxValue) * 96.0;
                    final goalMet = e.value >= _dailyGoal && e.value > 0;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${e.value}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: goalMet
                                    ? const Color(0xFFFFB300)
                                    : scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: height,
                              decoration: BoxDecoration(
                                gradient: e.value > 0
                                    ? const LinearGradient(
                                        colors: [
                                          Color(0xFFF86307),
                                          Color(0xFFEB3714)
                                        ],
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                      )
                                    : null,
                                color: e.value > 0
                                    ? null
                                    : scheme.outline.withOpacity(0.4),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6)),
                                border: isToday
                                    ? Border.all(
                                        color: const Color(0xFFFFB300),
                                        width: 1.5)
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              dayLetters[e.key.weekday] ?? '',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isToday
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: isToday
                                    ? const Color(0xFFFFB300)
                                    : scheme.onSurface.withOpacity(0.62),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                // Dashed goal line across the bar area.
                Positioned(
                  left: 0,
                  right: 0,
                  top: goalFrac * 110,
                  child: Row(
                    children: List.generate(
                      24,
                      (_) => Expanded(
                        child: Container(
                          height: 1.5,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          color: const Color(0xFFFFB300).withOpacity(0.7),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 16,
                height: 2,
                color: const Color(0xFFFFB300),
              ),
              const SizedBox(width: 6),
              Text(
                'Daily goal: $_dailyGoal',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurface.withOpacity(0.62),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
