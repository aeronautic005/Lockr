import 'package:material_ui/material_ui.dart';

/// Brand colors from the official Lockr Brand Identity sheet.
abstract final class LockrBrand {
  static const Color deepObsidian = Color(0xFF0E0E10);
  static const Color appIconSurface = Color(0xFF17171B);
  static const Color signalOrange = Color(0xFFFF6B2B);
  static const Color crispOffWhite = Color(0xFFF4F4F6);
  static const Color mutedSlate = Color(0xFF6B6B73);
}

/// Vector-sharp Lockr Primary Mark (crisp off-white geometric L, muted slate
/// inner channel accent, and Signal Orange inner L mark).
///
/// Set [showAppIconBox] to `true` to frame the mark inside the official dark
/// obsidian squircle app icon container.
class LockrLogoMark extends StatelessWidget {
  const LockrLogoMark({
    super.key,
    this.size = 40,
    this.showAppIconBox = false,
    this.showGlow = false,
  });

  final double size;
  final bool showAppIconBox;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    final mark = CustomPaint(
      size: Size.square(showAppIconBox ? size * 0.66 : size),
      painter: const _LockrLogoPainter(),
    );

    if (!showAppIconBox) {
      return SizedBox.square(dimension: size, child: mark);
    }

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: LockrBrand.appIconSurface,
        borderRadius: BorderRadius.circular(size * 0.25),
        border: Border.all(
          color: LockrBrand.mutedSlate.withValues(alpha: 0.32),
          width: 1,
        ),
        boxShadow: showGlow
            ? [
                BoxShadow(
                  color: LockrBrand.signalOrange.withValues(alpha: 0.22),
                  blurRadius: size * 0.45,
                  offset: Offset(0, size * 0.08),
                ),
              ]
            : null,
      ),
      child: mark,
    );
  }
}

class _LockrLogoPainter extends CustomPainter {
  const _LockrLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Crisp Off-White Outer Geometric L (#F4F4F6)
    final whitePath = Path()
      ..moveTo(w * 0.26, h * 0.19)
      ..cubicTo(w * 0.14, h * 0.19, w * 0.06, h * 0.27, w * 0.06, h * 0.40)
      ..lineTo(w * 0.06, h * 0.72)
      ..cubicTo(w * 0.06, h * 0.88, w * 0.15, h * 0.96, w * 0.30, h * 0.96)
      ..lineTo(w * 0.74, h * 0.96)
      ..cubicTo(w * 0.87, h * 0.96, w * 0.94, h * 0.88, w * 0.94, h * 0.78)
      ..lineTo(w * 0.35, h * 0.78)
      ..cubicTo(w * 0.30, h * 0.78, w * 0.28, h * 0.75, w * 0.28, h * 0.70)
      ..lineTo(w * 0.28, h * 0.19)
      ..close();

    canvas.drawPath(
      whitePath,
      Paint()
        ..color = LockrBrand.crispOffWhite
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // 2. Muted Slate Inner Channel Hairline (#6B6B73)
    final slatePath = Path()
      ..moveTo(w * 0.335, h * 0.20)
      ..lineTo(w * 0.335, h * 0.675)
      ..cubicTo(w * 0.335, h * 0.715, w * 0.36, h * 0.735, w * 0.40, h * 0.735)
      ..lineTo(w * 0.935, h * 0.735);

    canvas.drawPath(
      slatePath,
      Paint()
        ..color = LockrBrand.mutedSlate
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.032).clamp(1.0, 4.0)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );

    // 3. Signal Orange Inner Rounded L Mark (#FF6B2B)
    final orangePath = Path()
      ..moveTo(w * 0.41, h * 0.07)
      ..cubicTo(w * 0.46, h * 0.04, w * 0.54, h * 0.04, w * 0.61, h * 0.09)
      ..cubicTo(w * 0.68, h * 0.14, w * 0.71, h * 0.22, w * 0.71, h * 0.32)
      ..lineTo(w * 0.71, h * 0.35)
      ..lineTo(w * 0.75, h * 0.35)
      ..cubicTo(w * 0.86, h * 0.35, w * 0.94, h * 0.43, w * 0.94, h * 0.55)
      ..lineTo(w * 0.94, h * 0.665)
      ..lineTo(w * 0.455, h * 0.665)
      ..cubicTo(w * 0.42, h * 0.665, w * 0.40, h * 0.645, w * 0.40, h * 0.61)
      ..lineTo(w * 0.40, h * 0.11)
      ..cubicTo(w * 0.40, h * 0.09, w * 0.404, h * 0.077, w * 0.41, h * 0.07)
      ..close();

    canvas.drawPath(
      orangePath,
      Paint()
        ..color = LockrBrand.signalOrange
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
