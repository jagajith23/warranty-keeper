/// The rooms on Home: line drawings of each place with the items standing in it.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../data/expiry.dart';
import '../data/models.dart';
import '../theme.dart';
import 'kit.dart';
import 'paint.dart';

/// Everything is drawn in this space and then scaled to the screen.
const roomSize = Size(390, 386);
const _view = IsoView(195, 150, 21.6);

class Placed {
  const Placed(this.item, this.at, [this.scale = 1, this.group = const [], this.turn = 0]);

  /// The item or policy this object shows now.
  final Standing item;

  /// Every one of its kind in the room, [item] among them.
  final List<Standing> group;
  final V at;
  final double scale;

  /// How far it is turned where it stands, to face out from a side wall.
  final double turn;
  String get model => item.model;
}

const _floorSpots = {
  Room.kitchen: [V(.2, 4.2), V(.3, 7.0), V(3.4, 7.4), V(6.3, 7.4)],
  Room.living: [V(.6, 6.8), V(.5, .2), V(.3, 3.9), V(3.5, 7.6), V(7.3, 6.4)],
  Room.parking: [V(.5, .4), V(.4, 7.8), V(4.6, 7.9)],
  Room.papers: <V>[],
};

/// Where policies hang: two places on the back wall and two on the side wall.
const _paperSpots = [(V(2.6, 0, 1.7), 0.0), (V(0, 2.6, 1.7), -math.pi / 2), (V(6.4, 0, 1.7), 0.0), (V(0, 6.4, 1.7), -math.pi / 2)];

/// One paper for each kind of policy: the one with the id [prefer], or else the soonest
/// to end. There are as many places as there are kinds.
List<Placed> layoutPapers(List<Policy> all, {int? prefer}) {
  final groups = <PolicyKind, List<Policy>>{};
  for (final policy in all) {
    groups.putIfAbsent(policy.kind, () => []).add(policy);
  }
  return [
    for (final (n, g) in groups.values.indexed)
      Placed(g.firstWhere((p) => p.id == prefer, orElse: () => g.first), _paperSpots[n].$1, 1, g, _paperSpots[n].$2)
  ];
}

/// Give each kind of thing its place, most urgent first. One object stands for all of a
/// kind: the one with the id [prefer], or else the most urgent. Kinds that don't fit are
/// returned in `more`, every item of them.
({List<Placed> placed, List<Item> more}) layoutRoom(Room room, List<Item> all, {int? prefer}) {
  final groups = <ItemKind, List<Item>>{};
  for (final item in all) {
    groups.putIfAbsent(item.kind, () => []).add(item);
  }
  final items = [for (final g in groups.values) g.firstWhere((i) => i.id == prefer, orElse: () => g.first)];
  final placed = <Placed>[];
  final more = <Item>[];
  final used = <Mount>{};
  var floor = 0;
  var counter = 3.2;
  final onTable = items.where((i) => i.kind.mount == Mount.table).length;
  var table = 0;

  void stand(Item item) {
    final spots = _floorSpots[room]!;
    if (floor < spots.length) {
      placed.add(Placed(item, spots[floor++]));
    } else {
      more.add(item);
    }
  }

  void once(Item item, V at, [double scale = 1]) {
    if (used.add(item.kind.mount)) {
      placed.add(Placed(item, at, scale));
    } else {
      more.add(item);
    }
  }

  for (final item in items) {
    final mount = item.kind.mount;
    final onCounter = room == Room.kitchen && (mount == Mount.counter || mount == Mount.table);
    if (onCounter) {
      final width = sizeOf(item.kind.model).max.x - sizeOf(item.kind.model).min.x;
      if (counter + width <= 9.7) {
        placed.add(Placed(item, V(counter, item.kind == ItemKind.mixer ? .45 : .3, 2)));
        counter += width + .45;
      } else {
        more.add(item);
      }
      continue;
    }
    switch (mount) {
      case Mount.fridge when room == Room.kitchen:
        once(item, const V(.5, .2));
      case Mount.wall when item.kind == ItemKind.ac:
        once(
            item,
            switch (room) {
              Room.kitchen => const V(0, 5.4, 4.2),
              Room.parking => const V(0, 2, 3.6),
              _ => const V(0, 2.6, 4.2),
            });
      case Mount.wall:
        // the purifier hangs on the back wall
        if (used.add(Mount.console) || room != Room.living) {
          placed.add(Placed(
              item,
              switch (room) {
                Room.kitchen => const V(7.9, 0, 3.3),
                Room.parking => const V(1.5, 0, 3),
                _ => const V(1.1, 0, 3),
              }));
        } else {
          more.add(item);
        }
      case Mount.tv when room != Room.parking:
        once(item, room == Room.living ? const V(3.4, 0, 2.55) : const V(3.4, 0, 3.1));
      case Mount.console when room == Room.living:
        once(item, const V(3.7, .9, 1.3));
      case Mount.table when room == Room.living:
        if (table >= 2) {
          more.add(item);
        } else if (onTable == 1) {
          placed.add(item.kind == ItemKind.phone
              ? Placed(item, const V(5.0, 4.8, 1.65), 1.35)
              : Placed(item, const V(4.5, 4.8, 1.65)));
        } else {
          placed.add(table == 0 ? Placed(item, const V(4.3, 4.7, 1.65), .9) : Placed(item, const V(6.4, 5.2, 1.65)));
        }
        table++;
      case Mount.car when room == Room.parking:
        once(item, const V(4.4, 1.3));
      case Mount.scooter when room == Room.parking:
        once(item, const V(1.35, 5.2), 1.05);
      case Mount.car || Mount.scooter:
        more.add(item);
      default:
        stand(item);
    }
  }
  return (
    placed: [for (final p in placed) Placed(p.item, p.at, p.scale, groups[(p.item as Item).kind]!)],
    more: [for (final m in more) ...groups[m.kind]!],
  );
}

