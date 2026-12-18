import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which pet the learner picked. Saved on this device.
enum Pet { ghost, shadow, loop }

final petChoice = ValueNotifier<Pet>(Pet.ghost);

void loadPet(SharedPreferences p) {
  final n = p.getString('pet');
  petChoice.value = Pet.values.where((e) => e.name == n).firstOrNull ?? Pet.ghost;
}

Future<void> setPet(SharedPreferences p, Pet v) async {
  petChoice.value = v;
  await p.setString('pet', v.name);
}

String petName(Pet p) => switch (p) { Pet.ghost => 'Ghost', Pet.shadow => 'Shadow', Pet.loop => 'Loop' };

/// How the study buddy feels. It follows what the AI is doing.
enum Mood { idle, happy, thinking, alert, sleepy }

/// "Loop", the study buddy: an orange blob with a bold outline, drawn in code so it scales cleanly and needs no image files.
class Buddy extends StatefulWidget {
  const Buddy({super.key, this.size = 72, this.mood = Mood.idle, this.color = const Color(0xFFF08A5D), this.animate = true, this.shadow = false});
  final double size;
  final Mood mood;
  final Color color;
  final bool animate;
  final bool shadow; // flat ground shadow under it, for big spots
  @override
  State<Buddy> createState() => _BuddyState();
}

class _BuddyState extends State<Buddy> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant Buddy old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) _c.repeat();
    if (!widget.animate && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Study buddy',
        child: SizedBox(
          width: widget.size,
          height: widget.size * (widget.shadow ? 1.12 : 1),
          child: ValueListenableBuilder<Pet>(valueListenable: petChoice, builder: (_, pet, __) => AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(painter: pet == Pet.loop ? BuddyPainter(widget.mood, widget.color, widget.animate ? _c.value : 0, widget.shadow) : SimplePetPainter(pet, widget.mood, widget.animate ? _c.value : 0, widget.shadow)),
          )),
        ),
      );
}

class BuddyPainter extends CustomPainter {
  BuddyPainter(this.mood, this.color, this.t, this.shadow);
  final Mood mood;
  final Color color;
  final double t; // 0..1 loop
  final bool shadow;

  static const _ink = Color(0xFF111111);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    // bob: a gentle up and down, faster when thinking
    final bob = math.sin(t * 2 * math.pi * (mood == Mood.thinking ? 2 : 1)) * s * .018;
    final lift = mood == Mood.alert ? -s * .03 : 0;
    if (shadow) {
      canvas.drawOval(Rect.fromCenter(center: Offset(s / 2, s * 1.05), width: s * .62, height: s * .1), Paint()..color = const Color(0x33000000));
    }
    canvas.save();
    canvas.translate(0, bob + lift);

