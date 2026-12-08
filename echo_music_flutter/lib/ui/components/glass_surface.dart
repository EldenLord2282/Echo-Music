import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// Frosted material for floating controls. The blur is confined to the panel.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final double radius;

  const GlassSurface({super.key, required this.child, this.radius = 24});

  static final _blur = ImageFilter.blur(sigmaX: 18, sigmaY: 18);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = EchoGlass.of(context);
    final highContrast = MediaQuery.highContrastOf(context);
    final borderRadius = BorderRadius.circular(radius);
    final tint = scheme.surfaceContainerHigh;
    final shadow = scheme.shadow.withValues(
      alpha: scheme.brightness == Brightness.dark
          ? glass.mix(0.26, 0.23)
          : glass.mix(0.11, 0.08),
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
          filter: _blur,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  tint.withValues(
                    alpha: highContrast ? 1 : glass.mix(0.84, 0.57, 0.38),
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
              border: Border.all(
                color: highContrast ? scheme.outline : scheme.glassRim,
              ),
            ),
            padding: const EdgeInsets.all(1),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}
