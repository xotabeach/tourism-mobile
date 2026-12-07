import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:tourism_mobile/core/startup/krymtrip_logo_data.dart';
import 'package:tourism_mobile/core/startup/svg_path.dart';

/// The white КРЫМТРИП wordmark (castle, gull and lettering), drawn from the
/// brand vector. The logo's paths are parsed once and reused.
///
/// When [revealProgress] is provided, the logo animates in three stages:
/// castle rises gently -> gull glides in -> letters К-Р-Ы-М-Т-Р-И-П wave up.
class KrymtripLogo extends StatelessWidget {
  const KrymtripLogo({
    super.key,
    this.width = 209,
    this.opacity = 1,
    this.revealProgress,
  });

  final double width;
  final double opacity;

  /// Optional animation progress `0..1`. When null, the full logo is drawn
  /// statically at [opacity].
  final ValueListenable<double>? revealProgress;

  static final Path _fullPath = () {
    final path = Path();
    for (final data in krymtripLogoPathData) {
      path.addPath(parseSvgPath(data), Offset.zero);
    }
    return path;
  }();

  static final Path _castlePath = () {
    final path = Path();
    for (var i = 0; i < 6 && i < krymtripLogoPathData.length; i++) {
      path.addPath(parseSvgPath(krymtripLogoPathData[i]), Offset.zero);
    }
    return path;
  }();

  static final Path _gullPath = krymtripLogoPathData.length > 6
      ? parseSvgPath(krymtripLogoPathData[6])
      : Path();

  /// Eight individual letter paths (К, Р, Ы, М, Т, Р, И, П) grouped by their
  /// X-bands in the 209 px logo viewBox so inner holes stay with their letter.
  static final List<Path> _letterPaths = () {
    if (krymtripLogoPathData.length < 8) {
      return const <Path>[];
    }
    const ranges = <(double, double)>[
      (0, 24),
      (24, 48),
      (48, 80),
      (80, 108),
      (108, 133),
      (133, 157),
      (157, 184),
      (184, 215),
    ];
    final buffers = List<StringBuffer>.generate(
      ranges.length,
      (_) => StringBuffer(),
    );
    final raw = krymtripLogoPathData[7];
    final subpaths = raw.split(RegExp('(?=M)'));
    final firstXRe = RegExp(r'^M\s*(-?\d+(?:\.\d+)?)');
    for (final sp in subpaths) {
      final trimmed = sp.trim();
      if (trimmed.isEmpty) {
        continue;
      }
      final match = firstXRe.firstMatch(trimmed);
      if (match == null) {
        continue;
      }
      final x = double.tryParse(match.group(1)!) ?? 0;
      for (var i = 0; i < ranges.length; i++) {
        final (lo, hi) = ranges[i];
        if (x >= lo && x < hi) {
          buffers[i]
            ..write(' ')
            ..write(trimmed);
          break;
        }
      }
    }
    return [
      for (final b in buffers)
        if (b.isNotEmpty) parseSvgPath(b.toString().trim()) else Path(),
    ];
  }();

  @override
  Widget build(BuildContext context) {
    final height = width * krymtripLogoSize.height / krymtripLogoSize.width;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(width, height),
        painter: _LogoPainter(opacity, revealProgress),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.opacity, this.revealProgress)
    : super(repaint: revealProgress);

  final double opacity;
  final ValueListenable<double>? revealProgress;

  static double _easeOutCubic(double t) {
    final x = t.clamp(0.0, 1.0);
    return 1 - math.pow(1 - x, 3).toDouble();
  }

  static double _easeOutQuart(double t) {
    final x = t.clamp(0.0, 1.0);
    return 1 - math.pow(1 - x, 4).toDouble();
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / krymtripLogoSize.width;
    final baseAlpha = opacity.clamp(0.0, 1.0);
    if (baseAlpha <= 0.001) {
      return;
    }

    canvas
      ..save()
      ..scale(scale);

    final progress = revealProgress?.value;
    if (progress == null || progress >= 0.999) {
      canvas.drawPath(
        KrymtripLogo._fullPath,
        Paint()
          ..style = PaintingStyle.fill
          ..isAntiAlias = true
          ..color = Color.fromRGBO(255, 255, 255, baseAlpha),
      );
      canvas.restore();
      return;
    }

    final t = progress.clamp(0.0, 1.0);

    // 1. Castle rises gently and scales from 0.92 -> 1.0.
    final cP = _easeOutQuart((t - 0.10) / 0.36);
    final cAlpha = (cP * 1.2).clamp(0.0, 1.0) * baseAlpha;
    if (cAlpha > 0.001) {
      final cSc = _lerp(0.92, 1.0, cP);
      final cY = _lerp(16, 0, cP);
      canvas
        ..save()
        ..translate(104.5, 95 + cY)
        ..scale(cSc)
        ..translate(-104.5, -95)
        ..drawPath(
          KrymtripLogo._castlePath,
          Paint()
            ..style = PaintingStyle.fill
            ..isAntiAlias = true
            ..color = Color.fromRGBO(255, 255, 255, cAlpha),
        )
        ..restore();
    }

    // 2. Gull glides in from left-down.
    final gP = _easeOutCubic((t - 0.24) / 0.32);
    final gAlpha = (gP * 1.3).clamp(0.0, 1.0) * baseAlpha;
    if (gAlpha > 0.001) {
      final gX = _lerp(-18, 0, gP);
      final gY = _lerp(10, 0, gP);
      canvas
        ..save()
        ..translate(gX, gY)
        ..drawPath(
          KrymtripLogo._gullPath,
          Paint()
            ..style = PaintingStyle.fill
            ..isAntiAlias = true
            ..color = Color.fromRGBO(255, 255, 255, gAlpha),
        )
        ..restore();
    }

    // 3. Letters К-Р-Ы-М-Т-Р-И-П wave up in staggered sequence.
    final letters = KrymtripLogo._letterPaths;
    for (var i = 0; i < letters.length; i++) {
      final start = 0.30 + i * 0.032;
      final p = _easeOutCubic((t - start) / 0.24);
      final lAlpha = (p * 1.25).clamp(0.0, 1.0) * baseAlpha;
      if (lAlpha <= 0.001) {
        continue;
      }
      final ly = _lerp(11, 0, p);
      canvas
        ..save()
        ..translate(0, ly)
        ..drawPath(
          letters[i],
          Paint()
            ..style = PaintingStyle.fill
            ..isAntiAlias = true
            ..color = Color.fromRGBO(255, 255, 255, lAlpha),
        )
        ..restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) =>
      oldDelegate.opacity != opacity ||
      oldDelegate.revealProgress != revealProgress;
}
