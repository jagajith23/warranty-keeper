/// Placing models in an isometric view, sorting them back to front and painting them.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'kit.dart';
import 'models.dart';

const ck = 0.8660254037844386; // cos 30°

/// Light comes from above and a little to the front.
final _light = const V(.25, .7, 1).unit;

typedef Rgb = (double, double, double);

Rgb rgbOf(ui.Color c) => (c.r * 255, c.g * 255, c.b * 255);

const _fixed = <Mat, Rgb>{
  Mat.dark: (46, 46, 50),
  Mat.chrome: (214, 214, 220),
  Mat.glass: (20, 20, 24),
  Mat.smoke: (92, 94, 100),
  Mat.tyre: (52, 52, 56),
  Mat.lamp: (255, 255, 255),
};

/// Where the room's corner sits on the canvas, and how many pixels one unit is.
class IsoView {
  const IsoView(this.x, this.y, this.u);
  final double x, y, u;

  ui.Offset project(V p) => ui.Offset(x + (p.x - p.y) * ck * u, y + (p.x + p.y) * .5 * u - p.z * u);
}

final _sizes = <String, Box3>{};

Box3 sizeOf(String name) => _sizes[name] ??= Box3.of(models[name]!().expand((p) => p.faces.expand((f) => f.p)));

/// Make [name] turn about the same middle as another model.
void sizeOfAs(String name, Box3 size) => _sizes[name] = size;

/// Turn a model about its own middle, then set its back corner down at [at].
List<Part> place(String name, V at, {double base = 0, double spin = 0, double lift = 0, double scale = 1}) {
  final parts = models[name]!();
  final b = sizeOf(name);
  final mx = (b.min.x + b.max.x) / 2, my = (b.min.y + b.max.y) / 2;
  final a = base + spin;
  final cosA = math.cos(a), sinA = math.sin(a);
  final quarter = math.sin(base).abs() > .5;
  final hx = scale * (quarter ? b.max.y - b.min.y : b.max.x - b.min.x) / 2;
  final hy = scale * (quarter ? b.max.x - b.min.x : b.max.y - b.min.y) / 2;
  V move(V p) {
    final x = (p.x - mx) * scale, y = (p.y - my) * scale;
    return V(x * cosA - y * sinA + at.x + hx, x * sinA + y * cosA + at.y + hy, (p.z - b.min.z) * scale + at.z + lift);
  }

  V rot(V n) => V(n.x * cosA - n.y * sinA, n.x * sinA + n.y * cosA, n.z);
  for (final part in parts) {
    for (final f in part.faces) {
      f.p = [for (final p in f.p) move(p)];
      f.n = rot(f.n);
      if (f.n1 != null) {
        f.n1 = rot(f.n1!);
        f.n2 = rot(f.n2!);
      }
    }
    part.ax = rot(part.ax);
    for (final d in part.details) {
      d.p = [for (final p in d.p) move(p)];
      d.n = rot(d.n);
    }
    part.bounds = Box3.of(part.faces.expand((f) => f.p));
  }
  return parts;
}

Box3 wholeBox(List<Part> parts) => Box3.of([for (final p in parts) ...[p.bounds.min, p.bounds.max]]);

/// Which of two boxes is painted first: find an axis that separates them (height first).
List<T> ordered<T>(List<T> items, Box3 Function(T) boxOf) {
  final boxes = [for (final i in items) boxOf(i)];
  final after = [for (final _ in items) <int>[]];
  final waits = List.filled(items.length, 0);
  int rel(Box3 a, Box3 b) {
    for (final k in const [2, 0, 1]) {
      if (a.max[k] <= b.min[k] + .02) return 1;
      if (b.max[k] <= a.min[k] + .02) return -1;
    }
    double mid(Box3 c) => c.min.x + c.max.x + c.min.y + c.max.y + c.min.z + c.max.z;
    return mid(a) <= mid(b) ? 1 : -1;
  }

  final flat = [
    for (final b in boxes)
      (
        l: (b.min.x - b.max.y) * ck,
        r: (b.max.x - b.min.y) * ck,
        t: (b.min.x + b.min.y) / 2 - b.max.z,
        u: (b.max.x + b.max.y) / 2 - b.min.z,
      )
  ];
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      final p = flat[i], q = flat[j];
      if (p.r <= q.l || q.r <= p.l || p.u <= q.t || q.u <= p.t) continue;
      final first = rel(boxes[i], boxes[j]) > 0 ? i : j;
      final second = first == i ? j : i;
      after[first].add(second);
      waits[second]++;
    }
  }
  final out = <T>[];
  final done = List.filled(items.length, false);
  while (out.length < items.length) {
    var n = -1;
    for (var i = 0; i < items.length; i++) {
      if (!done[i] && waits[i] == 0) {
        n = i;
        break;
      }
    }
    if (n < 0) n = done.indexOf(false);
    done[n] = true;
    out.add(items[n]);
    for (final z in after[n]) {
      waits[z]--;
    }
  }
  return out;
}