/// The colour an object wears: accent when ending soon, dim once lapsed.
Rgb colourFor(Status status, bool on, Color accent) {
  switch (status) {
    case Status.expiring:
      final c = rgbOf(accent);
      final k = on ? 1.12 : 1.0;
      return (math.min(255, c.$1 * k), math.min(255, c.$2 * k), math.min(255, c.$3 * k));
    case Status.expired:
      return on ? (138, 138, 146) : (88, 88, 94);
    case Status.active:
      return on ? (240, 241, 246) : (160, 162, 172);
  }
}

/// Screen box of an object at rest, in room space.
Rect boxOfPlaced(Placed p) {
  final parts = place(p.model, p.at, scale: p.scale, base: p.turn);
  var rect = Rect.fromCircle(center: _view.project(parts.first.faces.first.p.first), radius: 0);
  for (final part in parts) {
    for (final f in part.faces) {
      for (final v in f.p) {
        final o = _view.project(v);
        rect = Rect.fromLTRB(math.min(rect.left, o.dx), math.min(rect.top, o.dy), math.max(rect.right, o.dx), math.max(rect.bottom, o.dy));
      }
    }
  }
  return rect;
}

class _Still {
  _Still(this.image, this.rect, this.box);
  final ui.Image image;
  final Rect rect;
  final Box3 box;
}

/// Objects that aren't turning never change shape, so each is painted once and reused.
final _cache = <String, _Still>{};

_Still _still(Placed p, Rgb colour, double k) {
  final key = '${p.model},${p.at.x},${p.at.y},${p.at.z},${p.scale},${p.turn},$colour,$k';
  final hit = _cache.remove(key);
  if (hit != null) return _cache[key] = hit;
  final parts = place(p.model, p.at, scale: p.scale, base: p.turn);
  final bounds = boxOfPlaced(p);
  final rect = Rect.fromLTRB(bounds.left.floorToDouble() - 2, bounds.top.floorToDouble() - 2,
      bounds.right.ceilToDouble() + 2, bounds.bottom.ceilToDouble() + 2);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(k)
    ..translate(-rect.left, -rect.top);
  paintParts(canvas, parts, colour, _view);
  final picture = recorder.endRecording();
  final image = picture.toImageSync((rect.width * k).ceil(), (rect.height * k).ceil());
  picture.dispose();
  // keep the newest few dozen; older pictures are let go
  while (_cache.length >= 48) {
    _cache.remove(_cache.keys.first)!.image.dispose();
  }
  return _cache[key] = _Still(image, rect, wholeBox(parts));
}

double _ease(double t) => t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

