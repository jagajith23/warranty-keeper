/// The model library. Each entry builds a fresh set of parts.
library;

import 'kit.dart';

/// A policy as a sheet of paper with a folded corner, marked for what it covers.
Part _paper(List<(List<V>, Mat)> mark) {
  final sheet = extrude(
      1, soft(poly([(0, 0), (2.6, 0), (2.6, 2.7), (1.9, 3.4), (0, 3.4)]), .16), 0, .1, Mat.body, .03, true);
  front(sheet, .1, poly([(1.9, 3.4), (1.9, 2.7), (2.6, 2.7)]), Mat.tape);
  for (final (shape, material) in mark) {
    front(sheet, .1, shape, material);
  }
  front(sheet, .1, rect(.45, 2.15, 1.05, 1.19), Mat.dark);
  front(sheet, .1, rect(.45, 1.65, .6, .74), Mat.dark);
  return sheet;
}

final Map<String, List<Part> Function()> models = {
  'paperHealth': () => [
        _paper([(rect(1.16, 1.44, 1.75, 2.75), Mat.dark), (rect(.8, 1.8, 2.11, 2.39), Mat.dark)])
      ],
  'paperVehicle': () => [
        _paper([
          (poly([(.84, 2.3), (1.04, 2.74), (1.56, 2.74), (1.8, 2.3)]), Mat.dark),
          (rect(.55, 2.05, 1.98, 2.36), Mat.dark),
          (circle(.9, 1.94, .17), Mat.dark),
          (circle(1.7, 1.94, .17), Mat.dark),
        ])
      ],
  'paperDevice': () => [
        _paper([(soft(rect(.92, 1.68, 1.6, 2.9), .16), Mat.dark), (rect(1.02, 1.58, 1.84, 2.72), Mat.body)])
      ],
  'paperOther': () => [
        _paper([(poly([(.8, 2.75), (1.8, 2.75), (1.8, 2.15), (1.3, 1.65), (.8, 2.15)]), Mat.dark)])
      ],
  'fridge': () {
    final b = box(0, 0, 0, 2.1, 1.7, 4.7, Mat.body, .3, .18);
    front(b, 1.7, rect(.24, 1.86, 3.08, 3.13), Mat.dark);
    return [b, box(1.6, 1.7, 3.4, .15, .15, .85, Mat.chrome, .05), box(1.6, 1.7, 1.55, .15, .15, 1.2, Mat.chrome, .05)];
  },
  'washer': () {
    final b = box(0, 0, 0, 1.75, 2.1, 2.4, Mat.body, .24, .13);
    side(b, 1.75, rect(.2, 1.9, 1.98, 2.26), Mat.dark);
    side(b, 1.75, circle(1.05, 1.03, .72), Mat.chrome);
    side(b, 1.75, circle(1.05, 1.03, .56), Mat.glass);
    side(b, 1.75, circle(.86, 1.22, .16), Mat.shine);
    side(b, 1.75, circle(.5, 2.12, .09), Mat.chrome);
    return [b];
  },
  'mixer': () {
    final base = box(0, 0, 0, 1.4, 1.1, .75, Mat.body, .4, .18);
    front(base, 1.1, circle(.7, .36, .18), Mat.dark);
    return [
      base,
      drum(.7, .55, .75, .4, 1.15, Mat.smoke),
      drum(.7, .55, 1.9, .46, .2, Mat.body),
      drum(.7, .55, 2.1, .15, .14, Mat.dark),
      box(1.1, .45, 1.0, .2, .2, .75, Mat.dark, .06),
    ];
  },
  'fryer': () {
    final b = box(0, 0, 0, 1.7, 1.5, 1.6, Mat.body, .45, .16);
    front(b, 1.5, rect(.36, 1.34, .9, .94), Mat.dark);
    front(b, 1.5, circle(.85, 1.22, .13), Mat.dark);
    final rim = box(.12, .11, 1.5, 1.46, 1.28, .32, Mat.body, .44, .22);
    final lid = box(.3, .26, 1.7, 1.1, .98, .16, Mat.body, .4, .1);
    roof(lid, 1.86, circle(.85, .75, .3), Mat.dark);
    return [b, rim, lid, box(.6, 1.5, .42, .5, .62, .2, Mat.dark, .09)];
  },
  'microwave': () {
    final b = box(0, 0, 0, 2.4, 1.4, 1.4, Mat.body, .22, .13);
    front(b, 1.4, rect(.18, 1.72, .2, 1.2), Mat.glass);
    front(b, 1.4, poly([(.35, .3), (.75, .3), (1.25, 1.1), (.85, 1.1)]), Mat.shine);
    front(b, 1.4, circle(2.07, .95, .16), Mat.chrome);
    front(b, 1.4, circle(2.07, .45, .16), Mat.chrome);
    return [b];
  },
  'purifier': () {
    final b = box(0, 0, 0, 1.4, .6, 2.1, Mat.body, .26, .16);
    front(b, .6, rect(.2, 1.2, .95, 1.85), Mat.smoke);
    front(b, .6, circle(.7, .55, .08), Mat.dark);
    return [b, box(.6, .6, .42, .2, .36, .14, Mat.chrome, .04), box(.65, .84, .18, .1, .1, .24, Mat.chrome)];
  },
  'tv': () {
    final b = box(0, 0, 0, 4.4, .22, 2.6, Mat.body, .08, .05);
    front(b, .22, rect(.12, 4.28, .12, 2.48), Mat.glass);
    front(b, .22, poly([(.5, .12), (1.5, .12), (3.0, 2.48), (2.0, 2.48)]), Mat.shine);
    return [b];
  },
  'soundbar': () {
    final b = box(0, 0, 0, 3.8, .55, .55, Mat.body, .27, .1);
    front(b, .55, rect(.85, 2.95, .12, .43), Mat.dark);
    front(b, .55, circle(.45, .27, .19), Mat.dark);
    front(b, .55, circle(3.35, .27, .19), Mat.dark);
    return [b];
  },
  'ac': () {
    final b = box(0, 0, 0, .85, 3.6, 1.15, Mat.body, .38, .28);
    side(b, .85, rect(.3, 3.3, .14, .4), Mat.dark);
    side(b, .85, rect(.3, 3.3, .56, .61), Mat.dark);
    side(b, .85, circle(3.1, .85, .07), Mat.glass);
    return [b];
  },
  'phone': () {
    final b = box(0, 0, 0, .9, 1.5, .2, Mat.body, .2, .06);
    roof(b, .2, rect(.08, .82, .08, 1.42), Mat.glass);
    roof(b, .2, poly([(.08, .5), (.82, 1.1), (.82, 1.42), (.08, .85)]), Mat.shine);
    return [b];
  },
  'laptop': () {
    final base = box(0, 0, 0, 2.4, 1.7, .16, Mat.body, .14, .05);
    final lid = box(0, 0, .16, 2.4, .14, 1.66, Mat.body, .06, .04);
    roof(base, .16, rect(.25, 2.15, .4, 1.1), Mat.dark);
    roof(base, .16, rect(.9, 1.5, 1.22, 1.55), Mat.chrome);
    front(lid, .14, rect(.12, 2.28, .28, 1.7), Mat.glass);
    front(lid, .14, poly([(.4, .28), (1.0, .28), (1.7, 1.7), (1.1, 1.7)]), Mat.shine);
    return [base, lid];
  },
  'carton': () {
    final b = box(0, 0, 0, 2, 2, 1.7, Mat.body, .14, .11);
    roof(b, 1.7, rect(.75, 1.25, .11, 1.89), Mat.tape);
    front(b, 2, rect(.75, 1.25, 1.15, 1.59), Mat.tape);
    return [b];
  },
  'car': () {
    final shell = extrude(
      0,
      soft(poly([(0, .7), (6.4, .7), (6.4, 1.6), (5.8, 1.9), (4.5, 2.0), (3.7, 3.2), (1.5, 3.2), (.5, 2.12), (0, 1.95)]), .55),
      0,
      2.8,
      Mat.body,
      .2,
      true,
    );
    final glass = poly([(1.68, 2.15), (4.18, 2.15), (3.56, 2.98), (1.8, 2.98)]);
    side(shell, 2.8, glass, Mat.glass);
    on(shell, const V(-1, 0, 0), [for (final p in glass) V(0, p.x, p.y)], Mat.glass);
    side(shell, 2.8, rect(2.9, 3.0, .95, 3.0), Mat.dark);
    void pane(double y0, double z0, double y1, double z1) {
      var n = V(0, (z1 - z0).abs(), (y1 - y0).abs()).unit;
      if (y1 < 2) n = V(n.x, -n.y, n.z);
      V at(double t, double x) => V(x, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t);
      on(shell, n, [at(.22, .28), at(.22, 2.52), at(.8, 2.52), at(.8, .28)], Mat.glass);
    }

    pane(4.5, 2.0, 3.7, 3.2);
    pane(.5, 2.1, 1.5, 3.2);
    front(shell, 6.4, rect(.25, .85, 1.12, 1.38), Mat.lamp);
    front(shell, 6.4, rect(1.95, 2.55, 1.12, 1.38), Mat.lamp);
    for (final (a, b) in [(.25, .75), (2.05, 2.55)]) {
      on(shell, const V(0, -1, 0), [for (final p in rect(a, b, 1.3, 1.62)) V(p.x, 0, p.y)], Mat.dark);
    }
    final parts = [shell];
    for (final x in [-.2, 2.72]) {
      for (final y in [1.35, 5.1]) {
        final w = wheel(x, y, .75, .75, .28, Mat.tyre);
        final out = x < 0 ? x : x + .28;
        on(w, V(x < 0 ? -1 : 1, 0, 0), [for (final p in circle(y, .75, .38)) V(out, p.x, p.y)], Mat.chrome);
        parts.add(w);
      }
    }
    return parts;
  },
  'scooter': () {
    Part tyre(double y) {
      final w = wheel(-.16, y, .68, .68, .32, Mat.tyre);
      for (final s in [1.0, -1.0]) {
        on(w, V(s, 0, 0), [for (final p in circle(y, .68, .24)) V(.16 * s, p.x, p.y)], Mat.chrome);
      }
      return w;
    }

    return [
      tyre(3.0),
      tyre(.7),
      extrude(0, soft(poly([(1.05, .9), (2.25, .9), (2.7, 1.45), (3.65, 1.3), (3.45, 2.15), (2.05, 2.15), (1.75, 1.3), (1.3, 1.3)]), .34), -.3, .3, Mat.body, .18, true),
      box(-.27, 2.1, 2.13, .54, 1.25, .26, Mat.dark, .26, .13),
      extrude(0, soft(poly([(.62, 1.2), (.86, 1.2), (1.36, 2.95), (1.12, 2.95)]), .1), -.08, .08, Mat.body, .07, true),
      box(-.55, 1.12, 2.92, 1.1, .2, .16, Mat.dark, .07),
    ];
  },
  // the fridge again, with door detail that only reads when it is large
  'fridgeBig': () {
    final parts = models['fridge']!(), b = parts[0];
    front(b, 1.7, rect(.05, 2.05, 3.04, 3.15), Mat.dark); // gap between the two doors
    front(b, 1.7, rect(.34, .92, 4.14, 4.3), Mat.smoke); // maker's badge
    front(b, 1.7, rect(.26, 1.84, .14, .34), Mat.dark); // kick plate
    side(b, 2.1, rect(1.43, 1.48, .18, 4.52), Mat.smoke); // edge of the doors
    on(b, const V(0, -1, 0), const [V(.22, 0, .16), V(1.88, 0, .16), V(1.88, 0, 1.2), V(.22, 0, 1.2)], Mat.smoke);
    parts[2] = box(1.6, 1.7, 1.92, .15, .15, .95, Mat.chrome, .05); // shorter lower handle
    return parts;
  },
  // the same with its compressor, which moves and turns along with it
  'fridgeFull': () => [
        ...models['fridgeBig']!(),
        box(.5, -.14, .16, 1.1, .58, .56, Mat.body, .27, .2),
        drum(1.05, .12, .72, .16, .14, Mat.body, .05),
      ],
};