bool _seen(V n) => n.x + n.y + n.z > .01;

ui.Color _tone(Rgb c, V n, [double k = 1]) {
  final f = (.42 + .72 * math.max(0, n.x * _light.x + n.y * _light.y + n.z * _light.z)) * k;
  int ch(double v) => math.min(255, (v * f).round());
  return ui.Color.fromARGB(255, ch(c.$1), ch(c.$2), ch(c.$3));
}

ui.Color _dimmed(ui.Color c, double a) => ui.Color.from(alpha: 1, red: c.r * (1 - a), green: c.g * (1 - a), blue: c.b * (1 - a));

ui.Path _path(List<ui.Offset> q) => ui.Path()..addPolygon(q, true);

void paintParts(ui.Canvas canvas, List<Part> parts, Rgb bodyColour, IsoView view) {
  Rgb colour(Mat m) => m == Mat.body
      ? bodyColour
      : m == Mat.tape
          ? (bodyColour.$1 * .72, bodyColour.$2 * .72, bodyColour.$3 * .72)
          : _fixed[m]!;

  for (final part in ordered<Part>(parts, (p) => p.bounds)) {
    // Walls go down in one batch, furthest first, with the colour set at each corner.
    final walls = [
      for (final f in part.faces)
        if (f.n1 != null && _seen(f.n)) (f: f, d: f.p[0].x + f.p[0].y + f.p[0].z + f.p[2].x + f.p[2].y + f.p[2].z)
    ]..sort((a, b) => a.d.compareTo(b.d));
    if (walls.isNotEmpty) {
      final at = Float32List(walls.length * 12);
      final tint = Int32List(walls.length * 6);
      final quads = [for (final w in walls) [for (final p in w.f.p) view.project(p)]];
      var top = double.infinity, bottom = -double.infinity;
      for (final q in quads) {
        for (final p in q) {
          if (p.dy < top) top = p.dy;
          if (p.dy > bottom) bottom = p.dy;
        }
      }
      // a soft fall of light down the upright sides
      final shade = part.axis == 2 && bottom - top > 10;
      for (var i = 0; i < walls.length; i++) {
        final f = walls[i].f, q = quads[i], rgb = colour(f.m);
        final c1 = _tone(rgb, f.n1!), c2 = _tone(rgb, f.n2!);
        // rounded edges blend from one ring to the next, upright walls side to side
        final corner = f.across ? [c1, c1, c2, c2] : [c1, c2, c2, c1];
        final shaded = [
          for (var k = 0; k < 4; k++)
            shade
                ? _dimmed(corner[k], .22 * (((q[k].dy - top) / (bottom - top) - .3) / .7).clamp(0, 1)).toARGB32()
                : corner[k].toARGB32()
        ];
        var v = i * 6;
        for (final k in const [0, 1, 2, 0, 2, 3]) {
          at[v * 2] = q[k].dx;
          at[v * 2 + 1] = q[k].dy;
          tint[v] = shaded[k];
          v++;
        }
      }
      canvas.drawVertices(
        ui.Vertices.raw(ui.VertexMode.triangles, at, colors: tint),
        ui.BlendMode.dst,
        ui.Paint(),
      );
    }
    for (final f in part.faces) {
      if (f.n1 != null || !_seen(f.n)) continue;
      final q = [for (final p in f.p) view.project(p)];
      final rgb = colour(f.m);
      final path = _path(q);
      final b = path.getBounds();
      final paint = ui.Paint()
        ..shader = ui.Gradient.linear(b.topLeft, b.bottomRight + const ui.Offset(.01, .01), [_tone(rgb, f.n, 1.04), _tone(rgb, f.n, .95)]);
      canvas.drawPath(path, paint);
      canvas.drawPath(
        path,
        paint
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = .6
          ..strokeJoin = ui.StrokeJoin.round,
      );
    }
    for (final d in part.details) {
      if (!_seen(d.n)) continue;
      final fill = d.m == Mat.shine
          ? const ui.Color(0x1CFFFFFF)
          : d.m == Mat.lamp
              ? const ui.Color(0xFFFFFFFF)
              : _tone(colour(d.m), d.n);
      canvas.drawPath(_path([for (final p in d.p) view.project(p)]), ui.Paint()..color = fill);
    }
  }
}

/// One model centred in a space of [size], as large as fits (up to [cap] pixels a unit).
void paintPortrait(ui.Canvas canvas, ui.Size size, String name, Rgb colour, {double spin = 0, double cap = 60}) {
  final b = sizeOf(name);
  final wide = b.max.x - b.min.x, deep = b.max.y - b.min.y, tall = b.max.z - b.min.z;
  final r = math.sqrt(wide * wide + deep * deep) / 2;
  final u = [cap, size.width / (2.45 * r + .3), size.height / (1.42 * r + tall + .2)].reduce(math.min);
  final parts = place(name, V(-wide / 2, -deep / 2, -tall / 2), spin: spin);
  paintParts(canvas, parts, colour, IsoView(size.width / 2, size.height / 2, u));
}
