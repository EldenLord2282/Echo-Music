import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show BlurStyle, MaskFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../playback/audio_handler.dart';
import 'player_palette.dart';

/// One audio subscription and animation clock, shared by every visible page.
class AmbientLightingScope extends StatefulWidget {
  const AmbientLightingScope({
    super.key,
    required this.enabled,
    required this.handler,
    required this.child,
  });

  final EchoAudioHandler handler;
  final bool enabled;
  final Widget child;

  @override
  State<AmbientLightingScope> createState() => _AmbientLightingScopeState();
}

class _AmbientLightingScopeState extends State<AmbientLightingScope>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final _beats = const EventChannel('echo_music/ambient_beats')
      .receiveBroadcastStream();
  final _light = _AmbientLight();
  final _clock = Stopwatch()..start();
  late final Ticker _ticker = createTicker(_tick);
  late final StreamSubscription<PlayerState> _playback;
  StreamSubscription<dynamic>? _nativeBeats;
  late bool _foreground;
  bool _reduceMotion = false;
  bool _playing = false;
  ColorScheme? _scheme;
  String? _track;
  String? _artwork;
  double _lastTick = 0;

  double get _time => _clock.elapsedMicroseconds / 1000000;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    _foreground =
        binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    binding.addObserver(this);
    widget.handler.currentMetadata.addListener(_sync);
    widget.handler.isLoadingItem.addListener(_sync);
    _playback = widget.handler.player.playerStateStream.listen((_) => _sync());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheme = Theme.of(context).colorScheme;
    _reduceMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.highContrastOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(covariant AmbientLightingScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    final handler = widget.handler;
    final state = handler.player.playerState;
    final item = handler.currentMetadata.value;
    _playing =
        widget.enabled &&
        _foreground &&
        item != null &&
        !handler.isLoadingItem.value &&
        state.playing &&
        state.processingState == ProcessingState.ready;

    if (_track != item?.id) {
      _track = item?.id;
      _light.clearWaves();
    }
    if (_playing && _scheme != null && item?.thumbnailUrl != _artwork) {
      _artwork = item?.thumbnailUrl;
      unawaited(_loadPalette(_artwork));
    }

    if (widget.enabled &&
        _foreground &&
        !_reduceMotion &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS) {
      _nativeBeats ??= _beats.listen(_onBeat, onError: (Object _) {});
    } else {
      unawaited(_nativeBeats?.cancel());
      _nativeBeats = null;
    }

    _light.target = _playing ? 1 : 0;
    if (!widget.enabled || !_foreground || _reduceMotion) {
      _ticker.stop();
      _light.settle();
    } else if (_light.isMoving) {
      _wake();
    }
  }

  Future<void> _loadPalette(String? artwork) async {
    final scheme = _scheme!;
    final colors = artwork == null
        ? null
        : await PlayerPalette.extract(artwork, scheme: scheme);
    if (mounted && _artwork == artwork) _light.setColors(colors);
  }

  void _onBeat(dynamic event) {
    if (!_playing ||
        _reduceMotion ||
        event is! num ||
        !event.isFinite ||
        event <= 0) {
      return;
    }
    _light.addWave(_time, event.toDouble().clamp(0.0, 1.0));
    _wake();
  }

  void _wake() {
    if (_ticker.isActive) return;
    _lastTick = _time;
    _ticker.start();
  }

  void _tick(Duration _) {
    final now = _time;
    _light.advance(now, now - _lastTick);
    _lastTick = now;
    if (!_light.isMoving) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) => _AmbientLighting(
    light: widget.enabled ? _light : null,
    child: widget.child,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.handler.currentMetadata.removeListener(_sync);
    widget.handler.isLoadingItem.removeListener(_sync);
    unawaited(_playback.cancel());
    unawaited(_nativeBeats?.cancel());
    _ticker.dispose();
    _light.dispose();
    super.dispose();
  }
}

class _AmbientLighting extends InheritedWidget {
  const _AmbientLighting({required this.light, required super.child});

  final _AmbientLight? light;

  @override
  bool updateShouldNotify(_AmbientLighting oldWidget) =>
      light != oldWidget.light;
}

/// Paint behind the screen's controls, never across their hit targets.
class AmbientLightBackdrop extends StatelessWidget {
  const AmbientLightBackdrop({super.key, this.overArtwork = false});

  final bool overArtwork;

