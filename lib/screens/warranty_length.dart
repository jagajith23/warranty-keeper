/// "How long?": the dial, the end date and the reminder days, for each warranty on an item.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../ui/controls.dart';
import '../ui/reminder_days.dart';
import '../ui/tick.dart';
import 'date_sheet.dart';

class WarrantyScreen extends StatefulWidget {
  const WarrantyScreen({super.key, required this.store, required this.item});
  final Store store;

  /// The item so far; its warranties may still be empty.
  final Item item;

  @override
  State<WarrantyScreen> createState() => _WarrantyScreenState();
}

class _WarrantyScreenState extends State<WarrantyScreen> {
  late final List<Warranty> _all = widget.item.warranties.isEmpty
      ? [_fresh('Product', 12)]
      : [for (final w in widget.item.warranties) w.copy()];
  var _at = 0;
  late final _covered = TextEditingController(text: _all.first.label);
  bool _saving = false;

  DateTime get _bought => widget.item.boughtOn;
  Warranty get _now => _all[_at];

  Warranty _fresh(String label, int months) =>
      Warranty(label: label, months: months, expiresOn: addMonths(widget.item.boughtOn, months));

  @override
  void dispose() {
    _covered.dispose();
    super.dispose();
  }

  void _setMonths(int months) {
    final m = months.clamp(1, 600);
    if (m == _now.months && _now.expiresOn == addMonths(_bought, m)) return;
    HapticFeedback.selectionClick();
    playTick();
    setState(() {
      _now.months = m;
      _now.expiresOn = addMonths(_bought, m);
    });
  }

  /// The next half year up or down, whatever date it is on now.
  void _nudge(int way) {
    final span = spanBetween(_bought, _now.expiresOn);
    final exact = span.days == 0;
    final step = way > 0 ? (span.months ~/ 6 + 1) * 6 : ((span.months - (exact ? 1 : 0)) ~/ 6) * 6;
    _setMonths(math.max(6, step));
  }

  Future<void> _change() async {
    FocusScope.of(context).unfocus();
    final picked = await showDateSheet(
      context,
      title: 'Covered until',
      initial: _now.expiresOn,
      first: _bought,
      last: DateTime(_bought.year + 30, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      _now.expiresOn = picked;
      _now.months = spanBetween(_bought, picked).months;
    });
  }

  void _show(int i) => setState(() {
        _at = i;
        _covered.text = _all[i].label;
      });

  void _add() {
    final taken = _all.map((w) => w.label.toLowerCase()).toSet();
    var label = ['Parts', 'Battery', 'Compressor', 'Motor'].firstWhere((l) => !taken.contains(l.toLowerCase()), orElse: () => 'Extra');
    if (widget.item.kind == ItemKind.fridge || widget.item.kind == ItemKind.ac) {
      if (!taken.contains('compressor')) label = 'Compressor';
    }
    _all.add(_fresh(label, 24));
    _show(_all.length - 1);
  }

  void _remove() {
    _all.removeAt(_at);
    _show(math.min(_at, _all.length - 1));
  }

