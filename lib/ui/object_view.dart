/// The 3D objects away from the rooms: small still portraits, and one you can turn.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../theme.dart';
import '../three_d/kit.dart';
import '../three_d/paint.dart';

const plainColour = (200.0, 202.0, 212.0);

final _portraits = <String, ui.Image>{};

/// A still picture of a model, painted once and reused.
class Portrait extends StatelessWidget {
  const Portrait(this.model, {super.key, required this.size, this.colour = plainColour});
  final String model;
  final Size size;
  final Rgb colour;

  ui.Image _image(double k) => _portraits['$model,${size.width},${size.height},$colour,$k'] ??= () {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..scale(k);
        paintPortrait(canvas, size, model, colour);
        final picture = recorder.endRecording();
        final image = picture.toImageSync((size.width * k).ceil(), (size.height * k).ceil());
        picture.dispose();
        return image;
      }();

  @override
  Widget build(BuildContext context) {
    final k = math.min(4.0, MediaQuery.devicePixelRatioOf(context) * 1.5);
    return ExcludeSemantics(
      child: RawImage(image: _image(k), width: size.width, height: size.height, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
    );
  }
}

/// The fridge's front faces us at this angle.
const _frontAt = -.22;

/// One item, large. Drag to turn it. A fridge can show its compressor through the door.
class TurnTable extends StatefulWidget {
  const TurnTable({super.key, required this.item, required this.warranty, required this.today, required this.accent});
  final Item item;

  /// The warranty being looked at.
  final Warranty? warranty;
  final DateTime today;
  final Color accent;

  @override
  State<TurnTable> createState() => _TurnTableState();
}

class _TurnTableState extends State<TurnTable> with SingleTickerProviderStateMixin {
  late final _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..addListener(_tick);
  double _spin = _frontAt, _from = _frontAt;
  bool _started = false;

  void _tick() => setState(() => _spin = _from + (_frontAt - _from) * Curves.easeOutCubic.transform(_settle.value));

  /// Come round to the front, the short way.
  void _face(double from) {
    final turns = ((from - _frontAt) / (math.pi * 2)).round();
    _from = from - turns * math.pi * 2;
    if (MediaQuery.of(context).disableAnimations) {
      setState(() => _spin = _frontAt);
    } else {
      _settle.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (!MediaQuery.of(context).disableAnimations) {
        _spin = _from = _frontAt + 1.3;
        _settle.forward(from: 0);
      }
    }
  }

  @override
  void didUpdateWidget(TurnTable old) {
    super.didUpdateWidget(old);
    if (old.warranty?.id != widget.warranty?.id) _face(_spin);
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: '3D ${widget.item.kind.label}. Drag to turn it',
        child: AspectRatio(
          aspectRatio: 390 / 300,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _settle.stop(),
            onHorizontalDragUpdate: (d) => setState(() => _spin -= d.delta.dx * .014),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _TurnPainter(widget.item, widget.warranty, widget.today, widget.accent, _spin),
              ),
            ),
          ),
        ),
      );
}

class _TurnPainter extends CustomPainter {
  _TurnPainter(this.item, this.warranty, this.today, this.accent, this.spin);
  final Item item;
  final Warranty? warranty;
  final DateTime today;
  final Color accent;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    const w = 390.0, h = 300.0;
    canvas.scale(size.width / w);

    final fridge = item.kind == ItemKind.fridge;
    final showsCompressor = fridge && (warranty?.label.toLowerCase().contains('compressor') ?? false);
    final model = fridge ? 'fridgeBig' : item.kind.model;
    final b = sizeOf(model);
    final wide = b.max.x - b.min.x, deep = b.max.y - b.min.y, tall = b.max.z - b.min.z;
    final r = math.sqrt(wide * wide + deep * deep) / 2;
    final u = [60.0, (w - 30) / (2.45 * r), (h - 26) / (1.42 * r + tall)].reduce(math.min);
    final view = IsoView(w / 2, h / 2, u);
    final floor = h / 2 + tall / 2 * u;

