import 'package:flutter/material.dart';
import '../models/alarm.dart';
import '../services/alarm_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/alarm_card.dart' show confirmDeleteAlarm;
import '../widgets/weekday_pills.dart';

/// New / Edit Alarm — UI v2 (approved preview).
///
///   Time (big 24h, tap to change) + "Rings in …" preview
///   Alarm Name (e.g. WAKEEE UPPP!!!)
///   Exercise toggle: Push-ups / Squats
///   Required reps: - / + stepping through 5 / 10 / 15 / 20 / 30
///   Camera counting toggle (+ tap-counting backup toggle when on)
///   Difficulty: Easy / Normal / Hard
///   Repeat: Mo Tu We Th Fr Sa Su (none = every day)
///   Sound: Rapid Beeps / Gentle Rise / Classic Bell
///   Save Alarm (red->orange gradient)
///   Edit mode: trash icon in the top bar — always asks first.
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
  late TextEditingController _labelController;
  late Set<int> _weekdays;
  late ExerciseType _exercise;
  late int _reps;
  late bool _cameraCounting;
  late bool _tapBackup;
  late Difficulty _difficulty;
  late String _sound;
  bool _use24Hour = true;

  @override
  void initState() {
    super.initState();
    StorageService().loadUse24Hour().then((v) {
      if (mounted) setState(() => _use24Hour = v);
    });
    final e = widget.existing;
    _time = e != null
        ? TimeOfDay(hour: e.hour, minute: e.minute)
        : TimeOfDay.now();
    _labelController =
        TextEditingController(text: e?.label ?? 'WAKEEE UPPP!!!');
    _weekdays = e != null ? e.weekdays.toSet() : <int>{1, 2, 3, 4, 5, 6, 7};
    _exercise = e?.exercise ?? ExerciseType.pushUps;
    _reps = e?.pushUpCount ?? 20;
    _cameraCounting = e?.cameraCounting ?? true;
    _tapBackup = e?.tapBackup ?? true;
    _difficulty = e?.difficulty ?? Difficulty.normal;
    _sound = e?.sound ?? 'Rapid Beeps';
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
      pushUpCount: _reps,
      label: _labelController.text.trim(),
      weekdays: _weekdays.toList()..sort(),
      enabled: widget.existing?.enabled ?? true,
      exercise: _exercise,
      difficulty: _difficulty,
      cameraCounting: _cameraCounting,
      tapBackup: _tapBackup,
      sound: _sound,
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

  void _stepReps(int delta) {
    final options = AlarmItem.allowedPushUps;
    final i = options.indexOf(_reps);
    final next = (i + delta).clamp(0, options.length - 1);
    setState(() => _reps = options[next]);
  }

  void _save() {
    Navigator.pop(context, _currentDraft());
  }

  Future<void> _delete() async {
    if (await confirmDeleteAlarm(context, _currentDraft(),
        use24Hour: _use24Hour)) {
      await widget.onDelete?.call();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final draft = _currentDraft();
    final next = AlarmService.nextOccurrence(draft);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(_isEdit ? 'Edit Alarm' : 'New Alarm'),
        actions: [
          // Trash in the top bar (edit mode). New alarms have nothing
          // to delete yet, so the icon only appears when editing.
          if (_isEdit)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete alarm',
              color: AppTheme.brandRed,
              onPressed: _delete,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _sectionTitle(theme, 'Time'),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _pickTime,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.access_time,
                      color: Color(0xFFFFB300), size: 28),
                  const SizedBox(width: 16),
                  Text(
                    draft.timeDisplay(_use24Hour),
                    style: theme.textTheme.displayMedium,
                  ),
                  const Spacer(),
                  const Icon(Icons.chevron_right, color: Colors.white54),
                ],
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
          const SizedBox(height: 24),
          _sectionTitle(theme, 'Alarm Name'),
          const SizedBox(height: 8),
          TextField(
            controller: _labelController,
            maxLength: 24,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              hintText: 'WAKEEE UPPP!!!',
              prefixIcon: const Icon(Icons.label_outline),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              counterText: '',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 24),
          _sectionTitle(theme, 'Exercise'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _exerciseButton(
                  context,
                  Icons.fitness_center,
                  'Push-ups',
                  _exercise == ExerciseType.pushUps,
                  () => setState(() => _exercise = ExerciseType.pushUps),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _exerciseButton(
                  context,
                  Icons.accessibility_new,
                  'Squats',
                  _exercise == ExerciseType.squats,
                  () => setState(() => _exercise = ExerciseType.squats),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _sectionTitle(theme, 'Required ${draft.exerciseLabel}'),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.fitness_center, color: Color(0xFFFFB300)),
                const SizedBox(width: 12),
                Text(
                  '$_reps',
                  style: theme.textTheme.displayMedium
                      ?.copyWith(fontSize: 40),
                ),
                const SizedBox(width: 8),
                Text(
                  draft.exerciseLabel.toLowerCase(),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withOpacity(0.62),
                  ),
                ),
                const Spacer(),
                _stepButton(context, Icons.remove, () => _stepReps(-1)),
                const SizedBox(width: 8),
                _stepButton(context, Icons.add, () => _stepReps(1)),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap - / + to choose 5, 10, 15, 20 or 30 reps.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Camera counting',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text(
              'Camera turns on when the alarm rings and counts only '
              'full, correct reps. On-device only — nothing is uploaded.',
            ),
            value: _cameraCounting,
            onChanged: (v) => setState(() => _cameraCounting = v),
          ),
          if (_cameraCounting)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tap counting backup',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text(
                'If the light is bad or the phone is placed wrong, '
                'tap the screen for each rep instead.',
              ),
              value: _tapBackup,
              onChanged: (v) => setState(() => _tapBackup = v),
            ),
          const SizedBox(height: 16),
          _sectionTitle(theme, 'Difficulty'),
          const SizedBox(height: 8),
          SegmentedButton<Difficulty>(
            segments: Difficulty.values
                .map((d) => ButtonSegment<Difficulty>(
                      value: d,
                      label: Text(d.name[0].toUpperCase() + d.name.substring(1)),
                    ))
                .toList(),
            selected: {_difficulty},
            onSelectionChanged: (s) => setState(() => _difficulty = s.first),
            showSelectedIcon: false,
          ),
          const SizedBox(height: 24),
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
                : _weekdays.length == 7
                    ? 'Rings every day.'
                    : 'Rings on: ${draft.repeatLabel}.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          _sectionTitle(theme, 'Sound'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _sound,
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            items: AlarmItem.sounds
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _sound = v);
            },
          ),
          const SizedBox(height: 32),
          GradientButton(
            label: _isEdit ? 'Save changes' : 'Save Alarm',
            onPressed: _save,
          ),
          if (_isEdit) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete this alarm'),
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.brandRed,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        fontSize: 15,
      ),
    );
  }

  Widget _exerciseButton(BuildContext context, IconData icon, String label,
      bool selected, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          gradient: selected ? AppTheme.primaryGradient : null,
          color: selected ? null : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(28),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 20,
                color: selected
                    ? Colors.white
                    : scheme.onSurface.withOpacity(0.6)),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: selected
                    ? Colors.white
                    : scheme.onSurface.withOpacity(0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepButton(BuildContext context, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFFFB300), width: 1.5),
        ),
        child: Icon(icon, color: const Color(0xFFFFB300), size: 22),
      ),
    );
  }
}
