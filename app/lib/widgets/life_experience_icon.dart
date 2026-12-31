import 'package:flutter/material.dart';

/// Paint new experience symbols directly so cached web icon-font subsets
/// cannot leave a new shortcut blank during an app update.
class LifeExperienceIcon extends StatelessWidget {
  const LifeExperienceIcon({super.key, required this.icon,
    required this.color, required this.size});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (icon == Icons.directions_bike_outlined) {
      return ExcludeSemantics(child: SizedBox.square(dimension: size,
        child: CustomPaint(painter: _BikeIconPainter(color))));
    }
    if (icon != Icons.movie_outlined && icon != Icons.palette_outlined) {
      return Icon(icon, color: color, size: size);
    }
    return ExcludeSemantics(child: SizedBox.square(dimension: size,
      child: CustomPaint(painter: _ExperienceIconPainter(
        color, icon == Icons.movie_outlined))));
  }
}

class _ExperienceIconPainter extends CustomPainter {
  const _ExperienceIconPainter(this.color, this.movie);
  final Color color;
  final bool movie;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (movie) {
      canvas.drawRRect(RRect.fromRectAndRadius(
        const Rect.fromLTRB(3, 9, 21, 21), const Radius.circular(1.6)), stroke);
      final top = Path()..moveTo(3, 9)..lineTo(2, 5)..lineTo(19, 1.5)
        ..lineTo(20, 5.5)..close();
      canvas.drawPath(top, stroke);
      canvas.drawLine(const Offset(7, 4.1), const Offset(9, 7.5), stroke);
      canvas.drawLine(const Offset(13, 2.9), const Offset(15, 6.2), stroke);
      final triangle = Path()..moveTo(10, 12.5)..lineTo(15, 15.5)
        ..lineTo(10, 18.5)..close();
      canvas.drawPath(triangle, Paint()..color = color);
    } else {
      final outline = Path()..moveTo(12, 3)
        ..cubicTo(6, 3, 2.5, 7.4, 2.5, 12.5)
        ..cubicTo(2.5, 18, 7.5, 21, 13, 21)
        ..cubicTo(15.5, 21, 16.8, 19, 15.4, 17)
        ..cubicTo(14.2, 15.4, 15.3, 13.5, 18.4, 13.5)
        ..cubicTo(21, 13.5, 22, 11.7, 21, 9.3)
        ..cubicTo(19.4, 5.4, 16.2, 3, 12, 3)..close();
      canvas.drawPath(outline, stroke);
      final fill = Paint()..color = color;
      for (final point in const [Offset(7, 11), Offset(9, 7),
          Offset(14, 6.5), Offset(18, 9.5)]) {
        canvas.drawCircle(point, 1.4, fill);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ExperienceIconPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.movie != movie;
}

class _BikeIconPainter extends CustomPainter {
  const _BikeIconPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final pen = Paint()..color = color..style = PaintingStyle.stroke
      ..strokeWidth = 1.65..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(const Offset(5.5, 16.5), 4.2, pen);
    canvas.drawCircle(const Offset(18.5, 16.5), 4.2, pen);
    canvas.drawPath(Path()..moveTo(5.5, 16.5)..lineTo(10, 9)..lineTo(14, 16.5)
      ..lineTo(5.5, 16.5)..moveTo(10, 9)..lineTo(16, 9)..lineTo(14, 16.5)
      ..moveTo(18.5, 16.5)..lineTo(15.5, 5)..lineTo(19.5, 5)
      ..moveTo(7.5, 7)..lineTo(11.5, 7), pen);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _BikeIconPainter oldDelegate) => color != oldDelegate.color;
}
