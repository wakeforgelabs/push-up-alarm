import 'package:flutter/material.dart';
import '../services/leaderboard_service.dart';
import '../services/storage_service.dart';

/// Ranks / Leaderboard — UI v2 (approved preview).
///
/// Your weekly rank card: real weekly reps + real streak from storage.
/// Rank is computed against the local offline board. The other rows are
/// a local offline challenge board (demo names) — the screen says so
/// plainly, because this app has no server and no global leaderboard.
class LeaderboardScreen extends StatefulWidget {
  final bool embedded;
  const LeaderboardScreen({super.key, this.embedded = false});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final _service = LeaderboardService();
  final _storage = StorageService();
  List<BoardEntry> _board = [];
  int _rank = 0;
  int _toNext = 0;
  int _weeklyReps = 0;
  int _streak = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final board = await _service.board();
    final rank = await _service.myRank();
    final toNext = await _service.repsToNextRank();
    final weekly = await _storage.loadWeeklyReps();
    final streak = await _storage.loadStreak();
    if (!mounted) return;
    setState(() {
      _board = board;
      _rank = rank;
      _toNext = toNext;
      _weeklyReps = weekly;
      _streak = streak;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final content = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
            16, widget.embedded ? 8 : 16, 16, widget.embedded ? 110 : 24),
        children: [
          Text(
            'Leaderboard Ranks',
            style: theme.textTheme.headlineLarge?.copyWith(fontSize: 28),
          ),
          const SizedBox(height: 4),
          Text(
            'Offline challenge board — demo names. Your row is your real data.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            _rankCard(theme, scheme),
            const SizedBox(height: 24),
            Row(
              children: [
                Text(
                  "This week's top movers",
                  style: theme.textTheme.titleMedium,
                ),
                const Spacer(),
                Text(
                  '#1–#${_board.length} of ${_board.length}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            ..._board.asMap().entries.map((e) => _row(theme, scheme, e.key + 1, e.value)),
            const SizedBox(height: 12),
            Text(
              'Pull to refresh • Updated just now',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Ranks')),
      body: SafeArea(child: content),
    );
  }

  Widget _rankCard(ThemeData theme, ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: const Color(0xFFFF7A00).withOpacity(0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your weekly rank',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFFFFB300), Color(0xFFFF7A00)],
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '#$_rank',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'You',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    Row(
                      children: [
                        const Icon(Icons.local_fire_department,
                            size: 16, color: Color(0xFFFF7A00)),
                        const SizedBox(width: 4),
                        Text(
                          '$_streak day streak',
                          style: const TextStyle(
                            color: Color(0xFFFFB300),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$_weeklyReps',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFFB300),
                    ),
                  ),
                  const Text('reps', style: TextStyle(color: Colors.white54)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _miniStat(theme, 'Rank', '#$_rank'),
              const SizedBox(width: 8),
              _miniStat(theme, 'This week', '$_weeklyReps reps'),
              const SizedBox(width: 8),
              _miniStat(theme, 'Streak', '$_streak days'),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _toNext > 0
                ? 'Holding steady — +$_toNext reps needed to pass #${_rank - 1}. You\'ll rank up!'
                : 'You are at the top — keep it up!',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  Widget _miniStat(ThemeData theme, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(label,
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
            const SizedBox(height: 2),
            Text(value,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _row(
      ThemeData theme, ColorScheme scheme, int position, BoardEntry entry) {
    final isYou = entry.isYou;
    final medalColor = position == 1
        ? const Color(0xFFFFB300)
        : position == 2
            ? const Color(0xFFB0BEC5)
            : position == 3
                ? const Color(0xFFFF7A00)
                : null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isYou
            ? const Color(0xFFFF7A00).withOpacity(0.16)
            : scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: isYou
            ? Border.all(color: const Color(0xFFFF7A00).withOpacity(0.55))
            : Border.all(color: scheme.outline.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: medalColor ?? scheme.surfaceContainerHighest,
            ),
            alignment: Alignment.center,
            child: Text(
              '#$position',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: medalColor != null ? Colors.black : scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                Row(
                  children: [
                    const Icon(Icons.local_fire_department,
                        size: 13, color: Color(0xFFFF7A00)),
                    const SizedBox(width: 3),
                    Text('${entry.streakDays} day streak',
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${entry.reps}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFFFB300),
                ),
              ),
              const Text('reps',
                  style: TextStyle(color: Colors.white54, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}