  void _toggle(int days) => setState(() => _now.remindDays = toggleDay(_now.remindDays, days));

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    for (var i = 0; i < _all.length; i++) {
      final label = _all[i].label.trim();
      _all[i].label = label.isEmpty ? (i == 0 ? 'Product' : 'Extra') : label;
    }
    widget.item.warranties = _all;
    await widget.store.save(widget.item);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return ScreenPage(
      header: ScreenHeader(title: 'How long?', subtitle: '${item.name}, bought ${formatDay(_bought)}'),
      footer: PillButton(label: _all.length > 1 ? 'Save warranties' : 'Save warranty', onTap: _saving ? null : _save),
      child: ListView(padding: const EdgeInsets.fromLTRB(24, 10, 24, 12), children: [
        if (_all.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < _all.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Chip2(label: _all[i].label.isEmpty ? 'Unnamed' : _all[i].label, on: i == _at, onTap: () => _show(i)),
                ]
              ]),
            ),
          ),
        Container(
          height: 52,
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line(.22)))),
          child: Row(children: [
            Text('What is covered', style: body(14, color: grey)),
            const SizedBox(width: 14),
            Expanded(
              child: TextField(
                controller: _covered,
                textAlign: TextAlign.right,
                textCapitalization: TextCapitalization.sentences,
                style: body(15, weight: FontWeight.w700),
                decoration: InputDecoration.collapsed(hintText: 'Product', hintStyle: body(15, color: grey)),
                onChanged: (v) => setState(() => _now.label = v),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 18),
        Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _Dial(
              from: _bought,
              to: _now.expiresOn,
              onMonths: _setMonths,
              onLess: () => _nudge(-1),
              onMore: () => _nudge(1),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Pressable(
          label: 'Covered until ${formatDay(_now.expiresOn)}. Change',
          onTap: _change,
          scale: .98,
          child: Container(
            height: 76,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: ShapeDecoration(shape: squircle(rChip, side: line(.28))),
            child: Row(children: [
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Covered until', style: body(13, color: grey)),
                  const SizedBox(height: 2),
                  Text(formatDay(_now.expiresOn), style: display(24)),
                ]),
              ),
              const Icon(Icons.calendar_today_outlined, size: 18),
              const SizedBox(width: 8),
              Text('Change', style: body(13, weight: FontWeight.w700)),
            ]),
          ),
        ),
        const SizedBox(height: 22),
        ReminderDays(chosen: _now.remindDays, onToggle: _toggle, note: reminderNote(_now.expiresOn, _now.remindDays, widget.store.now)),
        const SizedBox(height: 6),
        _link('+ Add battery or parts warranty', _add),
        if (_all.length > 1) _link('Remove the ${_now.label.toLowerCase()} warranty', _remove),
      ]),
    );
  }

  Widget _link(String text, VoidCallback onTap) => Pressable(
        label: text,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Align(alignment: Alignment.centerLeft, child: Text(text, style: body(14, weight: FontWeight.w700))),
        ),
      );
}

/// Takes a touch at once, but only one that starts on the ring.
class _RingRecognizer extends EagerGestureRecognizer {
  @override
  bool isPointerAllowed(PointerDownEvent event) => _Dial._onRing(event.localPosition) && super.isPointerAllowed(event);
}

/// Follows a finger that came down on the ring.
class _Turning extends StatefulWidget {
  const _Turning({required this.onRing, required this.onTurn, required this.child});
  final bool Function(Offset) onRing;
  final ValueChanged<Offset> onTurn;
  final Widget child;

  @override
  State<_Turning> createState() => _TurningState();
}

class _TurningState extends State<_Turning> {
  int? _finger;

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_finger != null || !widget.onRing(e.localPosition)) return;
          _finger = e.pointer;
          widget.onTurn(e.localPosition);
        },
        onPointerMove: (e) {
          if (e.pointer == _finger) widget.onTurn(e.localPosition);
        },
        onPointerUp: (e) {
          if (e.pointer == _finger) _finger = null;
        },
        onPointerCancel: (e) {
          if (e.pointer == _finger) _finger = null;
        },
        child: widget.child,
      );
}

/// A knob in a ring of ticks. One turn is ten years; each tick is two months.
class _Dial extends StatelessWidget {
  const _Dial({required this.from, required this.to, required this.onMonths, required this.onLess, required this.onMore});
  final DateTime from, to;
  final ValueChanged<int> onMonths;
  final VoidCallback onLess, onMore;

  double get _months {
    final span = spanBetween(from, to);
    return span.months + span.days / 30.44;
  }

  /// The ticks and the rim of the knob. The middle and the corners scroll the page as usual.
  static bool _onRing(Offset at) {
    final r = (at - const Offset(150, 150)).distance;
    return r > 64 && r < 166;
  }

  /// Turning snaps to half years, and doesn't jump across the top.
  void _drag(Offset at) {
    var a = math.atan2(at.dx - 150, -(at.dy - 150));
    if (a < 0) a += math.pi * 2;
    var v = (a / (math.pi * 2) * 20).round();
    final was = _months / 6;
    if (was >= 15 && v <= 5) {
      v = 20;
    } else if (was <= 5 && v >= 15) {
      v = 1;
    }
    onMonths(v.clamp(1, 20) * 6);
  }

