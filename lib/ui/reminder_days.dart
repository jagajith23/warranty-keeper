/// The days a reminder comes on: chips to pick them, and one to add a day of your own.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/reminders.dart';
import '../theme.dart';
import 'controls.dart';

/// [days] with [day] put in or taken out, longest first.
List<int> toggleDay(List<int> days, int day) {
  final list = List.of(days);
  list.contains(day) ? list.remove(day) : list.add(day);
  return list..sort((a, b) => b.compareTo(a));
}

/// What the chosen days lead to, said under them.
String reminderNote(DateTime end, List<int> days, DateTime now) {
  if (days.isEmpty) return 'No reminder for this one.';
  final coming = comingOn(end, days, now);
  if (coming.isEmpty) return 'Those days have already passed, so no reminder will come.';
  return 'Next reminder: ${formatDay(coming.first)}, around $remindHour am.';
}

class ReminderDays extends StatelessWidget {
  const ReminderDays({super.key, required this.chosen, required this.onToggle, required this.note});
  final List<int> chosen;
  final ValueChanged<int> onToggle;
  final String note;

  Future<void> _own(BuildContext context) async {
    final days = await showDialog<int>(context: context, builder: (_) => const _DayDialog());
    if (days != null && !chosen.contains(days)) onToggle(days);
  }

  @override
  Widget build(BuildContext context) {
    final days = {60, 30, 7, ...chosen}.toList()..sort((a, b) => b.compareTo(a));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Remind me before it ends', style: body(13, weight: FontWeight.w500, color: grey)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in days) Chip2(label: plural(d, 'day'), on: chosen.contains(d), onTap: () => onToggle(d)),
        Chip2(label: '+ Day', on: false, dashed: true, onTap: () => _own(context)),
      ]),
      const SizedBox(height: 8),
      Text(note, style: body(12, color: const Color(0xFF8A8A8A))),
    ]);
  }
}

/// "+ Day": remind a chosen number of days before.
class _DayDialog extends StatefulWidget {
  const _DayDialog();

  @override
  State<_DayDialog> createState() => _DayDialogState();
}

class _DayDialogState extends State<_DayDialog> {
  final _days = TextEditingController();

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  void _done() {
    final n = int.tryParse(_days.text);
    Navigator.of(context).pop(n != null && n >= 1 && n <= 3650 ? n : null);
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: black,
        shape: squircle(rPill + 6, side: line(.28)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Remind me', style: display(20, weight: 600)),
            const SizedBox(height: 4),
            Text('How many days before it ends?', style: body(13, color: grey)),
            const SizedBox(height: 14),
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: ShapeDecoration(color: panel, shape: squircle(rChip, side: line(.24))),
              child: TextField(
                controller: _days,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                style: body(18, weight: FontWeight.w700),
                decoration: InputDecoration.collapsed(hintText: '15', hintStyle: body(18, color: const Color(0xFF6E6E6E))),
                onSubmitted: (_) => _done(),
              ),
            ),
            const SizedBox(height: 14),
            PillButton(label: 'Add reminder', onTap: _done),
          ]),
        ),
      );
}