class RoomPainter extends CustomPainter {
  RoomPainter({
    required this.room,
    required this.placed,
    required this.states,
    required this.selected,
    required this.accent,
    required this.spin,
    required this.drop,
    required this.pixelRatio,
  }) : super(repaint: Listenable.merge([spin, drop]));

  final Room room;
  final List<Placed> placed;
  final Map<int, ItemState> states;
  final int? selected;
  final Color accent;
  final Animation<double> spin, drop;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / roomSize.width;
    canvas.scale(scale);
    _backdrop(canvas, room, empty: placed.isEmpty);

    final k = math.min(4.0, math.max(2.0, pixelRatio * scale * 1.35));
    final things = <({Box3 box, void Function() draw})>[];
    for (var n = 0; n < placed.length; n++) {
      final p = placed[n];
      final on = p.item.id == selected;
      final fall = (drop.value * 1.6 - n * .14).clamp(0.0, 1.0);
      final t = spin.value;
      final lift = (on ? .35 * math.min(1, t * 3) : 0.0) + math.pow(1 - fall, 3) * 2.2;
      final colour = colourFor(states[p.item.id]!.status, on, accent);
      final turning = on && t < 1;
      final alpha = math.min(1.0, fall * 2.5);
      if (alpha <= 0) continue;

      List<Part>? parts;
      _Still? pic;
      Box3 box;
      if (turning) {
        parts = place(p.model, p.at, base: p.turn, spin: _ease(t) * math.pi * 2, lift: lift, scale: p.scale);
        box = wholeBox(parts);
      } else {
        pic = _still(p, colour, k);
        box = pic.box.raised(lift);
      }
      things.add((
        box: box,
        draw: () {
          if (alpha < 1) canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
          _shadow(canvas, p.at.z, box, on);
          if (parts != null) {
            paintParts(canvas, parts, colour, _view);
          } else {
            final r = pic!.rect.translate(0, -lift * _view.u);
            canvas.drawImageRect(
              pic.image,
              Rect.fromLTWH(0, 0, r.width * k, r.height * k),
              r,
              Paint()..filterQuality = FilterQuality.medium,
            );
          }
          if (alpha < 1) canvas.restore();
        },
      ));
    }
    for (final thing in ordered(things, (t) => t.box)) {
      thing.draw();
    }
  }

  /// A patch of shade under anything that stands on a floor, counter or table.
  void _shadow(Canvas canvas, double z, Box3 b, bool on) {
    if (!(z == 0 || z == 1.65 || z == 1.3 || (room == Room.kitchen && z == 2))) return;
    final q = rounded(b.min.x - .12, b.min.y - .12, b.max.x - b.min.x + .3, b.max.y - b.min.y + .3, .2);
    final path = Path()..addPolygon([for (final c in q) _view.project(V(c.x, c.y, z))], true);
    canvas.drawPath(path, Paint()..color = on ? line(.10) : const Color(0x80000000));
  }

  @override
  bool shouldRepaint(RoomPainter old) =>
      old.room != room || old.placed != placed || old.selected != selected || old.accent != accent || old.states != states;
}

const _wallL = [195.0, 150.0, 7.9, 258.0, 7.9, 128.4, 195.0, 20.4];
const _wallR = [195.0, 150.0, 382.1, 258.0, 382.1, 128.4, 195.0, 20.4];
const _floor = [195.0, 150.0, 382.1, 258.0, 195.0, 366.0, 7.9, 258.0];
const _grid = [
  [232.4, 171.6, 45.4, 279.6], [157.6, 171.6, 344.6, 279.6], [269.8, 193.2, 82.8, 301.2], [120.2, 193.2, 307.2, 301.2], //
  [307.2, 214.8, 120.2, 322.8], [82.8, 214.8, 269.8, 322.8], [344.6, 236.4, 157.6, 344.4], [45.4, 236.4, 232.4, 344.4],
];