    final out = Paint()..color = _ink..style = PaintingStyle.stroke..strokeWidth = s * .05..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round;
    final body = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(s * .13, s * .2, s * .74, s * .68), Radius.circular(s * .3)));
    // ear tufts, like the references
    final earL = Path()..addOval(Rect.fromCenter(center: Offset(s * .34, s * .2), width: s * .2, height: s * .26));
    final earR = Path()..addOval(Rect.fromCenter(center: Offset(s * .62, s * .17), width: s * .22, height: s * .3));
    var shape = Path.combine(PathOperation.union, body, earL);
    shape = Path.combine(PathOperation.union, shape, earR);

    // fill with a lighter top and a darker lower right for depth
    final dark = HSLColor.fromColor(color).withLightness((HSLColor.fromColor(color).lightness - .13).clamp(0, 1)).toColor();
    final light = HSLColor.fromColor(color).withLightness((HSLColor.fromColor(color).lightness + .08).clamp(0, 1)).toColor();
    canvas.drawPath(shape, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [light, color, dark], stops: const [0, .5, 1]).createShader(Rect.fromLTWH(0, 0, s, s)));
    // spots on the head
    final spot = Paint()..color = dark.withValues(alpha: .55);
    canvas.drawCircle(Offset(s * .72, s * .3), s * .018, spot);
    canvas.drawCircle(Offset(s * .77, s * .34), s * .014, spot);
    canvas.drawCircle(Offset(s * .69, s * .35), s * .012, spot);
    canvas.drawPath(shape, out);

    _face(canvas, s);
    canvas.restore();
  }

  void _face(Canvas canvas, double s) {
    final ink = Paint()..color = _ink;
    final line = Paint()..color = _ink..style = PaintingStyle.stroke..strokeWidth = s * .04..strokeCap = StrokeCap.round;
    final blinkPhase = (t * 1.0) % 1.0;
    final blink = blinkPhase > .93 && mood != Mood.sleepy; // quick blink near the end of each loop
    final ey = s * .47;
    final ex1 = s * .36, ex2 = s * .64;

    void eye(double cx, double cy, {double rw = .06, double rh = .085, double lookX = 0, double lookY = 0}) {
      if (blink) {
        canvas.drawLine(Offset(cx - s * .05, cy), Offset(cx + s * .05, cy), line);
        return;
      }
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + lookX * s, cy + lookY * s), width: s * rw * 2, height: s * rh * 2), ink);
      // glossy highlight
      canvas.drawCircle(Offset(cx + lookX * s - s * rw * .35, cy + lookY * s - s * rh * .4), s * .022, Paint()..color = Colors.white);
    }

    void arc(double cx, double cy, {bool up = true}) {
      final r = Rect.fromCenter(center: Offset(cx, cy), width: s * .13, height: s * .1);
      canvas.drawArc(r, up ? math.pi : 0, math.pi, false, line);
    }

    switch (mood) {
      case Mood.happy:
        arc(ex1, ey, up: true);
        arc(ex2, ey, up: true);
        // big open mouth with a tongue
        final m = Rect.fromCenter(center: Offset(s * .5, s * .64), width: s * .34, height: s * .2);
        final mouth = Path()..moveTo(m.left, m.top)..quadraticBezierTo(s * .5, m.top + s * .03, m.right, m.top)..quadraticBezierTo(s * .5, m.bottom + s * .08, m.left, m.top)..close();
        canvas.drawPath(mouth, ink);
        canvas.save();
        canvas.clipPath(mouth);
        canvas.drawOval(Rect.fromCenter(center: Offset(s * .5, s * .72), width: s * .2, height: s * .12), Paint()..color = const Color(0xFFE88BA0));
        canvas.restore();
        canvas.drawRect(Rect.fromLTWH(s * .42, s * .545, s * .05, s * .03), Paint()..color = const Color(0xFFE6E0A8));
        canvas.drawRect(Rect.fromLTWH(s * .53, s * .545, s * .05, s * .03), Paint()..color = const Color(0xFFE6E0A8));
      case Mood.thinking:
        eye(ex1, ey, lookX: .025, lookY: -.03);
        eye(ex2, ey, lookX: .025, lookY: -.03);
        canvas.drawOval(Rect.fromCenter(center: Offset(s * .5, s * .66), width: s * .07, height: s * .08), ink);
        // thought dots
        final k = (math.sin(t * 2 * math.pi * 2) + 1) / 2;
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(Offset(s * (.8 + i * .06), s * (.12 - i * .035)), s * (.014 + i * .008) * (.8 + .4 * ((k + i / 3) % 1)), ink);
        }
      case Mood.alert:
        eye(ex1, ey, rw: .07, rh: .1);
        eye(ex2, ey, rw: .07, rh: .1);
        final w = Path()..moveTo(s * .42, s * .65);
        for (var i = 1; i <= 4; i++) { w.lineTo(s * (.42 + i * .04), s * (.65 + (i.isOdd ? -.02 : .02))); }
        canvas.drawPath(w, line);
        // small "!" bubble at the top right
        canvas.drawCircle(Offset(s * .86, s * .16), s * .075, Paint()..color = const Color(0xFFFFC857));
        canvas.drawCircle(Offset(s * .86, s * .16), s * .075, line..strokeWidth = s * .03);
        canvas.drawLine(Offset(s * .86, s * .125), Offset(s * .86, s * .165), line..strokeWidth = s * .03);
        canvas.drawCircle(Offset(s * .86, s * .193), s * .006, ink);
      case Mood.sleepy:
        canvas.drawLine(Offset(ex1 - s * .05, ey), Offset(ex1 + s * .05, ey + s * .01), line);
        canvas.drawLine(Offset(ex2 - s * .05, ey + s * .01), Offset(ex2 + s * .05, ey), line);
        canvas.drawLine(Offset(s * .46, s * .65), Offset(s * .54, s * .65), line);
      case Mood.idle:
        eye(ex1, ey);
        eye(ex2, ey);
        // a small smile
        canvas.drawArc(Rect.fromCenter(center: Offset(s * .5, s * .6), width: s * .18, height: s * .1), .2, math.pi - .4, false, line);
    }
    // cheeks
    if (mood == Mood.happy || mood == Mood.idle) {
      final cheek = Paint()..color = const Color(0x44FF8FB0);
      canvas.drawOval(Rect.fromCenter(center: Offset(s * .25, s * .6), width: s * .1, height: s * .06), cheek);
      canvas.drawOval(Rect.fromCenter(center: Offset(s * .75, s * .6), width: s * .1, height: s * .06), cheek);
    }
  }

  @override
  bool shouldRepaint(covariant BuddyPainter old) => old.t != t || old.mood != mood || old.color != color;
}


/// The two flat, bold pets: a white speech-bubble ghost and a black shadow cat. Eyes carry the mood.
class SimplePetPainter extends CustomPainter {
  SimplePetPainter(this.pet, this.mood, this.t, this.shadow);
  final Pet pet;
  final Mood mood;
  final double t;
  final bool shadow;