    // the rings it stands on
    for (final (s, a) in const [(1.08, .22), (.72, .10)]) {
      canvas.drawOval(
          Rect.fromCenter(center: Offset(w / 2, floor), width: r * u * 2.44 * s, height: r * u * 1.42 * s),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = line(a));
    }

    final end = warranty?.expiresOn;
    final over = end == null || end.isBefore(today);
    final soon = !over && daysBetween(today, end) <= soonDays;
    final at = V(-wide / 2, -deep / 2, -tall / 2);

    if (!showsCompressor) {
      final colour = over ? (146.0, 148.0, 158.0) : (soon ? rgbOf(accent) : (232.0, 233.0, 240.0));
      paintParts(canvas, place(model, at, spin: spin), colour, view);
      return;
    }

    // place it all together so the compressor keeps its spot inside the fridge
    sizeOfAs('fridgeFull', b);
    final all = place('fridgeFull', at, spin: spin);
    final body = [all[0]], handles = all.sublist(1, 3), comp = all.sublist(3);
    final lit = !over;
    final bodyColour = lit ? (232.0, 233.0, 240.0) : (146.0, 148.0, 158.0);
    final compColour = lit ? rgbOf(accent) : (96.0, 98.0, 108.0);
    final backToUs = math.sin(spin) - math.cos(spin) > 0;
    final groups = backToUs
        ? [(handles, bodyColour), (body, bodyColour), (comp, compColour)]
        : [(comp, compColour), (body, bodyColour), (handles, bodyColour)];
    for (final (parts, colour) in groups) {
      paintParts(canvas, parts, colour, view);
    }

    var box = Rect.fromCircle(center: view.project(comp.first.faces.first.p.first), radius: 0);
    for (final part in comp) {
      for (final f in part.faces) {
        for (final v in f.p) {
          final o = view.project(v);
          box = Rect.fromLTRB(math.min(box.left, o.dx), math.min(box.top, o.dy), math.max(box.right, o.dx), math.max(box.bottom, o.dy));
        }
      }
    }
    if (!lit) return;
    final window = RSuperellipse.fromRectAndRadius(box.inflate(7), const Radius.circular(13));
    if (!backToUs) {
      // seen from the front, show it again through a dark window
      canvas.drawRSuperellipse(window, Paint()..color = const Color(0xDB08080A));
      paintParts(canvas, comp, compColour, view);
      _dashed(canvas, Path()..addRSuperellipse(window), accent);
    }
    final x = box.center.dx < w / 2 ? box.left - 7 : box.right + 7;
    _tag(canvas, w, Offset(x, box.center.dy), math.min(h - 30, box.center.dy));
  }

  void _dashed(Canvas canvas, Path path, Color colour) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = colour;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 4, metric.length)), paint);
      }
    }
  }

  /// A two-line label beside the fridge, joined to the spot it names.
  void _tag(Canvas canvas, double w, Offset spot, double y) {
    final left = spot.dx < w / 2;
    const width = 96.0;
    final x = left ? 14.0 : w - 14 - width;
    final paint = Paint()
      ..color = accent
      ..strokeWidth = 1.2;
    canvas.drawLine(spot, Offset(left ? x + width : x, y), paint);
    canvas.drawCircle(spot, 2.6, paint);
    canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(Rect.fromLTWH(x, y - 21, width, 42), const Radius.circular(13)), Paint()..color = accent);
    for (final (text, style, dy) in [
      ('Compressor', body(13, weight: FontWeight.w700, color: black), -8.0),
      ('covered', body(11.5, weight: FontWeight.w500, color: black), 8.0),
    ]) {
      final painter = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
      painter.paint(canvas, Offset(x + (width - painter.width) / 2, y + dy - painter.height / 2));
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_TurnPainter old) =>
      old.spin != spin || old.accent != accent || old.warranty != warranty || old.item != item;
}