void _backdrop(Canvas canvas, Room room, {required bool empty}) {
  void shape(List<double> xy, int fill, double edge) {
    final path = Path()..addPolygon([for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1])], true);
    canvas.drawPath(path, Paint()..color = Color(0xFF000000 | fill));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..color = line(edge));
  }

  void lines(List<List<double>> all, double alpha, [double width = 1]) {
    final paint = Paint()
      ..color = line(alpha)
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    for (final l in all) {
      canvas.drawLine(Offset(l[0], l[1]), Offset(l[2], l[3]), paint);
    }
  }

  shape(_wallL, 0x151515, .22);
  shape(_wallR, 0x1B1B1B, .22);
  shape(_floor, 0x111111, .32);
  switch (room) {
    case Room.kitchen:
      lines(_grid, .13);
      shape([215.6, 202.9, 335.3, 272.0, 335.3, 228.8, 215.6, 159.7], 0x1B1B1B, .32);
      shape([367.1, 253.7, 335.3, 272.0, 335.3, 228.8, 367.1, 210.5], 0x242424, .32);
      shape([247.4, 141.4, 367.1, 210.5, 335.3, 228.8, 215.6, 159.7], 0x2C2C2C, .32);
      lines([
        [256.7, 226.7, 256.7, 183.5],
        [297.9, 250.4, 297.9, 207.2],
      ], .32);
    case Room.living:
      lines(_grid, .13);
      shape([183.8, 221.3, 292.3, 283.9, 210.0, 331.4, 101.5, 268.8], 0x191919, .18);
      shape([208.1, 194.3, 327.8, 263.4, 327.8, 235.3, 208.1, 166.2], 0x1B1B1B, .32);
      shape([355.9, 247.2, 327.8, 263.4, 327.8, 235.3, 355.9, 219.1], 0x242424, .32);
      shape([236.2, 150.0, 355.9, 219.1, 327.8, 235.3, 208.1, 166.2], 0x2C2C2C, .32);
      lines([
        [268.0, 228.8, 268.0, 200.8],
      ], .32);
      lines([
        [187.5, 249.4, 187.5, 219.1],
        [236.2, 277.4, 236.2, 247.2],
        [150.1, 271.0, 150.1, 240.7],
        [198.7, 299.0, 198.7, 268.8],
      ], .44, 1.4);
      shape([142.6, 240.7, 198.7, 273.1, 198.7, 267.7, 142.6, 235.3], 0x1B1B1B, .32);
      shape([243.6, 247.2, 198.7, 273.1, 198.7, 267.7, 243.6, 241.8], 0x242424, .32);
      shape([187.5, 209.4, 243.6, 241.8, 198.7, 267.7, 142.6, 235.3], 0x2C2C2C, .32);
    case Room.parking:
      lines([
        [193.1, 161.9, 28.5, 256.9],
        [245.5, 192.1, 80.9, 287.2],
        [344.6, 249.4, 180.0, 344.4],
        [245.5, 192.1, 344.6, 249.4],
      ], .32, 2);
    case Room.papers:
      lines(_grid, .13);
      // where the first paper would hang
      if (empty) {
        lines([
          [314.7, 182.4, 363.4, 210.5],
          [363.4, 210.5, 363.4, 137.0],
          [363.4, 137.0, 314.7, 109.0],
          [314.7, 109.0, 314.7, 182.4],
        ], .22);
      }
      lines([
        [187.5, 240.7, 187.5, 214.8],
        [239.9, 271.0, 239.9, 245.0],
        [150.1, 262.3, 150.1, 236.4],
        [202.5, 292.6, 202.5, 266.6],
      ], .44, 1.4);
      shape([142.6, 236.4, 202.5, 271.0, 202.5, 265.6, 142.6, 231.0], 0x1B1B1B, .32);
      shape([247.4, 245.0, 202.5, 271.0, 202.5, 265.6, 247.4, 239.6], 0x242424, .32);
      shape([187.5, 205.1, 247.4, 239.6, 202.5, 265.6, 142.6, 231.0], 0x2C2C2C, .32);
  }
}

/// A room you can tap: the picked object lifts, turns once and gets its name tag.
class RoomScene extends StatefulWidget {
  const RoomScene({
    super.key,
    required this.room,
    required this.placed,
    required this.states,
    required this.selected,
    required this.accent,
    required this.onPick,
  });

  final Room room;
  final List<Placed> placed;
  final Map<int, ItemState> states;
  final int? selected;
  final Color accent;
  final ValueChanged<Standing> onPick;

  @override
  State<RoomScene> createState() => _RoomSceneState();
}

