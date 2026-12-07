import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Stratos loading indicator (CAPI-21b): a planet with a moon circling it and a
/// fading trail. Geometry, colors and timing follow `LOADER-SPEC.md` of the
/// Stratos brand system v3. Only a rotation is animated.
class StratosLoader extends StatefulWidget {
  /// Side of the square slot in logical pixels.
  final double size;

  /// Spoken label for screen readers.
  final String semanticLabel;

  const StratosLoader({
    super.key,
    required this.size,
    this.semanticLabel = 'Loading',
  });

  @override
  State<StratosLoader> createState() => _StratosLoaderState();
}

class _StratosLoaderState extends State<StratosLoader>
    with SingleTickerProviderStateMixin {
  static const _normal = Duration(milliseconds: 1600);
  static const _reduced = Duration(milliseconds: 4000);

  late final AnimationController _controller;


  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _normal)..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final target = reduced ? _reduced : _normal;
    if (_controller.duration != target) {
      _controller.duration = target;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final small = widget.size <= 40;
    return Semantics(
      label: widget.semanticLabel,
      liveRegion: true,
      child: ExcludeSemantics(
        child: _RevealFade(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _StratosLoaderPainter(_controller, small),
            ),
          ),
        ),
      ),
    );
  }
}

/// 300 ms wait, then a 150 ms fade-in of the whole indicator.
class _RevealFade extends StatefulWidget {
  final Widget child;
  const _RevealFade({required this.child});

  @override
  State<_RevealFade> createState() => _RevealFadeState();
}

class _RevealFadeState extends State<_RevealFade>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade;
  Timer? _reveal;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 150));
    _reveal = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _fade.forward();
    });
  }

  @override
  void dispose() {
    _reveal?.cancel();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: CurvedAnimation(
            parent: _fade, curve: const Cubic(.2, 0, 0, 1)),
        child: widget.child,
      );
}

class _StratosLoaderPainter extends CustomPainter {
  _StratosLoaderPainter(this.controller, this.small)
      : super(repaint: controller);

  final Animation<double> controller;
  final bool small;

  static const _sky = Color(0xFF38BDF8);
  static const _blue = Color(0xFF2563EB);
  static const _deep = Color(0xFF1D4ED8);
  static const _first = Cubic(.3333, .1833, .6667, .5167);
  static const _second = Cubic(.3333, .4833, .6667, .8167);

  double _angle(double t) => t < .5
      ? _first.transform(t * 2) * math.pi
      : math.pi + _second.transform((t - .5) * 2) * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    // Master geometry in viewBox units (large 112, small 24).
    final box = small ? 24.0 : 112.0;
    final c = box / 2;
    final planetR = small ? 4.4 : 20.0;
    final orbitR = small ? 8.5 : 34.0;
    final moonR = small ? 1.9 : 5.5;
    final rimW = small ? 1.15 : 1.75;
    final trailW = small ? 1.7 : 3.5;

    canvas.save();
    canvas.scale(size.width / box);
    final center = Offset(c, c);

    if (!small) {
      canvas.drawCircle(
        center,
        31,
        Paint()
          ..shader = ui.Gradient.radial(center, 31,
              [_sky.withValues(alpha: .16), _sky.withValues(alpha: .16), _sky.withValues(alpha: 0)],
              [0, .64, 1]),
      );
    }
    final bodyRect = Rect.fromCircle(center: center, radius: planetR);
    final bodyStart = small ? _blue : _sky;
    canvas.drawCircle(
      center,
      planetR,
      Paint()
        ..shader = ui.Gradient.linear(
          bodyRect.topLeft,
          Offset(bodyRect.left + bodyRect.width * .8, bodyRect.bottom),
          [bodyStart, _blue, _deep],
          [0, .43, 1],
        ),
    );
    canvas.drawCircle(
      center,
      planetR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rimW
        ..color = _sky.withValues(alpha: .85),
    );

    // Orbit group: rotate once around the center.
    canvas.save();
    canvas.translate(c, c);
    canvas.rotate(_angle(controller.value));
    canvas.translate(-c, -c);

    // Trail: 78 degrees behind the moon (resting pose: 282..360, clockwise from 12).
    const startDeg = 282.0;
    final startRad = (startDeg - 90) * math.pi / 180;
    final sweep = 78 * math.pi / 180;
    final tail = Offset(c + orbitR * math.cos(startRad), c + orbitR * math.sin(startRad));
    final moon = Offset(c, c - orbitR);
    final offsets = small ? const [0.0, .28, .65, 1.0] : const [0.0, .30, .67, 1.0];
    final alphas = small ? const [0.0, .24, .52, .86] : const [0.0, .18, .48, .78];
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: orbitR),
      startRad,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = trailW
        ..shader = ui.Gradient.linear(
          tail,
          moon,
          [for (final a in alphas) _sky.withValues(alpha: a)],
          offsets,
        ),
    );
    canvas.drawCircle(moon, moonR, Paint()..color = _sky);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StratosLoaderPainter old) => old.small != small;
}
