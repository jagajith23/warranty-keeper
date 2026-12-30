/// The fluffy buddy on Settings: balls of fur tufts, posed and turned every frame.
/// Its fur takes the chosen colour.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(390, 214);
const _ox = 195.0, _oy = 130.0, _gy = 201.0;
const _zoom = 1.17, _tau = math.pi * 2;
const _cell = 19.0, _tones = 14, _kinds = 3, _turns = 16, _depths = 96;

/// Park-Miller, so the buddy grows the same fur every time.
double Function() _seeded(int seed) {
  var s = seed;
  return () {
    s = (s * 16807) % 2147483647;
    return s / 2147483647;
  };
}

double _clamp(double v, double a, double b) => v < a ? a : (v > b ? b : v);
double _smooth(double a, double b, double x) {
  final t = _clamp((x - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
}

typedef _V = (double, double, double);
typedef _M = List<double>;

_V _norm(_V v) {
  var d = math.sqrt(v.$1 * v.$1 + v.$2 * v.$2 + v.$3 * v.$3);
  if (d == 0) d = 1;
  return (v.$1 / d, v.$2 / d, v.$3 / d);
}

_V _mix(_V a, _V b, double t) => (a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t, a.$3 + (b.$3 - a.$3) * t);
_M _mul(_M a, _M b) => [
      for (var r = 0; r < 3; r++)
        for (var c = 0; c < 3; c++) a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c]
    ];
_V _act(_M m, _V v) => (
      m[0] * v.$1 + m[1] * v.$2 + m[2] * v.$3,
      m[3] * v.$1 + m[4] * v.$2 + m[5] * v.$3,
      m[6] * v.$1 + m[7] * v.$2 + m[8] * v.$3,
    );
_M _turnX(double a) => [1, 0, 0, 0, math.cos(a), -math.sin(a), 0, math.sin(a), math.cos(a)];
_M _turnY(double a) => [math.cos(a), 0, math.sin(a), 0, 1, 0, -math.sin(a), 0, math.cos(a)];
_M _turnZ(double a) => [math.cos(a), -math.sin(a), 0, math.sin(a), math.cos(a), 0, 0, 0, 1];

// ---- shape: points spread evenly over an egg, each with the way it faces ----
Float32List _furPoints(int count, double rx, double ry, double rz, int seed, double egg) {
  final r = _seeded(seed);
  final out = Float32List(count * 8);
  final golden = math.pi * (3 - math.sqrt(5));
  for (var i = 0; i < count; i++) {
    final y = 1 - 2 * (i + .5) / count, q = math.sqrt(1 - y * y), a = i * golden + r() * .5;
    final x = math.cos(a) * q, z = math.sin(a) * q, wide = 1 + egg * y, lift = .985 + r() * .04;
    final n = _norm((x / rx, y / ry, z / rz));
    out.setAll(i * 8, [
      x * rx * wide * lift,
      y * ry * lift,
      z * rz * wide * lift,
      n.$1,
      n.$2,
      n.$3,
      (r() - .5) * .17,
      (r() * _kinds).floorToDouble(),
    ]);
  }
  return out;
}

const _bodyR = (60.0, 55.0, 54.0), _armR = (13.5, 26.0, 13.5), _footR = (18.5, 16.5, 21.0);

// ---- colour: the chosen colour, shaded, with frosted tips ----
Color Function(double) _ramp(Color colour) {
  final a = [colour.r * 255, colour.g * 255, colour.b * 255];
  final mean = (a[0] + a[1] + a[2]) / 3;
  final base = [for (final c in a) (c * .86 + mean * .14) * .95];
  Color rgb(List<double> c) => Color.fromARGB(255, c[0].round().clamp(0, 255), c[1].round().clamp(0, 255), c[2].round().clamp(0, 255));
  return (t) {
    if (t <= .62) {
      final u = math.max(0, t) / .62;
      return rgb([for (final c in base) c * (.3 + .7 * u)]);
    }
    final u = math.min(1, (t - .62) / .42);
    return rgb([for (final c in base) c + (255 - c) * u * .74]);
  };
}

/// Every tuft the model needs, drawn once per colour: 16 directions and one head-on, in 14 shades.
ui.Image _tuftSheet(Color Function(double) ramp, double k) {
  final recorder = ui.PictureRecorder();
  final g = Canvas(recorder);
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  for (var kind = 0; kind < _kinds; kind++) {
    for (var dir = 0; dir <= _turns; dir++) {
      final r = _seeded(101 + kind * 37 + dir * 7);
      final flat = dir == _turns;
      final low = Path(), high = Path();
      for (var i = 0; i < 11; i++) {
        final spread = flat ? r() * _tau : dir / _turns * _tau + (r() - .5) * 1.35;
        final from = r() * 2.6, at = r() * _tau;
        final len = flat ? 2 + r() * 2.8 : 4 + r() * 4.2;
        final x0 = math.cos(at) * from - (flat ? 0 : math.cos(dir / _turns * _tau) * 1.4);
        final y0 = math.sin(at) * from - (flat ? 0 : math.sin(dir / _turns * _tau) * 1.4);
        final bend = (r() - .5) * 1.8;
        final mx = x0 + math.cos(spread) * len * .55 - math.sin(spread) * bend;
        final my = y0 + math.sin(spread) * len * .55 + math.cos(spread) * bend;
        low
          ..moveTo(x0, y0)
          ..lineTo(mx, my);
        high
          ..moveTo(mx, my)
          ..lineTo(x0 + math.cos(spread) * len, y0 + math.sin(spread) * len);
      }
      for (var tone = 0; tone < _tones; tone++) {
        final t = tone / (_tones - 1);
        g.save();
        g.translate((dir * _cell + _cell / 2) * k, ((tone * _kinds + kind) * _cell + _cell / 2) * k);
        g.scale(k);
        g.drawPath(
            low,
            paint
              ..color = ramp(t * .92 - .04)
              ..strokeWidth = 1.25);
        g.drawPath(
            high,
            paint
              ..color = ramp(t * .92 + .2)
              ..strokeWidth = .65);
        g.restore();
      }
    }
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync(((_turns + 1) * _cell * k).ceil(), (_tones * _kinds * _cell * k).ceil());
  picture.dispose();
  return image;
}

ui.Image _grass(double k, int count, double spread, double tall, int seed, double base, bool soil) {
  final recorder = ui.PictureRecorder();
  final g = Canvas(recorder)..scale(k);
  final r = _seeded(seed);
  const greens = [Color(0xFF2F5E1E), Color(0xFF457F27), Color(0xFF5E9E31), Color(0xFF7DBC3F), Color(0xFFA3D655)];
  final blades = <(double, double, double, double, Color, double)>[];
  for (var i = 0; i < count; i++) {
    final off = (r() + r() + r() - 1.5) / 1.5;
    final x = 195 + off * spread, y = base + r() * 9 - off.abs() * 3;
    final h = tall * (.45 + r() * .75) * (1 - .5 * off.abs());
    final lean = (r() - .5) * 11 + off * 5;
    final green = greens[(r() * greens.length).floor()];
    blades.add((x, y, h, lean, green, 1 - math.pow(off.abs(), 2.2).toDouble()));
  }
  if (soil) {
    g.save();
    g.translate(195, base + 4);
    g.scale(1, .13);
    g.drawCircle(
        Offset.zero,
        spread,
        Paint()
          ..shader = ui.Gradient.radial(
              Offset.zero,
              spread * .92,
              const [Color(0xFF2C551B), Color(0xBF244617), Color(0x00244617)],
              const [.139, .673, 1]));
    g.restore();
  }
  blades.sort((a, b) => a.$2.compareTo(b.$2));
  for (final (x, y, h, lean, green, alpha) in blades) {
    g.drawPath(
        Path()
          ..moveTo(x - 1.2, y)
          ..quadraticBezierTo(x + lean * .2 - .6, y - h * .65, x + lean, y - h)
          ..quadraticBezierTo(x + lean * .3 + 1, y - h * .55, x + 1.2, y)
          ..close(),
        Paint()..color = green.withValues(alpha: math.max(0, alpha)));
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync((_size.width * k).ceil(), (_size.height * k).ceil());
  picture.dispose();
  return image;
}

// ---- the idle loop: wave, wink, hand to face, laugh, spin, glance, cheer ----
const _loop = 11.6;
const _starts = [0.0, 1.95, 3.0, 4.85, 5.7, 8.4];
double _env(double t, double from, double to, [double up = .28, double down = .32]) =>
    _smooth(from, from + up, t) * (1 - _smooth(to - down, to, t));
const _V _hang = (.6, .8, .06), _wave = (.86, -.5, .12), _peek = (.14, -.88, .46), _cheer = (.66, -.75, .06);

enum _Eye { open, joy, shut }

enum _Mouth { open, smirk, smile }

class _Pose {
  _Pose(this.yaw, this.roll, this.hop, this.squash, this.armR, this.armL, this.eyeL, this.eyeR, this.mouth);
  double yaw, roll, hop, squash;
  final ({_V dir, _V root}) armR, armL;
  final _Eye eyeL, eyeR;
  final _Mouth mouth;
}

_Pose _poseAt(double t) {
  final tau = ((t % _loop) + _loop) % _loop;
  final wave = _env(tau, 0, 1.75), peek = _env(tau, 3.0, 4.6, .4, .4), cheer = _env(tau, 8.4, 10.5, .35, .5);
  final spin = _smooth(5.72, 6.75, tau), laugh = _env(tau, 4.85, 5.75, .15, .2);
  final swing = math.sin(tau * _tau * 2.5) * .34 * wave, idle = math.sin(t * 1.9) * .05;
  ({_V dir, _V root}) arm(double side, double w, double p, double c) {
    _V d = (_hang.$1, _hang.$2 + idle, _hang.$3);
    final angle = math.atan2(_wave.$2, _wave.$1) + swing;
    d = _mix(d, (math.cos(angle), math.sin(angle), _wave.$3), w);
    d = _mix(d, _peek, p);
    d = _mix(d, _cheer, c);
    final out = math.sin(spin * math.pi) * .5;
    return (dir: _norm((d.$1 * side, d.$2 - out * .4, d.$3)), root: _mix((side * 54, 10, 3), (side * 50, -9, 22), p));
  }

  final joy = (tau > 4.95 && tau < 6.6) || (tau > 8.7 && tau < 10.25);
  final wink = tau > 2.05 && tau < 2.85;
  final blink = (t % 2.9) > 2.76 && !joy && !wink;
  final open = (tau > .12 && tau < 1.55) || joy;
  final u = _clamp((tau - 5.72) / 1.03, 0, 1);
  return _Pose(
    spin * _tau - .5 * _env(tau, 7.15, 8.35, .35, .35),
    .07 * wave - .14 * _env(tau, 1.95, 2.95) + .05 * peek + math.sin(t * .9) * .015,
    math.sin(u * math.pi) * 17 + laugh * math.sin(tau * 13).abs() * 5 + cheer * math.sin(tau * 8.5).abs() * 7,
    1 + .018 * math.sin(t * 2.4) - laugh * .035 * math.cos(tau * 26) - cheer * .03 * math.cos(tau * 17),
    arm(1, wave, peek, cheer),
    arm(-1, 0, 0, cheer),
    joy || wink ? _Eye.joy : (blink ? _Eye.shut : _Eye.open),
    joy ? _Eye.joy : (blink ? _Eye.shut : _Eye.open),
    open ? _Mouth.open : (wink ? _Mouth.smirk : _Mouth.smile),
  );
}

// ---- the face sits on the front of the egg and turns with it ----
_V _onBody(double az, double el, double out) {
  final x = math.cos(el) * math.sin(az), y = math.sin(el), z = math.cos(el) * math.cos(az), wide = 1 + .09 * y;
  return (x * _bodyR.$1 * wide * out, y * _bodyR.$2 * out, z * _bodyR.$3 * wide * out);
}

const _ink = Color(0xFF15171D);
Paint _stroke(double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = width
  ..color = _ink;

void _eye(Canvas g, _Eye state) {
  if (state == _Eye.joy) {
    g.drawPath(Path()..moveTo(-6.5, 2.2)..quadraticBezierTo(0, -6, 6.5, 2.2), _stroke(2.8));
    return;
  }
  if (state == _Eye.shut) {
    g.drawPath(Path()..moveTo(-6, 0)..quadraticBezierTo(0, 3.6, 6, 0), _stroke(2.4));
    return;
  }
  g.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 12.6, height: 15.8),
      Paint()
        ..shader = ui.Gradient.radial(const Offset(0, 0), 8.4,
            const [Color(0xFF2C3352), Color(0xFF11131B), Color(0xFF06070B)], const [0, .65, 1], TileMode.clamp, null, const Offset(-1, 2), 1));
  g.drawOval(Rect.fromCenter(center: const Offset(.2, 4.4), width: 7.6, height: 4), Paint()..color = const Color(0x667AA2FF));
  g.drawCircle(const Offset(-1.9, -3.1), 2.3, Paint()..color = const Color(0xFFFFFFFF));
  g.drawCircle(const Offset(2.3, 2), 1, Paint()..color = const Color(0xFFFFFFFF));
}

void _mouth(Canvas g, _Mouth shape) {
  if (shape == _Mouth.open) {
    g.scale(1.14);
    g.drawPath(
        Path()
          ..moveTo(-8, -2)
          ..quadraticBezierTo(0, 1, 8, -2)
          ..quadraticBezierTo(6.5, 10, 0, 10.4)
          ..quadraticBezierTo(-6.5, 10, -8, -2),
        Paint()..color = _ink);
    g.drawOval(Rect.fromCenter(center: const Offset(0, 6.6), width: 9.2, height: 5.4), Paint()..color = const Color(0xFFF07C8C));
  } else if (shape == _Mouth.smirk) {
    g.drawPath(Path()..moveTo(-7, 1)..quadraticBezierTo(1, 7, 8, -2), _stroke(2.8));
  } else {
    g.drawPath(Path()..moveTo(-6.5, 0)..quadraticBezierTo(0, 6.5, 6.5, 0), _stroke(2.8));
  }
}

/// Everything that depends on the colour and the screen.
class _Look {
  _Look(Color colour, this.k)
      : sheet = _tuftSheet(_ramp(colour), k * _zoom),
        core = [_ramp(colour)(.66), _ramp(colour)(.45), _ramp(colour)(.26)],
        // coral and pink fur need a deeper cheek to show
        cheek = colour.r > .95 && colour.g < .7 ? const Color(0xEDE43E70) : const Color(0xEDF4929C);
  final double k;
  final ui.Image sheet;
  final List<Color> core;
  final Color cheek;
  void dispose() => sheet.dispose();
}

class _Art {
  _Art(this.k)
      : back = _grass(k, 780, 156, 23, 5, 196, true),
        front = _grass(k, 420, 128, 11, 9, 205, false);
  final double k;
  final ui.Image back, front;
  final body = _furPoints(2300, 60, 55, 54, 11, .09);
  final arm = _furPoints(420, 13.5, 26, 13.5, 23, 0);
  final foot = _furPoints(430, 20, 14.5, 22, 47, 0);
  late final int most = (body.length + arm.length * 2 + foot.length * 2) ~/ 8;
  late final head = Int32List(_depths);
  late final next = Int32List(most);
  late final xs = Float32List(most);
  late final ys = Float32List(most);
  late final zs = Float32List(most);
  late final cells = Int32List(most);
  late final rst = Float32List(most * 4);
  late final src = Float32List(most * 4);
  void dispose() {
    back.dispose();
    front.dispose();
  }
}

typedef _Blob = ({int from, int to, double z, Offset at, double lean, double long, double short});

// ---- one frame ----
void _draw(Canvas g, _Art art, _Look look, _Pose pose) {
  final full = Rect.fromLTWH(0, 0, _size.width, _size.height);
  void image(ui.Image i) => g.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), full, Paint()..filterQuality = FilterQuality.medium);
  image(art.back);
  g.save();
  g.translate(195 * (1 - _zoom), _gy * (1 - _zoom));
  g.scale(_zoom);

  final low = 1 - math.min(1, pose.hop / 34);
  g.save();
  g.translate(195, _gy + 1);
  g.scale(1, .15);
  g.drawCircle(
      Offset.zero,
      82,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 68 + 12.0 * low,
            [Color.fromRGBO(0, 0, 0, .7 * low + .18), const Color(0x00000000)], const [.05, 1]));
  g.restore();

  final xs = art.xs, ys = art.ys, zs = art.zs, cells = art.cells;
  var n = 0;

  // the whole model: squash, then turn, lean, and tip a little toward the viewer
  final sq = pose.squash, sideways = 1 / math.sqrt(sq), oy = _oy - pose.hop + (1 - sq) * 50;
  final world = _mul(_turnX(-.1), _mul(_turnZ(pose.roll), _turnY(pose.yaw)));
  final whole = _mul(world, [sideways, 0, 0, 0, sq, 0, 0, 0, sideways]);
  double see(double z) => 1 + z / 900;

  _Blob part(Float32List pts, _V centre, _M frame, (double, double, double) radii, double shade,
      {bool limbed = false, _V? coreAt, (double, double, double)? coreR}) {
    final m = _mul(whole, frame), r = _mul(world, frame);
    final c = _act(whole, centre);
    final from = n;
    for (var i = 0; i < pts.length; i += 8) {
      final nx0 = pts[i + 3], ny0 = pts[i + 4], nz0 = pts[i + 5];
      final nz = r[6] * nx0 + r[7] * ny0 + r[8] * nz0;
      if (nz < -.16) continue;
      final nx = r[0] * nx0 + r[1] * ny0 + r[2] * nz0, ny = r[3] * nx0 + r[4] * ny0 + r[5] * nz0;
      final x = pts[i], y = pts[i + 1], z = pts[i + 2];
      if (limbed) {
        // nothing of a limb shows from inside the body
        final bx = frame[0] * x + frame[1] * y + frame[2] * z + centre.$1;
        final by = frame[3] * x + frame[4] * y + frame[5] * z + centre.$2;
        final bz = frame[6] * x + frame[7] * y + frame[8] * z + centre.$3;
        final wide = 1 + .09 * _clamp(by / _bodyR.$2, -1, 1);
        final ex = bx / (_bodyR.$1 * wide), ey = by / _bodyR.$2, ez = bz / (_bodyR.$3 * wide);
        if (ex * ex + ey * ey + ez * ez < .92) continue;
      }
      final px = m[0] * x + m[1] * y + m[2] * z + c.$1;
      final py = m[3] * x + m[4] * y + m[5] * z + c.$2;
      final pz = m[6] * x + m[7] * y + m[8] * z + c.$3;
      final lit = math.max(0.0, -.46 * nx - .66 * ny + .59 * nz), rim = 1 - math.max(0.0, nz);
      var t = .24 + .5 * lit + .2 * rim * rim * rim - .09 * ny + pts[i + 6] - shade;
      if (y > radii.$2 * .62) t -= (y / radii.$2 - .62) * .55;
      final dir = nz > .9 ? _turns : ((math.atan2(ny + .36, nx) / _tau * _turns).round() + _turns) % _turns;
      final tone = (t * _tones).truncate().clamp(0, _tones - 1), s = see(pz);
      xs[n] = _ox + px * s;
      ys[n] = oy + py * s;
      zs[n] = pz;
      cells[n] = dir + (tone * _kinds + pts[i + 7].toInt()) * (_turns + 1);
      n++;
    }
    // the outline of the egg as seen now, for the soft core behind the tufts and the shade a limb casts
    final cr = coreR ?? radii, k0 = _act(whole, coreAt ?? centre);
    final a = m[0] * cr.$1, b = m[1] * cr.$2, d = m[2] * cr.$3, e = m[3] * cr.$1, f = m[4] * cr.$2, h = m[5] * cr.$3;
    final sxx = a * a + b * b + d * d, syy = e * e + f * f + h * h, sxy = a * e + b * f + d * h;
    final mean = (sxx + syy) / 2, diff = math.sqrt((sxx - syy) * (sxx - syy) / 4 + sxy * sxy);
    final s = see(k0.$3);
    return (
      from: from,
      to: n,
      z: c.$3,
      at: Offset(_ox + k0.$1 * s, oy + k0.$2 * s),
      lean: .5 * math.atan2(2 * sxy, sxx - syy),
      long: math.sqrt(mean + diff) * .95 * s,
      short: math.sqrt(math.max(1.0, mean - diff)) * .95 * s,
    );
  }

  final limbs = <_Blob>[];
  void limb(({_V dir, _V root}) p, double shade) {
    final u = p.dir, v = _norm((u.$2, -u.$1, 0));
    final w = (v.$2 * u.$3 - v.$3 * u.$2, v.$3 * u.$1 - v.$1 * u.$3, v.$1 * u.$2 - v.$2 * u.$1);
    _V along(double d) => (p.root.$1 + u.$1 * d, p.root.$2 + u.$2 * d, p.root.$3 + u.$3 * d);
    limbs.add(part(art.arm, along(17), [v.$1, u.$1, w.$1, v.$2, u.$2, w.$2, v.$3, u.$3, w.$3], _armR, shade,
        limbed: true, coreAt: along(27), coreR: (_armR.$1 * .78, _armR.$2 * .5, _armR.$3 * .78)));
  }

  final body = part(art.body, (0, 0, 0), _turnY(0), _bodyR, 0);
  limb(pose.armL, .035);
  limb(pose.armR, .015);
  limbs.add(part(art.foot, (-27, 53, 22), _turnY(-.2), _footR, .015, limbed: true));
  limbs.add(part(art.foot, (27, 53, 22), _turnY(.2), _footR, .015, limbed: true));

  // face: each piece is mapped onto the skin, so it narrows and hides as the body turns
  final face = <({double z, void Function() draw})>[];
  void feature(double az, double el, void Function() draw, [double lift = 1.06]) {
    final p = _onBody(az, el, lift), a = _onBody(az + .06, el, 1.06), b = _onBody(az, el + .06, 1.06), o = _onBody(az, el, 1.06);
    final nz = _act(world, _norm((p.$1 / _bodyR.$1 / _bodyR.$1, p.$2 / _bodyR.$2 / _bodyR.$2, p.$3 / _bodyR.$3 / _bodyR.$3))).$3;
    if (nz < .14) return;
    final c = _act(whole, p);
    final ex = _norm(_act(world, (a.$1 - o.$1, a.$2 - o.$2, a.$3 - o.$3)));
    final ey = _norm(_act(world, (b.$1 - o.$1, b.$2 - o.$2, b.$3 - o.$3)));
    final s = see(c.$3);
    face.add((
      z: c.$3,
      draw: () {
        g.save();
        g.transform(Float64List.fromList([
          ex.$1 * s, ex.$2 * s, 0, 0, //
          ey.$1 * s, ey.$2 * s, 0, 0, //
          0, 0, 1, 0, //
          _ox + c.$1 * s, oy + c.$2 * s, 0, 1,
        ]));
        draw();
        g.restore();
      }
    ));
  }

  void hollow() => g.drawCircle(const Offset(0, 1), 12.5,
      Paint()..shader = ui.Gradient.radial(const Offset(0, 1), 12.5, const [Color(0x4D000000), Color(0x00000000)], const [.32, 1]));
  feature(-.32, -.1, () {
    hollow();
    _eye(g, pose.eyeL);
  });
  feature(.32, -.1, () {
    hollow();
    _eye(g, pose.eyeR);
  });
  for (final az in const [-.53, .53]) {
    feature(az, .09, () {
      g.drawOval(Rect.fromCenter(center: Offset.zero, width: 17.2, height: 11.2), Paint()..color = look.cheek);
      g.drawOval(Rect.fromCenter(center: const Offset(-1.5, -1.6), width: 8.8, height: 4), Paint()..color = const Color(0x47FFFFFF));
    }, 1.05);
  }
  feature(0, .08, () => _mouth(g, pose.mouth), 1.07);

  // back to front: limbs behind, the body and its face, then limbs in front, each casting a shade
  final step = _cell * look.k * _zoom;
  final head = art.head, next = art.next;
  void fur(_Blob p) {
    g.save();
    g.translate(p.at.dx, p.at.dy);
    g.rotate(p.lean);
    final light = Offset(-p.long * .35, -p.short * .45);
    g.drawOval(
        Rect.fromCenter(center: Offset.zero, width: p.long * 2, height: p.short * 2),
        Paint()..shader = ui.Gradient.radial(Offset.zero, p.long * 1.05, look.core, const [0, .62, 1], TileMode.clamp, null, light, 2));
    g.restore();
    head.fillRange(0, _depths, -1);
    for (var i = p.from; i < p.to; i++) {
      final d = ((zs[i] + 120) / 240 * _depths).truncate().clamp(0, _depths - 1);
      next[i] = head[d];
      head[d] = i;
    }
    // tufts from the back to the front, all in one go
    final rst = art.rst, src = art.src;
    final scale = _cell / step;
    var v = 0;
    for (var d = 0; d < _depths; d++) {
      for (var i = head[d]; i >= 0; i = next[i]) {
        final c = cells[i];
        final sx = (c % (_turns + 1)) * step, sy = (c ~/ (_turns + 1)) * step;
        rst[v] = scale;
        rst[v + 1] = 0;
        rst[v + 2] = xs[i] - _cell / 2;
        rst[v + 3] = ys[i] - _cell / 2;
        src[v] = sx;
        src[v + 1] = sy;
        src[v + 2] = sx + step;
        src[v + 3] = sy + step;
        v += 4;
      }
    }
    g.drawRawAtlas(look.sheet, Float32List.sublistView(rst, 0, v), Float32List.sublistView(src, 0, v), null, null, null,
        Paint()..filterQuality = FilterQuality.medium);
  }

  void shadeOf(_Blob p) {
    g.save();
    g.translate(p.at.dx + 2, p.at.dy + 3);
    g.rotate(p.lean);
    g.scale(p.long * 1.55, p.short * 1.65);
    g.drawCircle(Offset.zero, 1, Paint()..shader = ui.Gradient.radial(Offset.zero, 1, const [Color(0x800A1400), Color(0x000A1400)], const [.5, 1]));
    g.restore();
  }

  final infront = limbs.where((p) => p.z > -6).toList()..sort((a, b) => a.z.compareTo(b.z));
  (limbs.where((p) => p.z <= -6).toList()..sort((a, b) => a.z.compareTo(b.z))).forEach(fur);
  fur(body);
  face.sort((a, b) => a.z.compareTo(b.z));
  for (final f in face) {
    f.draw();
  }
  for (final p in infront) {
    shadeOf(p);
    fur(p);
  }
  g.restore();
  image(art.front);
}