  @override
  Widget build(BuildContext context) {
    final span = spanBetween(from, to);
    final years = span.months ~/ 12, rest = span.months % 12, extra = span.days;
    final String big, unit;
    if (years > 0 && extra == 0 && (rest == 0 || rest == 6)) {
      big = '$years${rest == 6 ? '½' : ''}';
      unit = years == 1 && rest == 0 ? 'year' : 'years';
    } else if (years == 0 && rest > 0) {
      big = '$rest';
      unit = '${rest == 1 ? 'month' : 'months'}${extra > 0 ? ' ${plural(extra, 'day')}' : ''}';
    } else if (years == 0) {
      big = '$extra';
      unit = extra == 1 ? 'day' : 'days';
    } else {
      big = '${years}y${rest > 0 ? ' ${rest}m' : ''}';
      unit = extra > 0 ? 'and ${plural(extra, 'day')}' : '';
    }

    return SizedBox(
      width: 342,
      height: 300,
      child: Stack(children: [
        Positioned(
          left: 21,
          top: 0,
          width: 300,
          height: 300,
          child: Semantics(
            slider: true,
            label: 'Warranty length',
            value: lengthWords(from, to),
            increasedValue: 'six months more',
            decreasedValue: 'six months less',
            onIncrease: onMore,
            onDecrease: onLess,
            // the dial takes the touch, so turning it doesn't scroll the page
            child: RawGestureDetector(
              gestures: {
                _RingRecognizer: GestureRecognizerFactoryWithHandlers<_RingRecognizer>(_RingRecognizer.new, (_) {}),
              },
              child: _Turning(
                onRing: _onRing,
                onTurn: _drag,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _months),
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  builder: (context, shown, child) => CustomPaint(painter: _DialPainter(shown), child: child),
                  child: ExcludeSemantics(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      SizedBox(
                        width: 190,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(big, style: display(big.length <= 2 ? 96 : (big.length == 3 ? 80 : 52), height: 1, spacing: -.05)),
                        ),
                      ),
                      if (unit.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(unit, style: body(15, weight: FontWeight.w700)),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(left: 0, bottom: 0, child: _step('6 months less', '−', onLess)),
        Positioned(right: 0, bottom: 0, child: _step('6 months more', '+', onMore)),
      ]),
    );
  }

  Widget _step(String label, String sign, VoidCallback onTap) => Pressable(
        label: label,
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: ShapeDecoration(color: black, shape: squircle(rTile, side: line(.28))),
          child: Text(sign, style: body(22, weight: FontWeight.w500)),
        ),
      );
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.months);
  final double months;

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(150, 150);
    for (var i = 1; i <= 60; i++) {
      final year = i % 6 == 0, half = !year && i % 3 == 0;
      final top = year ? 0.0 : (half ? 4.0 : 7.0), length = year ? 22.0 : (half ? 14.0 : 8.0);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(i * 6 * math.pi / 180);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(-1.5, -150 + top, 3, length), const Radius.circular(2)),
          Paint()..color = i * 2 <= months + .05 ? white : line(.2));
      canvas.restore();
    }
    // the knob
    canvas.drawCircle(
        c + const Offset(0, 22),
        112,
        Paint()
          ..color = const Color(0xE6000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
    final knob = Rect.fromCircle(center: c, radius: 118);
    canvas.drawCircle(
        c,
        118,
        Paint()..shader = ui.Gradient.linear(const Offset(100, 43), const Offset(200, 257), const [Color(0xFF2E2E2E), Color(0xFF0B0B0B)], const [0, .7]));
    canvas.drawCircle(
        c,
        118.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = line(.1));
    // a thin highlight along the top edge
    canvas.drawArc(
        knob.deflate(.6),
        math.pi * 1.1,
        math.pi * .8,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = line(.22));
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(months / 120 * math.pi * 2);
    canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(const Rect.fromLTWH(-7, -106, 14, 14), const Radius.circular(5)), Paint()..color = white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DialPainter old) => old.months != months;
}