  static const _ink = Color(0xFF0B0B0B);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final bob = math.sin(t * 2 * math.pi * (mood == Mood.thinking ? 2 : 1)) * s * .02;
    if (shadow) canvas.drawOval(Rect.fromCenter(center: Offset(s / 2, s * 1.05), width: s * .6, height: s * .1), Paint()..color = const Color(0x33000000));
    canvas.save();
    canvas.translate(0, bob - (mood == Mood.alert ? s * .03 : 0));
    final ghost = pet == Pet.ghost;
    late final Path body;
    if (ghost) {
      // a speech bubble: round, with a small tail at the lower left
      body = Path()
        ..moveTo(s * .2, s * .86)
        ..cubicTo(s * .1, s * .62, s * .08, s * .3, s * .3, s * .15)
        ..cubicTo(s * .5, s * .03, s * .86, s * .12, s * .9, s * .42)
        ..cubicTo(s * .94, s * .7, s * .7, s * .84, s * .5, s * .82)
        ..cubicTo(s * .4, s * .81, s * .32, s * .88, s * .2, s * .86)
        ..close();
      // thick black offset behind it, like a drop shape
      canvas.drawPath(body.shift(Offset(-s * .025, s * .04)), Paint()..color = _ink);
      canvas.drawPath(body.shift(Offset(-s * .045, s * .02)), Paint()..color = _ink..style = PaintingStyle.stroke..strokeWidth = s * .06..strokeJoin = StrokeJoin.round);
      canvas.drawPath(body, Paint()..color = Colors.white);
    } else {
      // a soft black cat head with two ears
      final head = Path()
        ..moveTo(s * .16, s * .82)
        ..cubicTo(s * .06, s * .6, s * .12, s * .4, s * .2, s * .2)
        ..lineTo(s * .3, s * .3)
        ..cubicTo(s * .42, s * .26, s * .58, s * .26, s * .7, s * .3)
        ..lineTo(s * .8, s * .2)
        ..cubicTo(s * .88, s * .4, s * .94, s * .6, s * .84, s * .82)
        ..cubicTo(s * .7, s * .92, s * .3, s * .92, s * .16, s * .82)
        ..close();
      body = head;
      canvas.drawPath(body, Paint()..shader = const RadialGradient(center: Alignment(-.3, -.5), radius: 1, colors: [Color(0xFF3A3A44), _ink]).createShader(Rect.fromLTWH(0, 0, s, s)));
    }
    _eyes(canvas, s, ghost);
    canvas.restore();
  }

  void _eyes(Canvas canvas, double s, bool ghost) {
    final eye = ghost ? _ink : Colors.white;
    final hi = ghost ? Colors.white : _ink;
    final fill = Paint()..color = eye;
    final line = Paint()..color = eye..style = PaintingStyle.stroke..strokeWidth = s * .045..strokeCap = StrokeCap.round;
    final cy = ghost ? s * .42 : s * .56;
    final xs = ghost ? [s * .44, s * .7] : [s * .36, s * .64];
    final blink = ((t % 1.0) > .94) && mood != Mood.sleepy;
    final rw = ghost ? s * .075 : s * .06, rh = ghost ? s * .085 : s * .085;
    for (var i = 0; i < 2; i++) {
      final cx = xs[i];
      if (blink || mood == Mood.sleepy) {
        canvas.drawLine(Offset(cx - rw, cy), Offset(cx + rw, cy + (mood == Mood.sleepy ? s * .012 : 0)), line);
        continue;
      }
      if (mood == Mood.happy) {
        canvas.drawArc(Rect.fromCenter(center: Offset(cx, cy + s * .02), width: rw * 2.2, height: rh * 1.6), math.pi, math.pi, false, line);
        continue;
      }
      var dx = 0.0, dy = 0.0, k = 1.0;
      if (mood == Mood.thinking) { dx = s * .02; dy = -s * .03; }
      if (mood == Mood.alert) k = 1.25;
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + dx, cy + dy), width: rw * 2 * k, height: rh * 2 * k), fill);
      canvas.drawCircle(Offset(cx + dx - rw * .35, cy + dy - rh * .4), s * .02, Paint()..color = hi);
    }
    if (mood == Mood.alert) {
      canvas.drawCircle(Offset(s * .88, s * .14), s * .075, Paint()..color = const Color(0xFFFFC857));
      canvas.drawCircle(Offset(s * .88, s * .14), s * .075, Paint()..color = _ink..style = PaintingStyle.stroke..strokeWidth = s * .03);
      canvas.drawLine(Offset(s * .88, s * .105), Offset(s * .88, s * .145), Paint()..color = _ink..strokeWidth = s * .03..strokeCap = StrokeCap.round);
      canvas.drawCircle(Offset(s * .88, s * .173), s * .006, Paint()..color = _ink);
    }
    if (mood == Mood.thinking) {
      for (var i = 0; i < 3; i++) { canvas.drawCircle(Offset(s * (.84 + i * .05), s * (.1 - i * .03)), s * (.014 + i * .007), Paint()..color = _ink); }
    }
  }

  @override
  bool shouldRepaint(covariant SimplePetPainter old) => old.t != t || old.mood != mood || old.pet != pet;
}
