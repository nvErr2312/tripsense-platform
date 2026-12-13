import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import '../../app/design/app_tokens.dart';
import '../../l10n/gen/app_localizations.dart';

/// The app's loading mark: a traveller's dot drawing the way from a start to a
/// pin. Holds still when the system turns animations off.
class RouteLoader extends StatefulWidget {
  const RouteLoader({super.key});

  @override
  State<RouteLoader> createState() => _RouteLoaderState();
}

class _RouteLoaderState extends State<RouteLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _move
        ..stop()
        ..value = 0.6;
    } else if (!_move.isAnimating) {
      _move.repeat();
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: AppLocalizations.of(context).commonLoading,
      child: CustomPaint(
        size: const Size(96, 36),
        painter: _RoutePainter(
          CurvedAnimation(parent: _move, curve: Curves.easeInOut),
          colors.brand,
          colors.border,
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter(this.progress, this.trail, this.road)
    : super(repaint: progress);

  final Animation<double> progress;
  final Color trail;
  final Color road;

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(5, size.height - 8);
    final end = Offset(size.width - 5, 8);
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        size.width * 0.42,
        size.height + 6,
        size.width * 0.54,
        -6,
        end.dx,
        end.dy,
      );
    final PathMetric way = path.computeMetrics().single;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    canvas.drawPath(path, line..color = road);
    final at = way.length * progress.value;
    canvas.drawPath(way.extractPath(0, at), line..color = trail);
    canvas.drawCircle(start, 4, Paint()..color = trail);
    canvas.drawCircle(
      end,
      4,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = trail,
    );
    canvas.drawCircle(
      way.getTangentForOffset(at)!.position,
      5,
      Paint()..color = trail,
    );
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.trail != trail || old.road != road;
}
