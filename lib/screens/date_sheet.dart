/// Picking a day: arrows to step through months, or tap the month or year to jump.
library;

import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../theme.dart';
import '../ui/controls.dart';

Future<DateTime?> showDateSheet(
  BuildContext context, {
  required String title,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) =>
    showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: black,
      barrierColor: const Color(0xB3000000),
      shape: RoundedSuperellipseBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(rSheet)),
        side: BorderSide(color: line(.24)),
      ),
      builder: (_) => DateSheet(title: title, initial: initial, first: first, last: last),
    );

enum _Show { days, months, years }

class DateSheet extends StatefulWidget {
  const DateSheet({super.key, required this.title, required this.initial, required this.first, required this.last});
  final String title;
  final DateTime initial, first, last;

  @override
  State<DateSheet> createState() => _DateSheetState();
}

class _DateSheetState extends State<DateSheet> {
  late DateTime _day = _within(widget.initial);
  late int _year = _day.year, _month = _day.month;
  var _show = _Show.days;

  DateTime _within(DateTime d) => d.isBefore(widget.first) ? dayOf(widget.first) : (d.isAfter(widget.last) ? dayOf(widget.last) : dayOf(d));

  bool get _canBack => DateTime(_year, _month).isAfter(DateTime(widget.first.year, widget.first.month));
  bool get _canOn => DateTime(_year, _month).isBefore(DateTime(widget.last.year, widget.last.month));

  void _step(int by) => setState(() {
        final d = DateTime(_year, _month + by);
        _year = d.year;
        _month = d.month;
      });

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.title, style: body(13, weight: FontWeight.w500, color: grey)),
            const SizedBox(height: 4),
            Text(formatDay(_day), style: display(26)),
            const SizedBox(height: 14),
            Row(children: [
              _arrow('Previous month', Icons.chevron_left_rounded, _show == _Show.days && _canBack ? () => _step(-1) : null),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _jump(monthNames[_month - 1], _Show.months, 'Choose month'),
                  const SizedBox(width: 8),
                  _jump('$_year', _Show.years, 'Choose year'),
                ]),
              ),
              _arrow('Next month', Icons.chevron_right_rounded, _show == _Show.days && _canOn ? () => _step(1) : null),
            ]),
            const SizedBox(height: 10),
            SizedBox(
              height: 292,
              child: switch (_show) { _Show.days => _days(), _Show.months => _months(), _Show.years => _years() },
            ),
            const SizedBox(height: 12),
            PillButton(label: 'Done', onTap: () => Navigator.of(context).pop(_day)),
          ]),
        ),
      );

  Widget _arrow(String label, IconData icon, VoidCallback? onTap) => Opacity(
        opacity: onTap == null ? .25 : 1,
        child: TileButton(label: label, icon: Icon(icon, size: 24), onTap: onTap),
      );

  Widget _jump(String text, _Show show, String label) {
    final on = _show == show;
    return Pressable(
      label: '$label, $text',
      selected: on,
      onTap: () => setState(() => _show = on ? _Show.days : show),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: on ? white : black, shape: squircle(rField, side: on ? white : line(.2))),
        child: Text(text, style: body(15, weight: FontWeight.w700, color: on ? black : white)),
      ),
    );
  }

  Widget _cell(String text, {required bool on, required bool enabled, required VoidCallback onTap, String? label}) => Pressable(
        label: label ?? text,
        selected: on,
        onTap: enabled ? onTap : null,
        child: Container(
          alignment: Alignment.center,
          decoration: ShapeDecoration(color: on ? white : Colors.transparent, shape: squircle(rChip)),
          child: Text(
            text,
            style: body(15, weight: FontWeight.w500, color: on ? black : (enabled ? white : const Color(0xFF4A4A4A))),
          ),
        ),
      );

  Widget _days() {
    final lead = DateTime(_year, _month).weekday - 1;
    final count = DateTime(_year, _month + 1, 0).day;
    return Column(children: [
      Row(children: [
        for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
          Expanded(child: Center(child: Text(d, style: body(12, color: grey)))),
      ]),
      const SizedBox(height: 4),
      for (var week = 0; week < 6; week++)
        Expanded(
          child: Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: () {
                  final n = week * 7 + i - lead + 1;
                  if (n < 1 || n > count) return const SizedBox();
                  final day = DateTime(_year, _month, n);
                  return _cell('$n',
                      label: formatDay(day),
                      on: day == _day,
                      enabled: !day.isBefore(dayOf(widget.first)) && !day.isAfter(widget.last),
                      onTap: () => setState(() => _day = day));
                }(),
              ),
          ]),
        ),
    ]);
  }

  /// Keep the chosen day of the month when jumping to another month or year.
  void _jumpTo(int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    setState(() {
      _year = year;
      _month = month;
      _day = _within(DateTime(year, month, _day.day < last ? _day.day : last));
      _show = _Show.days;
    });
  }

  Widget _months() => GridView.count(
        crossAxisCount: 3,
        childAspectRatio: 2,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var m = 1; m <= 12; m++)
            _cell(shortMonth(m),
                label: monthNames[m - 1],
                on: m == _month,
                enabled: !DateTime(_year, m + 1, 0).isBefore(widget.first) && !DateTime(_year, m).isAfter(widget.last),
                onTap: () => _jumpTo(_year, m)),
        ],
      );

  Widget _years() {
    final years = [for (var y = widget.first.year; y <= widget.last.year; y++) y];
    // open with the chosen year in view
    final row = years.indexOf(_year) ~/ 4;
    return GridView.count(
      controller: ScrollController(initialScrollOffset: (row > 2 ? (row - 2) * 50.0 : 0)),
      crossAxisCount: 4,
      childAspectRatio: 1.8,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: [
        for (final y in years) _cell('$y', on: y == _year, enabled: true, onTap: () => _jumpTo(y, _month)),
      ],
    );
  }
}
