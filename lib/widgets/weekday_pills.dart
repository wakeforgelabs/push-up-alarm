import 'package:flutter/material.dart';

/// A single-letter weekday pill row, the pattern real clock apps use.
/// M T W T F S S — selected days are amber, the rest are outline.
/// No day is ever pre-selected: empty means "every day", which the
/// caller states in plain text next to the row.
class WeekdayPills extends StatelessWidget {
  final Set<int> selected;
  final ValueChanged<int> onToggle;

  const WeekdayPills({
    super.key,
    required this.selected,
    required this.onToggle,
  });

  static const _letters = {1: 'M', 2: 'T', 3: 'W', 4: 'T', 5: 'F', 6: 'S', 7: 'S'};
  static const _names = {
    1: 'Monday',
    2: 'Tuesday',
    3: 'Wednesday',
    4: 'Thursday',
    5: 'Friday',
    6: 'Saturday',
    7: 'Sunday',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [1, 2, 3, 4, 5, 6, 7].map((day) {
        final isSelected = selected.contains(day);
        return Semantics(
          label: _names[day],
          selected: isSelected,
          button: true,
          child: GestureDetector(
            onTap: () => onToggle(day),
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected ? scheme.primary : Colors.transparent,
                shape: BoxShape.circle,
                border: isSelected
                    ? null
                    : Border.all(color: scheme.outline),
              ),
              child: Text(
                _letters[day]!,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isSelected
                      ? scheme.onPrimary
                      : scheme.onSurface.withOpacity(0.75),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}
