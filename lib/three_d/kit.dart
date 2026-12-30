/// A tiny 3D kit: smooth outlines pulled into solids with rounded edges.
/// No engine and no model files; every object is a few dozen lines of shapes.
library;

import 'dart:math' as math;

class V {
  const V(this.x, this.y, [this.z = 0]);
  final double x, y, z;

  double operator [](int k) => k == 0 ? x : (k == 1 ? y : z);
  V operator +(V o) => V(x + o.x, y + o.y, z + o.z);
  V operator -(V o) => V(x - o.x, y - o.y, z - o.z);
  V operator *(double s) => V(x * s, y * s, z * s);
  double get length => math.sqrt(x * x + y * y + z * z);
  V get unit {
    final n = length;
    return n == 0 ? this : this * (1 / n);
  }
}

/// What a face is made of. `body` takes the item's colour; the rest never change.
enum Mat { body, tape, dark, chrome, glass, smoke, tyre, lamp, shine }

class Face {
  Face(this.p, this.n, this.m, {this.n1, this.n2, this.across = false});
  List<V> p;
  V n;
  V? n1, n2;

  /// Walls only: true where the colour blends from one ring to the next.
  bool across;
  final Mat m;
}

/// A flat shape painted on a face; it shows only while that face points at you.
class Detail {
  Detail(this.p, this.n, this.m);
  List<V> p;
  V n;
  final Mat m;
}

class Box3 {
  const Box3(this.min, this.max);
  final V min, max;

  static Box3 of(Iterable<V> pts) {
    var x0 = double.infinity, y0 = double.infinity, z0 = double.infinity;
    var x1 = -double.infinity, y1 = -double.infinity, z1 = -double.infinity;
    for (final p in pts) {
      if (p.x < x0) x0 = p.x;
      if (p.y < y0) y0 = p.y;
      if (p.z < z0) z0 = p.z;
      if (p.x > x1) x1 = p.x;
      if (p.y > y1) y1 = p.y;
      if (p.z > z1) z1 = p.z;
    }
    return Box3(V(x0, y0, z0), V(x1, y1, z1));
  }

  Box3 raised(double by) => Box3(V(min.x, min.y, min.z + by), V(max.x, max.y, max.z + by));
}

class Part {
  Part(this.faces, this.ax, this.axis) : bounds = const Box3(V(0, 0), V(0, 0));
  final List<Face> faces;
  final List<Detail> details = [];

  /// The direction the outline was pulled.
  V ax;
  final int axis;
  Box3 bounds;
}

/// An outline or face point list: round every corner of a closed shape.
List<V> soft(List<V> pts, double r) {
  final out = <V>[];
  for (var i = 0; i < pts.length; i++) {
    final p = pts[i];
    V toward(V q) {
      var len = (q - p).length;
      if (len == 0) len = 1;
      return p + (q - p) * math.min(r / len, .5);
    }

    final s = toward(pts[(i + pts.length - 1) % pts.length]);
    final e = toward(pts[(i + 1) % pts.length]);
    for (var j = 0; j <= 8; j++) {
      final t = j / 8;
      out.add(s * ((1 - t) * (1 - t)) + p * (2 * (1 - t) * t) + e * (t * t));
    }
  }
  return _distinct(out);
}

List<V> _distinct(List<V> pts) => [
      for (var i = 0; i < pts.length; i++)
        if ((pts[i] - pts[(i + pts.length - 1) % pts.length]).length > 1e-4) pts[i]
    ];

double _area(List<V> q) {
  var s = 0.0;
  for (var i = 0; i < q.length; i++) {
    final r = q[(i + 1) % q.length];
    s += q[i].x * r.y - r.x * q[i].y;
  }
  return s;
}

class _Ring {
  _Ring(this.h, this.pts, this.c, this.s);
  final double h;
  final List<V> pts;
  final double c, s;
}

