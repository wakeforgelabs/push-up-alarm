import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../widgets/weekday_pills.dart';

const List<int> kPushUpOptions = [5, 10, 15, 20];

/// Set a new alarm, or edit an existing one ([existing] != null).
///
/// Layout: one job per section, in the order the user decides it.
///   1. Huge time (tap to change) + "Rings in …" preview — the preview
///      is the feedback that the time + weekdays are right, including
///      the midnight edge (00:05 set at 23:50 = "in 15m, Tomorrow").
///   2. Push-ups — segmented buttons, not a dropdown. 10 is the default.
///   3. Repeat — single-letter pills (M T W T F S S). None = every day.
///   4. Label — optional, 24 chars max, with a counter.
///   5. Save (amber, full width, 56dp) — and, in edit mode, a quiet
///      Delete text button underneath, with a confirm dialog.
class SetAlarmScreen extends StatefulWidget {
  final int nextId;
  final AlarmItem? existing;
  final Future<void> Function()? onDelete;

  const SetAlarmScreen({
    super.key,
    required this.nextId,
    this.existing,
    this.onDelete,
  });

  @override
  State<SetAlarmScreen> createState() => _SetAlarmScreenState();
}

class _SetAlarmScreenState extends State<SetAlarmScreen> {
  late TimeOfDay _time;
  late int _pushUps;
  late final TextEditingController _labelController;
  late final Set<int> _weekdays;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _time = e != null
        ? TimeOfDay(hour: e.hour, minute: e.minute)
        : TimeOfDay.now();
    _pushUps = e?.pushUpCount ?? 10;
    _labelController = TextEditingController(text: e?.label ?? '');
    _weekdays = e != null ? e.weekdays.toSet() : <int>{};
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.existing != null;

  AlarmItem _currentDraft() {
    return AlarmItem(
      id: widget.nextId,
      hour: _time.hour,
      minute: _time.minute,
      pushUpCount: _pushUps,
      label: _labelController.text.trim(),
      weekdays: _weekdays.toList()..sort(),
      enabled: widget.existing?.enabled ?? true,
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'SET ALARM TIME',
    );
    if (picked != null) setState(() => _time = picked);
  }

  void _save() {
    Navigator.pop(context, _currentDraft());
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete alarm?'),
        content: Text(
          '${_currentDraft().timeLabel} · ${_currentDraft().repeatLabel} '
          'will not ring again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('KEEP IT'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.onDelete?.call();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final draft = _currentDraft();
    final next = AlarmService.nextOccurrence(draft);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit alarm' : 'Set alarm'),
        actions: [
          if (_isEdit)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete alarm',
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // 1. Time — huge, tappable, with a live "rings in" preview.
          Center(
            child: GestureDetector(
              onTap: _pickTime,
              child: Semantics(
                button: true,
                label: 'Alarm time, ${_time.format(context)}. Tap to change.',
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    _time.format(context),
                    style: theme.textTheme.displayLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Rings ${draft.dayWord(next)}  ·  ${AlarmItem.ringsInLabel(next)}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Tap the time to change it',
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 32),
          // 2. Push-ups.
          _sectionTitle(theme, 'Push-ups to stop the alarm'),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: kPushUpOptions
                .map((n) => ButtonSegment<int>(
                      value: n,
                      label: Text('$n'),
                      icon: const Icon(Icons.fitness_center, size: 16),
                    ))
                .toList(),
            selected: {_pushUps},
            onSelectionChanged: (s) => setState(() => _pushUps = s.first),
            showSelectedIcon: false,
          ),
          const SizedBox(height: 4),
          Text(
            'The alarm keeps ringing until you finish $_pushUps push-ups. No snooze.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 32),
          // 3. Repeat.
          _sectionTitle(theme, 'Repeat'),
          const SizedBox(height: 8),
          WeekdayPills(
            selected: _weekdays,
            onToggle: (day) => setState(() {
              if (_weekdays.contains(day)) {
                _weekdays.remove(day);
              } else {
                _weekdays.add(day);
              }
            }),
          ),
          const SizedBox(height: 8),
          Text(
            _weekdays.isEmpty
                ? 'No days selected — rings every day.'
                : 'Rings on: ${draft.repeatLabel}.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 32),
          // 4. Label.
          _sectionTitle(theme, 'Label (optional)'),
          const SizedBox(height: 8),
          TextField(
            controller: _labelController,
            maxLength: 24,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Gym day, Office, School…',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              counterText: '',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed: _save,
            child: Text(_isEdit ? 'Save changes' : 'Save alarm'),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Text(
      text.toUpperCase(),
      style: theme.textTheme.labelMedium?.copyWith(
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
