import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';

/// Drawn stand-in for a missing photo: sky, sun and two hills. The seed moves
/// the sun and reshapes the hills so neighbours differ. It is never presented
/// as a photo of the thing.
class SceneArt extends StatelessWidget {
  const SceneArt({super.key, required this.seed, this.tone, this.icon});

  final String seed;

  /// Picked from [seed] when not given.
  final AppTone? tone;

  /// Shown in a white disc, to say what the thing is.
  final IconData? icon;

  static SceneColors colorsFor(AppTone tone) => switch (tone) {
    AppTone.orange => const SceneColors(
      Color(0xFFFDBA74),
      Color(0xFFFFF1E7),
      Color(0xFFF97316),
      Color(0xFFC2410C),
    ),
    AppTone.rose => const SceneColors(
      Color(0xFFFDA4AF),
      Color(0xFFFFF1F2),
      Color(0xFFF43F5E),
      Color(0xFF9F1239),
    ),
    AppTone.teal => const SceneColors(
      Color(0xFF99E2D8),
      Color(0xFFEFFCF9),
      Color(0xFF14B8A6),
      Color(0xFF0F766E),
    ),
    AppTone.blue => const SceneColors(
      Color(0xFFA5C8FF),
      Color(0xFFEFF6FF),
      Color(0xFF3B82F6),
      Color(0xFF1E40AF),
    ),
    AppTone.amber => const SceneColors(
      Color(0xFFFCD34D),
      Color(0xFFFEF9E7),
      Color(0xFFD97706),
      Color(0xFF92400E),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final tone = this.tone ?? AppTone.of(seed);
    final art = CustomPaint(
      painter: ScenePainter(colorsFor(tone), seed.hashCode, sun: icon == null),
    );
    if (icon == null) return art;
    return Stack(
      fit: StackFit.expand,
      children: [
        art,
        Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 22,
              color: Color(colorsFor(tone).hillFront.toARGB32()),
            ),
          ),
        ),
      ],
    );
  }
}

class SceneColors {
  const SceneColors(this.skyTop, this.skyBottom, this.hillBack, this.hillFront);

  final Color skyTop;
  final Color skyBottom;
  final Color hillBack;
  final Color hillFront;
}

class ScenePainter extends CustomPainter {
  const ScenePainter(this.scene, this.seed, {this.sun = true});

  /// Off when something sits in the middle and would merge with the sun.
  final bool sun;

  final SceneColors scene;

  /// Moves the sun and reshapes the hills so neighbouring cards differ.
  final int seed;

  double _pick(int shift, double min, double max) =>
      min + ((seed >> shift) & 0xFF) / 255 * (max - min);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scene.skyTop, scene.skyBottom],
        ).createShader(Offset.zero & size),
    );
    final sunX = _pick(0, 0.42, 0.84);
    final sunY = _pick(8, 0.24, 0.42);
    if (sun) {
      canvas.drawCircle(
        Offset(w * sunX, h * sunY),
        h * _pick(4, 0.11, 0.17),
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
    }
    final peak = _pick(12, 0.18, 0.5);
    final back = Path()
      ..moveTo(0, h * _pick(16, 0.6, 0.76))
      ..quadraticBezierTo(
        w * peak,
        h * _pick(20, 0.36, 0.5),
        w * (peak + 0.3),
        h * 0.66,
      )
      ..quadraticBezierTo(w * 0.86, h * _pick(24, 0.46, 0.58), w, h * 0.62)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(back, Paint()..color = scene.hillBack);
    final front = Path()
      ..moveTo(0, h * _pick(2, 0.8, 0.9))
      ..quadraticBezierTo(
        w * _pick(10, 0.3, 0.7),
        h * _pick(18, 0.62, 0.74),
        w,
        h * _pick(6, 0.8, 0.9),
      )
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(front, Paint()..color = scene.hillFront);
  }

  @override
  bool shouldRepaint(ScenePainter old) =>
      old.scene != scene || old.seed != seed || old.sun != sun;
}
