import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Frosted material for floating controls. The blur is confined to the panel.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final double radius;

  const GlassSurface({super.key, required this.child, this.radius = 24});

  static final _blur = ImageFilter.blur(sigmaX: 18, sigmaY: 18);
  static final _liquidBlur = ImageFilter.blur(sigmaX: 24, sigmaY: 24);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = EchoGlass.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final borderRadius = BorderRadius.circular(radius);
    final tint = scheme.surfaceContainerHigh;
    final shadow = scheme.shadow.withValues(
      alpha: scheme.brightness == Brightness.dark
          ? glass.mix(0.26, 0.23, 0.35)
          : glass.mix(0.11, 0.08, 0.18),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(color: shadow, blurRadius: 18, offset: const Offset(0, 5)),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          enabled: !highContrast,
          filter: glass.liquid > 0.5 ? _liquidBlur : _blur,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  tint.withValues(
                    alpha: highContrast ? 1 : glass.mix(0.84, 0.57, 0.42),
                  ),
                  scheme.surface.withValues(
                    alpha: highContrast ? 1 : glass.mix(0.71, 0.39, 0.20),
                  ),
                  tint.withValues(
                    alpha: highContrast ? 1 : glass.mix(0.79, 0.47, 0.30),
                  ),
                ],
                stops: const [0, 0.67, 1],
              ),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: borderRadius,
              border: Border.fromBorderSide(
                highContrast
                    ? BorderSide(color: scheme.outline)
                    : glass.outline(scheme),
              ),
            ),
            padding: const EdgeInsets.all(1),
            child: CustomPaint(
              foregroundPainter: glass.liquid > 0
                  ? _LiquidReflection(radius, glass.liquid, scheme.brightness)
                  : null,
              child: Material(type: MaterialType.transparency, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Directional highlights along the inner bevel of a glass surface.
class _LiquidReflection extends CustomPainter {
  const _LiquidReflection(this.radius, this.amount, this.brightness);

  final double radius;
  final double amount;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 5) return;
    final bounds = (Offset.zero & size).deflate(1);
    final dark = brightness == Brightness.dark;
    final highlight = Colors.white.withValues(
      alpha: amount * (dark ? 0.45 : 0.82),
    );
    final transparent = Colors.white.withValues(alpha: 0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(radius - 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [highlight, transparent, transparent, highlight],
          stops: const [0, 0.30, 0.66, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidReflection oldDelegate) =>
      radius != oldDelegate.radius ||
      amount != oldDelegate.amount ||
      brightness != oldDelegate.brightness;
}