class _Frame extends ChangeNotifier {
  double t = 0, shift = 0, hopAt = -9, yaw = 0, yawTo = 0;
  bool held = false;
  void tick() => notifyListeners();
}

/// The buddy, alive: it runs its little loop, jumps when tapped and turns when dragged.
class Buddy extends StatefulWidget {
  const Buddy({super.key, required this.colour, this.still = false});
  final Color colour;

  /// Hold one pose (also used when the phone asks for less motion).
  final bool still;

  @override
  State<Buddy> createState() => _BuddyState();
}

class _BuddyState extends State<Buddy> with SingleTickerProviderStateMixin {
  final _frame = _Frame();
  late final Ticker _ticker;
  _Art? _art;
  _Look? _look;
  Color? _colour;
  double _dragFrom = 0, _yawFrom = 0, _moved = 0;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      _frame.t += dt;
      if (!_frame.held) _frame.yaw += (_frame.yawTo - _frame.yaw) * math.min(1, dt * 6);
      _frame.tick();
    });
  }

  bool get _calm => widget.still || MediaQuery.of(context).disableAnimations;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(Buddy old) {
    super.didUpdateWidget(old);
    // a new colour: give a little jump
    if (old.colour != widget.colour) _frame.hopAt = _frame.t;
    _run();
  }

  void _run() {
    if (_calm) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _art?.dispose();
    _look?.dispose();
    super.dispose();
  }

  void _tap() {
    // skip on to the next move, with a hop
    final tau = (_frame.t + _frame.shift) % _loop;
    final after = _starts.where((v) => v > tau + .2).firstOrNull ?? _loop;
    _frame.shift += after - tau;
    _frame.hopAt = _frame.t;
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context).clamp(2.0, 3.0);
    if (_art?.k != ratio) {
      _art?.dispose();
      _art = _Art(ratio);
      _colour = null;
    }
    if (_colour != widget.colour) {
      _look?.dispose();
      _look = _Look(widget.colour, ratio);
      _colour = widget.colour;
    }
    return Semantics(
      label: 'Fluffy buddy. Tap for its next move, drag to turn it',
      button: true,
      onTap: _tap,
      child: AspectRatio(
        aspectRatio: _size.width / _size.height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          onHorizontalDragStart: (d) {
            _frame.held = true;
            _dragFrom = d.localPosition.dx;
            _yawFrom = _frame.yaw;
            _moved = 0;
          },
          onHorizontalDragUpdate: (d) {
            _moved = math.max(_moved, (d.localPosition.dx - _dragFrom).abs());
            _frame.yaw = _yawFrom + (d.localPosition.dx - _dragFrom) * .022;
            if (_calm) _frame.tick();
          },
          onHorizontalDragEnd: (_) => _release(),
          onHorizontalDragCancel: _release,
          child: RepaintBoundary(child: CustomPaint(painter: _BuddyPainter(_frame, _art!, _look!, _calm))),
        ),
      ),
    );
  }

  void _release() {
    _frame.held = false;
    _frame.yawTo = (_frame.yaw / _tau).round() * _tau;
    if (_calm) {
      _frame.yaw = _frame.yawTo;
      _frame.tick();
    }
  }
}

class _BuddyPainter extends CustomPainter {
  _BuddyPainter(this.frame, this.art, this.look, this.calm) : super(repaint: frame);
  final _Frame frame;
  final _Art art;
  final _Look look;
  final bool calm;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _size.width);
    final pose = _poseAt(calm ? 2.9 : frame.t + frame.shift);
    if (calm) {
      pose.yaw = 0;
      pose.hop = 0;
      pose.squash = 1;
    }
    final h = frame.t - frame.hopAt;
    if (!calm && h >= 0 && h < .5) {
      pose.hop += math.sin(h / .5 * math.pi) * 16;
      pose.squash += .07 * math.sin(h / .5 * _tau);
    }
    pose.yaw += frame.yaw;
    _draw(canvas, art, look, pose);
  }

  @override
  bool shouldRepaint(_BuddyPainter old) => old.art != art || old.look != look || old.calm != calm;
}