  @override
  Widget build(BuildContext context) {
    final light = context
        .dependOnInheritedWidgetOfExactType<_AmbientLighting>()
        ?.light;
    if (light == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _AmbientPainter(
            light,
            fallback: scheme.primary,
            dark: overArtwork || scheme.brightness == Brightness.dark,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _Wave {
  const _Wave(this.start, this.strength, this.right, this.center, this.phase);

  static const lifetime = 1.45;
  final double start, strength, center, phase;
  final bool right;

  double ageAt(double time) => ((time - start) / lifetime).clamp(0.0, 1.0);

  double crestAt(double age) {
    final attack = Curves.easeOutCubic.transform((age / 0.22).clamp(0.0, 1.0));
    return (attack * math.pow(1 - age, 1.65) * strength).toDouble();
  }
}

class _AmbientLight extends ChangeNotifier {
  final _random = math.Random();
  final waves = <_Wave>[];
  List<Color>? colors;
  double now = 0;
  double glow = 0;
  double target = 0;

  bool get isMoving => glow != target || waves.isNotEmpty;

  void setColors(List<Color>? value) {
    colors = value;
    notifyListeners();
  }

  void addWave(double time, double strength) {
    if (waves.length == 6) waves.removeAt(0);
    final right = waves.isEmpty ? _random.nextBool() : !waves.last.right;
    waves.add(
      _Wave(
        time,
        strength,
        right,
        0.25 + _random.nextDouble() * 0.5,
        _random.nextDouble() * math.pi * 2,
      ),
    );
  }

  void clearWaves() {
    if (waves.isEmpty) return;
    waves.clear();
    notifyListeners();
  }

  void settle() {
    waves.clear();
    glow = target;
    notifyListeners();
  }

  void advance(double time, double step) {
    now = time;
    waves.removeWhere((wave) => time - wave.start >= _Wave.lifetime);
    glow += (target - glow) * (1 - math.exp(-step * 6));
    if ((glow - target).abs() < 0.005) glow = target;
    notifyListeners();
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(this.light, {required this.fallback, required this.dark})
    : super(repaint: light);

  final _AmbientLight light;
  final Color fallback;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (light.glow <= 0 || size.isEmpty) return;
    final colors = light.colors;
    final first = _visibleColor(colors?.first ?? fallback);
    final second = _visibleColor(
      colors == null || colors.last.computeLuminance() < 0.012
          ? colors?.first ?? fallback
          : colors.last,
    );
    final bounds = Offset.zero & size;

    void glow(Offset center, Color color) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  color.withValues(alpha: light.glow * (dark ? 0.09 : 0.065)),
                  color.withValues(alpha: 0),
                ],
              ).createShader(
                Rect.fromCircle(
                  center: center,
                  radius: size.shortestSide * 0.55,
                ),
              ),
      );
    }

    glow(Offset(0, size.height * 0.14), first);
    glow(Offset(size.width, size.height * 0.86), second);

    // Cap overlapped crests without dimming a strong beat just because older
    // waves are still fading out.
    final totalCrest = light.waves.fold<double>(
      0,
      (sum, wave) => sum + wave.crestAt(wave.ageAt(light.now)),
    );
    final maxAlpha =
        (dark ? 0.18 : 0.13) * light.glow / math.max(1, totalCrest);
    for (final wave in light.waves) {
      final age = wave.ageAt(light.now);
      final crest = wave.crestAt(age);
      if (crest <= 0) continue;
      _drawWave(
        canvas,
        size,
        wave,
        age,
        crest,
        maxAlpha,
        wave.right ? second : first,
      );
    }
  }

  Color _visibleColor(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness(
          hsl.lightness.clamp(dark ? 0.43 : 0.29, dark ? 0.77 : 0.57),
        )
        .toColor();
  }

  void _drawWave(
    Canvas canvas,
    Size size,
    _Wave wave,
    double age,
    double crest,
    double maxAlpha,
    Color color,
  ) {
    final depth = math.min(120.0, size.width * 0.26) * (0.35 + 0.65 * crest);
    final center =
        size.height * (wave.center + (wave.right ? -1 : 1) * age * 0.12);
    final halfHeight = size.height * (0.22 + 0.20 * age);
    final path = Path()..moveTo(0, center - halfHeight);

    for (var point = 0; point <= 24; point++) {
      final t = point / 24;
      final envelope = math.pow(math.sin(t * math.pi), 1.35);
      final ripple =
          0.83 + 0.17 * math.sin(t * math.pi * 3 + wave.phase + age * 3.5);
      path.lineTo(depth * envelope * ripple, center + (2 * t - 1) * halfHeight);
    }
    path.close();

    canvas.save();
    if (wave.right) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(
      path,
      Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: maxAlpha * crest),
            color.withValues(alpha: maxAlpha * crest * 0.34),
            color.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromLTWH(0, 0, depth, size.height)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AmbientPainter oldDelegate) =>
      fallback != oldDelegate.fallback ||
      dark != oldDelegate.dark ||
      light != oldDelegate.light;
}