class _RoomSceneState extends State<RoomScene> with TickerProviderStateMixin {
  late final _drop = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  Map<int, Rect> _boxes = {};
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _enter();
    }
  }

  void _enter() {
    if (MediaQuery.of(context).disableAnimations) {
      _drop.value = 1;
    } else {
      _drop.forward(from: 0);
    }
  }

  void _measure() => _boxes = {for (final p in widget.placed) p.item.id!: boxOfPlaced(p)};

  @override
  void didUpdateWidget(RoomScene old) {
    super.didUpdateWidget(old);
    _measure();
    if (old.room != widget.room) {
      _spin.value = 1;
      _enter();
    } else if (old.selected != widget.selected && !MediaQuery.of(context).disableAnimations) {
      _spin.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _drop.dispose();
    _spin.dispose();
    super.dispose();
  }

  /// The object under a tap: the smallest box that holds the point, with room for fingers.
  Standing? _hit(Offset at) {
    Standing? best;
    var size = double.infinity;
    for (final p in widget.placed) {
      var box = _boxes[p.item.id]!;
      box = Rect.fromCenter(center: box.center, width: math.max(box.width, 48), height: math.max(box.height, 48));
      if (box.contains(at) && box.width * box.height < size) {
        best = p.item;
        size = box.width * box.height;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final picked = widget.placed.where((p) => p.item.id == widget.selected).firstOrNull;
    return AspectRatio(
      aspectRatio: roomSize.width / roomSize.height,
      child: LayoutBuilder(builder: (context, limits) {
        final scale = limits.maxWidth / roomSize.width;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) {
                final item = _hit(d.localPosition / scale);
                if (item != null) widget.onPick(item);
              },
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: RoomPainter(
                    room: widget.room,
                    placed: widget.placed,
                    states: widget.states,
                    selected: widget.selected,
                    accent: widget.accent,
                    spin: _spin,
                    drop: _drop,
                    pixelRatio: MediaQuery.devicePixelRatioOf(context),
                  ),
                ),
              ),
            ),
          ),
          // one spoken button for each object
          for (final p in widget.placed)
            Positioned.fromRect(
              rect: Rect.fromLTRB(_boxes[p.item.id]!.left * scale, _boxes[p.item.id]!.top * scale,
                  _boxes[p.item.id]!.right * scale, _boxes[p.item.id]!.bottom * scale),
              child: IgnorePointer(
                child: Semantics(
                  button: true,
                  selected: p.item.id == widget.selected,
                  label: '${p.item.name}, ${widget.states[p.item.id]!.verdict}'
                      '${p.group.length > 1 ? ', one of ${p.group.length}' : ''}',
                  onTap: () => widget.onPick(p.item),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          for (final p in widget.placed)
            if (p.group.length > 1) _count(p, scale),
          if (picked != null) _tag(picked, scale),
        ]);
      }),
    );
  }

  /// "×3" at the foot of an object that stands for several. In the accent when one of
  /// those not on show ends soon.
  Widget _count(Placed p, double scale) {
    final box = _boxes[p.item.id]!;
    final soon = p.group.any((i) => i.id != p.item.id && widget.states[i.id]!.status == Status.expiring);
    return Positioned(
      // a room squeezed very small leaves no space to choose within
      left: (box.right * scale - 8).clamp(0.0, math.max<double>(0, roomSize.width * scale - 30)),
      top: box.bottom * scale - 12,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Container(
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: ShapeDecoration(
                color: soon ? widget.accent : panel, shape: squircle(rMini, side: soon ? null : line(.4))),
            child: Center(
              widthFactor: 1,
              child: Text('×${p.group.length}',
                  textScaler: TextScaler.noScaling,
                  style: body(11, weight: FontWeight.w700, color: soon ? black : white)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tag(Placed p, double scale) {
    final box = _boxes[p.item.id]!;
    final style = body(12, weight: FontWeight.w700, color: black);
    final text = TextPainter(
      text: TextSpan(text: p.item.name, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout(maxWidth: 160);
    final width = text.width + 20, height = text.height + 12;
    text.dispose();
    final left = (box.center.dx * scale - width / 2).clamp(6.0, math.max<double>(6, roomSize.width * scale - width - 6));
    final top = math.max(0.0, (box.top - 9) * scale - height);
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      left: left,
      top: top,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 182),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: ShapeDecoration(color: white, shape: squircle(rMini + 2)),
            child: Text(p.item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
        ),
      ),
    );
  }
}
