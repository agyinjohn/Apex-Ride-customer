import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Illustrations drawn in code so the app ships without image assets.
/// Swap these for commissioned artwork later; every call site goes through [ServiceArt].
enum ArtKind { car, comfort, moto, carDelivery, parcel, calendar }

ArtKind artForCategory(String category) => switch (category) {
      'COMFORT' => ArtKind.comfort,
      'MOTO_DELIVERY' => ArtKind.moto,
      'CAR_DELIVERY' => ArtKind.carDelivery,
      _ => ArtKind.car,
    };

class ServiceArt extends StatelessWidget {
  const ServiceArt(this.kind, {super.key, this.width = 120});
  final ArtKind kind;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: width / 2,
        child: CustomPaint(painter: _ArtPainter(kind)),
      );
}

/// A grey rounded tile with an illustration, used in lists.
class ArtTile extends StatelessWidget {
  const ArtTile(this.kind, {super.key, this.size = 64, this.faded = false});
  final ArtKind kind;
  final double size;
  final bool faded;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: surfaceMuted(context), borderRadius: BorderRadius.circular(Radii.tile)),
        child: Opacity(opacity: faded ? 0.45 : 1, child: ServiceArt(kind, width: size * 0.86)),
      );
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.kind);
  final ArtKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    // Everything is drawn on a 120 x 60 grid, then scaled.
    canvas.save();
    canvas.scale(size.width / 120, size.height / 60);
    switch (kind) {
      case ArtKind.car:
        _car(canvas, body: const Color(0xFFF7F8FA), shade: const Color(0xFFD5D9DF), stripe: Brand.accent);
      case ArtKind.comfort:
        _car(canvas, body: const Color(0xFF4B5563), shade: const Color(0xFF2B313B), stripe: null);
      case ArtKind.moto:
        _moto(canvas);
      case ArtKind.carDelivery:
        canvas.save();
        canvas.translate(14, 2);
        canvas.scale(0.88);
        _car(canvas, body: const Color(0xFF374151), shade: const Color(0xFF1F2937), stripe: null);
        canvas.restore();
        canvas.save();
        canvas.translate(-6, 10);
        canvas.scale(0.78);
        _parcel(canvas);
        canvas.restore();
      case ArtKind.parcel:
        _parcel(canvas);
      case ArtKind.calendar:
        _calendar(canvas);
    }
    canvas.restore();
  }

  void _shadow(Canvas c, double cx, double w) {
    c.drawOval(Rect.fromCenter(center: Offset(cx, 54), width: w, height: 7), Paint()..color = const Color(0x22000000));
  }

  void _wheel(Canvas c, Offset o, double r) {
    c.drawCircle(o, r, Paint()..color = const Color(0xFF1F2328));
    c.drawCircle(o, r * 0.55, Paint()..color = const Color(0xFFB8BEC6));
    c.drawCircle(o, r * 0.2, Paint()..color = const Color(0xFF4B5058));
  }

  void _car(Canvas c, {required Color body, required Color shade, Color? stripe}) {
    _shadow(c, 61, 108);
    final shape = Path()
      ..moveTo(8, 44)
      ..lineTo(8, 35)
      ..quadraticBezierTo(8, 28, 16, 27)
      ..lineTo(30, 25)
      ..cubicTo(37, 15, 44, 12, 54, 12)
      ..lineTo(72, 12)
      ..cubicTo(80, 12, 87, 16, 95, 24)
      ..lineTo(106, 27)
      ..quadraticBezierTo(114, 29, 114, 37)
      ..lineTo(114, 44)
      ..quadraticBezierTo(114, 48, 110, 48)
      ..lineTo(12, 48)
      ..quadraticBezierTo(8, 48, 8, 44)
      ..close();
    c.drawPath(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [body, Color.lerp(body, shade, 0.35)!, shade],
          stops: const [0, 0.55, 1],
        ).createShader(const Rect.fromLTWH(0, 12, 120, 36)),
    );
    // Windows with a pillar between them.
    final glass = Path()
      ..moveTo(35, 25)
      ..cubicTo(40, 17, 46, 15, 54, 15)
      ..lineTo(71, 15)
      ..cubicTo(77, 15, 82, 18, 89, 25)
      ..close();
    c.drawPath(glass, Paint()..color = const Color(0xFF1E2633));
    c.drawLine(const Offset(63, 15), const Offset(63, 25), Paint()
      ..color = body
      ..strokeWidth = 2.2);
    c.drawLine(const Offset(48, 17), const Offset(58, 17), Paint()
      ..color = const Color(0x33FFFFFF)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round);
    if (stripe != null) {
      c.drawRRect(RRect.fromLTRBR(14, 33, 110, 36.5, const Radius.circular(2)), Paint()..color = stripe);
    }
    // Door line, lights.
    c.drawLine(const Offset(63, 27), const Offset(63, 44), Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 0.8);
    c.drawRRect(RRect.fromLTRBR(107, 29, 113, 32.5, const Radius.circular(1.5)), Paint()..color = const Color(0xFFFFE7A3));
    c.drawRRect(RRect.fromLTRBR(8.5, 29.5, 13, 33, const Radius.circular(1.5)), Paint()..color = const Color(0xFFE5484D));
    _wheel(c, const Offset(32, 46), 9.5);
    _wheel(c, const Offset(92, 46), 9.5);
  }

  void _moto(Canvas c) {
    _shadow(c, 60, 96);
    _wheel(c, const Offset(28, 44), 11.5);
    _wheel(c, const Offset(92, 44), 11.5);
    final frame = Paint()
      ..color = const Color(0xFF2F343B)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    c.drawLine(const Offset(28, 44), const Offset(46, 32), frame);
    c.drawLine(const Offset(92, 44), const Offset(84, 18), frame);
    final panel = Path()
      ..moveTo(40, 36)
      ..lineTo(48, 26)
      ..lineTo(80, 26)
      ..quadraticBezierTo(88, 27, 88, 38)
      ..lineTo(70, 40)
      ..close();
    c.drawPath(panel, Paint()..color = Brand.accent);
    c.drawRRect(RRect.fromLTRBR(48, 21, 72, 26, const Radius.circular(2.5)), Paint()..color = const Color(0xFF22262C));
    c.drawLine(const Offset(80, 14), const Offset(90, 13), frame);
    c.drawCircle(const Offset(92, 22), 2.6, Paint()..color = const Color(0xFFFFE7A3));
    // Delivery box on the back.
    _layer(c, () {
      c.translate(10, 0);
      c.scale(0.5);
      _parcel(c);
    });
  }

  void _layer(Canvas c, void Function() draw) {
    c.save();
    draw();
    c.restore();
  }

  void _parcel(Canvas c) {
    // An isometric carton centred in the 120 x 60 grid.
    const front = Color(0xFFCF9150), side = Color(0xFFB47637), top = Color(0xFFE6B57C), tape = Color(0xFFF4E2C2);
    _shadow(c, 60, 70);
    final f = Path()
      ..moveTo(30, 22)
      ..lineTo(62, 28)
      ..lineTo(62, 56)
      ..lineTo(30, 50)
      ..close();
    final s = Path()
      ..moveTo(62, 28)
      ..lineTo(90, 20)
      ..lineTo(90, 48)
      ..lineTo(62, 56)
      ..close();
    final t = Path()
      ..moveTo(30, 22)
      ..lineTo(58, 14)
      ..lineTo(90, 20)
      ..lineTo(62, 28)
      ..close();
    c.drawPath(f, Paint()..color = front);
    c.drawPath(s, Paint()..color = side);
    c.drawPath(t, Paint()..color = top);
    final tapeTop = Path()
      ..moveTo(42, 18.7)
      ..lineTo(48, 17)
      ..lineTo(80, 23)
      ..lineTo(74, 24.7)
      ..close();
    c.drawPath(tapeTop, Paint()..color = tape);
    final tapeSide = Path()
      ..moveTo(74, 24.7)
      ..lineTo(80, 23)
      ..lineTo(80, 31)
      ..lineTo(74, 32.7)
      ..close();
    c.drawPath(tapeSide, Paint()..color = tape.withValues(alpha: 0.8));
    // "This way up" arrows.
    final arrow = Paint()
      ..color = const Color(0xFF5B3A1A)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final x in [40.0, 47.0]) {
      c.drawLine(Offset(x, 44), Offset(x, 35), arrow);
      c.drawLine(Offset(x - 2.5, 37.5), Offset(x, 35), arrow);
      c.drawLine(Offset(x + 2.5, 37.5), Offset(x, 35), arrow);
    }
  }

  void _calendar(Canvas c) {
    _shadow(c, 60, 70);
    final page = RRect.fromLTRBR(32, 8, 84, 54, const Radius.circular(8));
    c.drawRRect(page, Paint()..color = Colors.white);
    c.drawRRect(page, Paint()
      ..color = const Color(0xFFD7DBE0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2);
    c.drawRRect(RRect.fromLTRBAndCorners(32, 8, 84, 19, topLeft: const Radius.circular(8), topRight: const Radius.circular(8)),
        Paint()..color = Brand.accent);
    for (final x in [44.0, 72.0]) {
      c.drawRRect(RRect.fromLTRBR(x - 1.6, 4, x + 1.6, 12, const Radius.circular(1.6)), Paint()..color = const Color(0xFF374151));
    }
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 4; col++) {
        final r = RRect.fromLTRBR(37 + col * 11.5, 23 + row * 9.5, 45 + col * 11.5, 29.5 + row * 9.5, const Radius.circular(2));
        c.drawRRect(r, Paint()..color = row == 1 && col == 2 ? Brand.accent : const Color(0xFFE5E7EB));
      }
    }
    // Clock badge.
    const o = Offset(84, 44);
    c.drawCircle(o, 13, Paint()..color = Brand.ink);
    c.drawCircle(o, 10.5, Paint()..color = Colors.white);
    final hand = Paint()
      ..color = Brand.ink
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    c.drawLine(o, o.translate(0, -6.5), hand);
    c.drawLine(o, o.translate(5, 0), hand);
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.kind != kind;
}
