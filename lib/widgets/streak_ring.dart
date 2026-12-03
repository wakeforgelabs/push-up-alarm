import 'package:flutter/material.dart';

/// Streak ring: a real progress ring, not an emoji flame.
/// [value] is 0..1 (progress toward the weekly goal of 7 days),
/// [label] is the big number in the middle, [caption] sits under it.
class StreakRing extends StatelessWidget {
  final int streak;
  final int best;

  const StreakRing({super.key, required this.streak, required this.best});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Progress toward a 7-day week. A 0-day streak shows an empty ring —
    // honest, not a fake "almost there".
    final progress = (streak.clamp(0, 7)) / 7.0;
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 112,
            height: 112,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 8,
              backgroundColor: scheme.outline,
              valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
              strokeCap: StrokeCap.round,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.local_fire_department,
                  color: scheme.primary, size: 22),
              Text(
                '$streak',
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              Text(
                'day${streak == 1 ? '' : 's'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
