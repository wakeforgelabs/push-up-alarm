import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';

/// One alarm card — UI v2 (approved preview).
///
/// Dark card with a thin orange border, huge 24h time, label in caps,
/// chips for reps + repeat, "Next: in …" at the bottom, a red/orange
/// toggle on the right and a trash icon for delete. Tapping the card
/// edits the alarm; the small play button tests the ringing screen.
/// Delete is ALWAYS confirmed by the parent (see confirmDeleteAlarm).
class AlarmCard extends StatelessWidget {
  final AlarmItem alarm;
  final VoidCallback onTap;
  final VoidCallback onTest;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final bool use24Hour; // Settings: 12h / 24h time format.

  const AlarmCard({
    super.key,
    required this.alarm,
    required this.onTap,
    required this.onTest,
    required this.onToggle,
    required this.onDelete,
    this.use24Hour = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final enabled = alarm.enabled;
    final next = AlarmService.nextOccurrence(alarm);
    final isNext = enabled;
    final timeColor =
        enabled ? scheme.onSurface : scheme.onSurface.withOpacity(0.38);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isNext
              ? const Color(0xFFFF7A00).withOpacity(0.55)
              : scheme.outline.withOpacity(0.5),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          alarm.timeDisplay(use24Hour),
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            color: timeColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          alarm.label.isNotEmpty
                              ? alarm.label.toUpperCase()
                              : 'WAKE UP',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: enabled
                                ? scheme.onSurface.withOpacity(0.85)
                                : scheme.onSurface.withOpacity(0.38),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(value: enabled, onChanged: onToggle),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  _chip(
                    context,
                    Icons.fitness_center,
                    '${alarm.pushUpCount} ${alarm.exerciseLabel}',
                  ),
                  _chip(context, Icons.repeat, alarm.repeatLabel),
                  if (alarm.cameraCounting)
                    _chip(context, Icons.videocam_outlined, 'Camera'),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: scheme.outline.withOpacity(0.5)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      enabled
                          ? 'Next: ${AlarmItem.ringsInLabel(next)}'
                          : 'Off — will not ring',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withOpacity(0.62),
                        fontSize: 13,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.play_circle_outline, size: 22),
                    tooltip: 'Test now — try the ringing screen',
                    color: scheme.onSurface.withOpacity(0.7),
                    onPressed: onTest,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(width: 16),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 22),
                    tooltip: 'Delete alarm',
                    color: const Color(0xFFF2500E),
                    onPressed: onDelete,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFF7A00).withOpacity(0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFF7A00).withOpacity(0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFFFB300)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFFFFB300),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared delete confirmation — used by the card trash icon, swipe-left
/// and the edit screen. Always "Delete alarm? Yes / Cancel", never a
/// silent delete.
Future<bool> confirmDeleteAlarm(BuildContext context, AlarmItem alarm,
    {bool use24Hour = true}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delete alarm?'),
      content: Text(
        '${alarm.timeDisplay(use24Hour)} · ${alarm.label.isNotEmpty ? alarm.label : 'Wake up'}'
        ' · ${alarm.repeatLabel} will not ring again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Yes', style: TextStyle(color: Color(0xFFF2500E))),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
