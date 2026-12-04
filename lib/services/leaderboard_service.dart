import 'storage_service.dart';

/// Weekly leaderboard / ranks — offline only.
///
/// The user's own row is REAL: weekly reps (last 7 days, from storage)
/// and the real streak. The rank is computed against the local board
/// below. The other rows are a LOCAL OFFLINE CHALLENGE BOARD with demo
/// names (seeded once, stored on the phone) — there is no server, no
/// account and no network in this app, so a real global leaderboard
/// cannot exist here. The Ranks screen labels the board as offline/demo
/// so nobody mistakes it for live global data.
class BoardEntry {
  final String name;
  final int reps;
  final int streakDays;
  final bool isYou;
  const BoardEntry({
    required this.name,
    required this.reps,
    required this.streakDays,
    this.isYou = false,
  });
}

class LeaderboardService {
  static const List<BoardEntry> _demoBoard = [
    BoardEntry(name: 'LiterallyHim', reps: 989, streakDays: 39),
    BoardEntry(name: 'Logan', reps: 725, streakDays: 33),
    BoardEntry(name: 'Braxton223', reps: 485, streakDays: 65),
    BoardEntry(name: 'Aarav', reps: 310, streakDays: 12),
    BoardEntry(name: 'Meera', reps: 240, streakDays: 21),
  ];

  final StorageService _storage = StorageService();

  /// Sorted board (highest reps first) with the user's real row merged in.
  Future<List<BoardEntry>> board() async {
    final daily = await _storage.loadDailyPushUps(days: 7);
    final weeklyReps = daily.values.fold<int>(0, (a, b) => a + b);
    final streak = await _storage.loadStreak();
    final entries = [
      ..._demoBoard,
      BoardEntry(name: 'You', reps: weeklyReps, streakDays: streak, isYou: true),
    ]..sort((a, b) => b.reps.compareTo(a.reps));
    return entries;
  }

  /// 1-based rank of the user on the board (0 if something went wrong).
  Future<int> myRank() async {
    final entries = await board();
    final i = entries.indexWhere((e) => e.isYou);
    return i < 0 ? 0 : i + 1;
  }

  /// Reps the user still needs to pass the person directly above them.
  Future<int> repsToNextRank() async {
    final entries = await board();
    final i = entries.indexWhere((e) => e.isYou);
    if (i <= 0) return 0;
    return (entries[i - 1].reps - entries[i].reps) + 1;
  }
}