/// Pull a smooth outline along one axis (0 = x, 1 = y, 2 = z) from [a] to [b], rounding
/// the far edge, and the near one too when [both].
Part extrude(int axis, List<V> outline, double a, double b, Mat m, [double e = 0, bool both = false]) {
  V put(double px, double py, double k) => switch (axis) {
        0 => V(k, px, py),
        1 => V(px, k, py),
        _ => V(px, py, k),
      };
  final s = _area(outline) > 0 ? 1.0 : -1.0;
  final count = outline.length;
  final edge = [
    for (var i = 0; i < count; i++)
      () {
        final p = outline[i], q = outline[(i + 1) % count];
        return V(s * (q.y - p.y), -s * (q.x - p.x)).unit;
      }()
  ];
  final vn = [for (var i = 0; i < count; i++) (edge[i] + edge[(i + count - 1) % count]).unit];
  final bev = math.min(e, (b - a) / 2.2);
  const steps = 4;
  final rings = <_Ring>[];
  void ring(double mid, double t) {
    rings.add(_Ring(
      mid + bev * math.sin(t),
      [
        for (var i = 0; i < count; i++)
          V(outline[i].x - vn[i].x * bev * (1 - math.cos(t)), outline[i].y - vn[i].y * bev * (1 - math.cos(t)))
      ],
      math.cos(t),
      math.sin(t),
    ));
  }

  if (both) {
    for (var k = 0; k <= steps; k++) {
      ring(a + bev, (k / steps - 1) * math.pi / 2);
    }
  } else {
    rings.add(_Ring(a, outline, 1, 0));
  }
  for (var k = 0; k <= steps; k++) {
    ring(b - bev, k / steps * math.pi / 2);
  }

  final faces = <Face>[];
  for (var k = 1; k < rings.length; k++) {
    final r0 = rings[k - 1], r1 = rings[k];
    final c = (r0.c + r1.c) / 2, up = (r0.s + r1.s) / 2;
    final at = [for (final n in vn) put(n.x * c, n.y * c, up).unit];
    final bent = (r0.c - r1.c).abs() > 1e-6;
    V lat(int i, int j, _Ring r) => put((vn[i].x + vn[j].x) / 2 * r.c, (vn[i].y + vn[j].y) / 2 * r.c, r.s).unit;
    for (var i = 0; i < count; i++) {
      final j = (i + 1) % count;
      faces.add(Face(
        [
          put(r0.pts[i].x, r0.pts[i].y, r0.h),
          put(r0.pts[j].x, r0.pts[j].y, r0.h),
          put(r1.pts[j].x, r1.pts[j].y, r1.h),
          put(r1.pts[i].x, r1.pts[i].y, r1.h),
        ],
        (at[i] + at[j]).unit,
        m,
        n1: bent ? lat(i, j, r0) : at[i],
        n2: bent ? lat(i, j, r1) : at[j],
        across: bent,
      ));
    }
  }
  final cap = V(axis == 0 ? 1 : 0, axis == 1 ? 1 : 0, axis == 2 ? 1 : 0);
  faces.add(Face([for (final p in rings.last.pts) put(p.x, p.y, b)], cap, m));
  faces.add(Face([for (final p in rings.first.pts) put(p.x, p.y, a)], cap * -1, m));
  return Part(faces, cap, axis);
}

List<V> rounded(double x, double y, double w, double d, double r) {
  final q = math.min(r, math.min(w / 2, d / 2));
  final out = <V>[];
  for (final (cx, cy, from) in [
    (x + w - q, y + q, -90),
    (x + w - q, y + d - q, 0),
    (x + q, y + d - q, 90),
    (x + q, y + q, 180),
  ]) {
    for (var i = 0; i <= 18; i++) {
      final t = (from + i * 5) * math.pi / 180;
      out.add(V(cx + q * math.cos(t), cy + q * math.sin(t)));
    }
  }
  return _distinct(out);
}

List<V> circle(double cx, double cy, double r, [int n = 64]) =>
    [for (var i = 0; i < n; i++) V(cx + r * math.cos(i / n * math.pi * 2), cy + r * math.sin(i / n * math.pi * 2))];

List<V> poly(List<(double, double)> pts) => [for (final (a, b) in pts) V(a, b)];

List<V> rect(double a, double b, double c, double d) => [V(a, c), V(b, c), V(b, d), V(a, d)];

/// [r]: how round the corners are seen from above; [e]: how round the top edge is.
Part box(double x, double y, double z, double w, double d, double h, Mat m, [double r = 0, double? e]) {
  final k = e ?? math.min(w, math.min(d, h)) * .2;
  return extrude(2, rounded(x, y, w, d, math.max(r, k)), z, z + h, m, k);
}

Part drum(double cx, double cy, double z, double r, double h, Mat m, [double e = .06]) =>
    extrude(2, circle(cx, cy, r), z, z + h, m, e);

Part wheel(double x, double y, double z, double r, double len, Mat m) =>
    extrude(0, circle(y, z, r), x, x + len, m, .09, true);

/// Paint a detail on the face of [part] that points along [n].
Part on(Part part, V n, List<V> pts, Mat m) {
  part.details.add(Detail(pts.length > 12 ? pts : soft(pts, .07), n, m));
  return part;
}

Part front(Part part, double y, List<V> q, Mat m) =>
    on(part, const V(0, 1, 0), [for (final p in q) V(p.x, y, p.y)], m);
Part side(Part part, double x, List<V> q, Mat m) =>
    on(part, const V(1, 0, 0), [for (final p in q) V(x, p.x, p.y)], m);
Part roof(Part part, double z, List<V> q, Mat m) =>
    on(part, const V(0, 0, 1), [for (final p in q) V(p.x, p.y, z)], m);
