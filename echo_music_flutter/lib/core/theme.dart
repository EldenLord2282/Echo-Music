import 'package:flutter/material.dart';

import '../data/settings.dart';
import '../ui/player/ambient_lighting.dart';

/// Intensity of the transparent appearance, interpolated with the app theme.
class EchoGlass extends ThemeExtension<EchoGlass> {
  const EchoGlass({this.strength = 0, this.clear = 0});

  final double strength;
  final double clear;

  static EchoGlass of(BuildContext context) =>
      MediaQuery.highContrastOf(context)
      ? const EchoGlass()
      : Theme.of(context).extension<EchoGlass>() ?? const EchoGlass();

  double mix(double standard, double transparent, [double? untinted]) =>
      standard +
      (transparent - standard) * strength +
      ((untinted ?? transparent) - transparent) * strength * clear;

  Color cardColor(ColorScheme scheme) =>
      scheme.surfaceContainerHighest.withValues(alpha: mix(0.55, 0.32, 0.16));

  Color panelColor(ColorScheme scheme) =>
      scheme.surfaceContainerHigh.withValues(alpha: mix(0.96, 0.80, 0.68));

  @override
  EchoGlass copyWith({double? strength, double? clear}) => EchoGlass(
    strength: strength ?? this.strength,
    clear: clear ?? this.clear,
  );

  @override
  EchoGlass lerp(covariant EchoGlass? other, double t) => other == null
      ? this
      : EchoGlass(
          strength: strength + (other.strength - strength) * t,
          clear: clear + (other.clear - clear) * t,
        );
}

/// Echo Music's accent palette and glass surfaces for light and dark mode.
class EchoTheme {
  EchoTheme._();

  static const seed = Color(0xFFED5564);
  static const cardRadius = 24.0;
  static const chipRadius = 18.0;

  static Duration motionDuration(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 350);

  static const glassCurve = Cubic(0.22, 0.82, 0.27, 1);

  static String? _fontFamily(AppFont font) {
    switch (font) {
      case AppFont.system:
        return null;
      case AppFont.outfit:
        return 'Outfit';
      case AppFont.plusJakartaSans:
        return 'PlusJakartaSans';
    }
  }

  static ThemeData build({
    required Brightness brightness,
    required Settings settings,
  }) {
    final pureBlack = settings.pureBlack && brightness == Brightness.dark;
    final clear = settings.themeColor == Settings.clearThemeColor;
    var scheme = ColorScheme.fromSeed(
      seedColor: clear ? const Color(0xFF777777) : Color(settings.themeColor),
      brightness: brightness,
      dynamicSchemeVariant: clear
          ? DynamicSchemeVariant.monochrome
          : DynamicSchemeVariant.tonalSpot,
    );
    if (pureBlack) {
      scheme = scheme.copyWith(
        surface: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF0A0A0A),
        surfaceContainer: const Color(0xFF121212),
        surfaceContainerHigh: const Color(0xFF1A1A1A),
        surfaceContainerHighest: const Color(0xFF222222),
      );
    }
    final family = _fontFamily(settings.appFont);
    final glass = EchoGlass(
      strength: settings.transparentTheme ? 1 : 0,
      clear: clear ? 1 : 0,
    );
    final cardColor = glass.cardColor(scheme);
    final panelColor = glass.panelColor(scheme);
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: family,
      scaffoldBackgroundColor: Colors.transparent,
      pageTransitionsTheme: const _EchoPageTransitions(),
      splashFactory: InkRipple.splashFactory,
      extensions: [glass],
    );
    final text = base.textTheme;
    return base.copyWith(
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        bodyMedium: text.bodyMedium?.copyWith(height: 1.3),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: scheme.glassOutline,
        ),
        margin: EdgeInsets.zero,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardColor,
        selectedColor: scheme.primaryContainer,
        side: scheme.glassOutline,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(chipRadius),
        ),
        labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        showCheckmark: false,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panelColor,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: panelColor,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          side: scheme.glassOutline,
        ),
        showDragHandle: true,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panelColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: scheme.glassOutline,
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 4,
        overlayShape: SliderComponentShape.noOverlay,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: scheme.glassOutline,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 14,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.4),
        space: 1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: scheme.primaryContainer,
      ),
    );
  }
}

extension EchoColors on ColorScheme {
  Color get glassRim => Color.alphaBlend(
    Colors.white.withValues(alpha: brightness == Brightness.dark ? 0.12 : 0.55),
    outlineVariant.withValues(alpha: 0.32),
  );

  BorderSide get glassOutline => BorderSide(color: glassRim);

  BoxDecoration glassSelection(EchoGlass glass) => BoxDecoration(
    borderRadius: BorderRadius.circular(28),
    border: Border.all(color: glassRim.withValues(alpha: glass.mix(0.55, 0.8))),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color.alphaBlend(
          Colors.white.withValues(alpha: glass.mix(0.20, 0.33)),
          primaryContainer,
        ).withValues(alpha: glass.mix(1, 0.90, 0.75)),
        primaryContainer.withValues(alpha: glass.mix(1, 0.76, 0.55)),
      ],
    ),
  );
}

/// Set an opaque backdrop per route so the glass sits over its own color wash
/// during native page transitions, even when the previous page is visible.
class _EchoPageTransitions extends PageTransitionsTheme {
  const _EchoPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final glass = EchoGlass.of(context);
    final solid =
        scheme.surface == Colors.black || MediaQuery.highContrastOf(context);
    return super.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          gradient: solid
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(
                      scheme.primary.withValues(
                        alpha: glass.mix(0.12, 0.22, 0.04),
                      ),
                      scheme.surface,
                    ),
                    scheme.surface,
                    Color.alphaBlend(
                      scheme.tertiary.withValues(
                        alpha: glass.mix(0.10, 0.23, 0.05),
                      ),
                      scheme.surface,
                    ),
                  ],
                ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [const AmbientLightBackdrop(), child],
        ),
      ),
    );
  }
}
