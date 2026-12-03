import 'package:flutter/material.dart';
import '../models/alarm.dart';

/// One alarm row — the list item real clock apps use, not a generic card.
///
/// Layout (left to right, 8pt grid):
///   huge time (32sp, tabular)  |  label + repeat + push-ups (small, grey)
///   … then a real Material Switch on the right.
/// Tapping the row edits the alarm. Swiping deletes it (Dismissible in the
/// parent). The small play button is the "Test now" affordance, always
/// visible — no hidden long-press as the only way to do things.
class AlarmCard extends StatelessWidget {
  final AlarmItem alarm;
  final VoidCallback onTap;
  final VoidCallback onTest;
  final ValueChanged<bool> onToggle;

  const AlarmCard({
    super.key,
    required this.alarm,
    required this.onTap,
    required this.onTest,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final enabled = alarm.enabled;
    final timeColor =
        enabled ? scheme.onSurface : scheme.onSurface.withOpacity(0.38);
    final subColor = enabled
        ? scheme.onSurface.withOpacity(0.62)
        : scheme.onSurface.withOpacity(0.38);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alarm.timeLabel,
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontSize: 32,
                        color: timeColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (alarm.label.isNotEmpty) alarm.label,
                        alarm.repeatLabel,
                        '${alarm.pushUpCount} push-ups to stop',
                      ].join('  ·  '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: subColor,
                        fontSize: 13,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.play_circle_outline),
                tooltip: 'Test now — try the ringing screen',
                color: scheme.onSurface.withOpacity(0.7),
                onPressed: onTest,
              ),
              Switch(
                value: enabled,
                onChanged: onToggle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
