/// The black card a policy is printed on: it catches the light and leans as you look.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../theme.dart';

/// Black, a shade above the screen behind it.
const _face = Color(0xFF030303);

class PolicyCard extends StatefulWidget {
  const PolicyCard({
    super.key,
    required this.kind,
    required this.insurer,
    required this.number,
    required this.premium,
    required this.startsOn,
    required this.endsOn,
    required this.today,
    required this.accent,
  });

  final PolicyKind kind;
  final String insurer, number;
  final double? premium;
  final DateTime startsOn, endsOn, today;
  final Color accent;

  /// How much of the cover has gone by, from 0 to 1.
  double get gone {
    final whole = daysBetween(startsOn, endsOn);
    if (endsOn.isBefore(today) || whole <= 0) return 1;
    return (daysBetween(startsOn, today) / whole).clamp(0.0, 1.0);
  }

  @override
  State<PolicyCard> createState() => _PolicyCardState();
}

class _PolicyCardState extends State<PolicyCard> with TickerProviderStateMixin {
  late final _lean = AnimationController(vsync: this, duration: const Duration(seconds: 9));
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  bool _still = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.of(context).disableAnimations;
    if (_still) {
      _lean.stop();
      _enter.value = 1;
    } else {
      if (!_lean.isAnimating) _lean.repeat(reverse: true);
      if (!_started) _enter.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _lean.dispose();
    _enter.dispose();
    super.dispose();
  }

  String get _spoken {
    final days = daysBetween(widget.today, widget.endsOn);
    final left = days < 0 ? 'ended' : (days == 0 ? 'last day' : '${plural(days, 'day')} left');
    return '${widget.kind.cover}, ${widget.insurer}, $left, ends ${formatDay(widget.endsOn)}';
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: _spoken,
        excludeSemantics: true,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 342,
            height: 214,
            child: AnimatedBuilder(
              animation: Listenable.merge([_lean, _enter]),
              child: _content(),
              builder: (context, content) {
                final t = Curves.easeInOut.transform(_lean.value);
                final in_ = const Cubic(.22, 1, .36, 1).transform(_enter.value);
                final turn = Matrix4.identity()..setEntry(3, 2, .001);
                if (!_still) {
                  turn
                    ..rotateX((6 - 3 * t) * math.pi / 180)
                    ..rotateY((-5 + 10 * t - 60 * (1 - in_)) * math.pi / 180);
                  final grow = .9 + .1 * in_;
                  turn.scaleByDouble(grow, grow, 1, 1);
                }
                return Stack(children: [
                  // the light it throws below: a round glow squashed into an oval
                  Positioned(
                    left: 31,
                    bottom: -129,
                    width: 280,
                    height: 280,
                    child: Transform.scale(
                      scaleY: 22 / 280,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [Color(0x38FFFFFF), Color(0x00FFFFFF)]),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 8,
                    width: 342,
                    height: 192,
                    child: Opacity(
                      opacity: math.min(1, _enter.value * 2),
                      child: Transform(alignment: Alignment.center, transform: turn, child: _card(t, content!)),
                    ),
                  ),
                ]);
              },
            ),
          ),
        ),
      );

  Widget _card(double t, Widget content) => Container(
        decoration: ShapeDecoration(
          color: _face,
          shape: squircle(26, side: line(.2)),
          shadows: const [BoxShadow(color: Color(0x8C000000), offset: Offset(0, 10), blurRadius: 22)],
        ),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(26),
          child: Stack(children: [
            // light from the top left, and a little back from the bottom right
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-.84, -1),
                    radius: 1.5,
                    colors: [Color(0x13FFFFFF), Color(0x07FFFFFF), Color(0x02FFFFFF), Color(0x00FFFFFF)],
                    stops: [0, .24, .46, .62],
                  ),
                ),
              ),
            ),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0x00FFFFFF), Color(0x02FFFFFF), Color(0x07FFFFFF)],
                    stops: [.68, .82, 1],
                  ),
                ),
              ),
            ),
            // a soft band of light that drifts across
            Positioned(
              left: _still ? 60 : -190 + 520 * t,
              top: -70,
              bottom: -70,
              width: 240,
              child: Transform.rotate(
                angle: 22 * math.pi / 180,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0x00FFFFFF), Color(0x01FFFFFF), Color(0x03FFFFFF), Color(0x06FFFFFF), Color(0x08FFFFFF), //
                        Color(0x06FFFFFF), Color(0x03FFFFFF), Color(0x01FFFFFF), Color(0x00FFFFFF),
                      ],
                      stops: [0, .16, .3, .42, .5, .58, .7, .84, 1],
                    ),
                  ),
                ),
              ),
            ),
            content,
          ]),
        ),
      );

  Widget _content() {
    const soft = Color(0xFFD2D2D2);
    final days = daysBetween(widget.today, widget.endsOn);
    final ended = days < 0;
    final big = ended ? 'Ended' : (days == 0 ? 'Last' : '$days');
    final word = ended ? '' : (days == 0 ? 'day of cover' : (days == 1 ? 'day left' : 'days left'));
    final gone = widget.gone;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 17, 20, 17),
      child: MediaQuery.withNoTextScaling(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.kind.cover, style: body(15, weight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(widget.insurer.isEmpty ? 'Insurer' : widget.insurer,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, color: soft)),
              ]),
            ),
            if (widget.premium != null) ...[
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(formatAmount(widget.premium!), style: body(17, weight: FontWeight.w700)),
                const SizedBox(height: 1),
                Text('a year', style: body(11, color: grey)),
              ]),
            ],
          ]),
          const Spacer(),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(big, style: display(46, height: 1, spacing: -.04)),
            const SizedBox(width: 8),
            Text(word, style: body(13, color: soft)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(widget.number,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: body(13, weight: FontWeight.w500, color: grey, spacing: .5)),
            ),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            height: 4,
            child: LayoutBuilder(
              builder: (context, limits) => Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: _bar(line(.18))),
                Positioned(left: 0, top: 0, bottom: 0, width: limits.maxWidth * gone, child: _bar(white)),
                // where today falls
                Positioned(
                  left: limits.maxWidth * gone - 9,
                  top: -7,
                  width: 18,
                  height: 18,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ended ? grey : widget.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: _face, width: 3),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(formatDay(widget.startsOn), style: body(11, color: grey)),
            Text(formatDay(widget.endsOn), style: body(11, color: grey)),
          ]),
        ]),
      ),
    );
  }

  Widget _bar(Color colour) => DecoratedBox(decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(2)));
}
