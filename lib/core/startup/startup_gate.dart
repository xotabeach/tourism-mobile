import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tourism_mobile/core/config/app_config.dart';
import 'package:tourism_mobile/core/design/app_motion.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';
import 'package:tourism_mobile/core/performance/app_perf.dart';
import 'package:tourism_mobile/core/startup/krymtrip_logo.dart';
import 'package:tourism_mobile/core/startup/splash_frames.dart';
import 'package:tourism_mobile/core/startup/splash_scene_layout.dart';
import 'package:tourism_mobile/core/startup/startup_config.dart';
import 'package:tourism_mobile/core/startup/startup_readiness.dart';
import 'package:tourism_mobile/core/theme/app_images.dart';
import 'package:tourism_mobile/features/onboarding/application/session_provider.dart';
import 'package:tourism_mobile/features/onboarding/presentation/welcome_screen.dart';
import 'package:tourism_mobile/features/routes/application/routes_providers.dart';
import 'package:tourism_mobile/routing/app_router.dart';

/// The night the native launch screen starts from (`#0A1630`).
const startupNavy = Color(0xFF0A1630);

/// Logo width in dp; the native launch screen draws it at the same size and
/// position so the hand-over from native to Flutter does not jump.
const startupLogoWidth = 168.0;

/// The preloader: an opaque layer over the router that plays a sunrise while
/// the session is checked and the first screen's data is warmed, then fades
/// out onto whichever screen the person belongs on. Shown once per process.
///
/// It is not a route: the router underneath is untouched (its redirect keeps
/// returning null until the session is known) and only stops animating,
/// speaking to screen readers and taking taps while the gate is up.
class StartupGate extends ConsumerStatefulWidget {
  const StartupGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends ConsumerState<StartupGate>
    with SingleTickerProviderStateMixin {
  final _progress = ValueNotifier<double>(0);
  final _ambient = ValueNotifier<double>(0);
  final _frameTick = ValueNotifier<int>(0);
  final _hint = ValueNotifier<bool>(false);
  LoadedScene? _scene;

  /// The flattened day picture: reduce-motion shows only this, and it is the
  /// fallback when a layer fails to load.
  LoadedFrame? _dayFrame;

  /// Completes once the drawn scene has reached full daylight, so the gate
  /// never fades out onto Welcome from a darker frame.
  final _reachedDay = Completer<void>();

  Ticker? _ticker;
  Timer? _watchdog;
  double _milestone = 0;

  /// How far loading lets the sunrise go; see [sunriseAllowance].
  double _allowance = 0;
  Duration _lastElapsed = Duration.zero;
  late final bool _reduceMotion;
  late final StartupTiming _timing;
  var _active = false;
  var _closing = false;
  var _finished = false;

  @override
  void initState() {
    super.initState();
    _active =
        ref.read(startupGateEnabledProvider) &&
        ref.read(startupGateOpenProvider);
    if (!_active) {
      return;
    }
    _timing = ref.read(startupTimingProvider);
    _watchdog = Timer(_timing.hardLimit, _finish);
    _reduceMotion =
        AppMotion.reduceMotion ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;
    SplashFrames.keepDayAlive();
    if (_reduceMotion) {
      _progress.value = 1;
      _reachedDay.complete();
    }
    unawaited(_loadScene());
    unawaited(_run());
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _ticker?.dispose();
    _scene?.dispose();
    _dayFrame?.dispose();
    _progress.dispose();
    _ambient.dispose();
    _frameTick.dispose();
    _hint.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    final minimum = _timing.minimum.inMicroseconds / 1e6;
    // Never ahead of the clock (a fast start must not skip the sunrise); on
    // a slow one it creeps on rather than stopping on one frame.
    _allowance = sunriseAllowance(
      previous: _allowance,
      milestone: _milestone,
      step: elapsed - _lastElapsed,
    );
    _lastElapsed = elapsed;
    final target = math.min(_allowance, elapsed.inMicroseconds / 1e6 / minimum);
    final next =
        _progress.value + (target - _progress.value) * (1 - math.exp(-dt * 7));
    _progress.value = next.clamp(0.0, 1.0);
    _ambient.value = elapsed.inMicroseconds / 1e6;
    if (_progress.value >= 0.998 && !_reachedDay.isCompleted) {
      _progress.value = 1;
      _reachedDay.complete();
    }
  }

  /// The day picture first (the fallback, and all reduce-motion needs), then
  /// the layers. The sunrise starts only once every layer is decoded, so no
  /// layer can pop in half-way; until then the night sky and the logo show,
  /// which is what the native launch screen already looks like.
  Future<void> _loadScene() async {
    final day = await LoadedFrame.load(SplashFrames.day);
    if (!mounted || _finished) {
      day?.dispose();
      return;
    }
    _dayFrame = day;
    _frameTick.value++;
    if (_reduceMotion) {
      return;
    }
    final scene = await LoadedScene.load();
    if (!mounted || _finished) {
      scene?.dispose();
      return;
    }
    if (scene == null) {
      // Show the day picture straight away rather than a broken sunrise.
      _progress.value = 1;
      if (!_reachedDay.isCompleted) _reachedDay.complete();
      _frameTick.value++;
      return;
    }
    _scene = scene;
    _frameTick.value++;
    final ticker = createTicker(_onTick);
    _ticker = ticker;
    unawaited(ticker.start());
  }

  StartupDeps _deps() {
    final session = ref.read(sessionProvider.notifier);
    return StartupDeps(
      isHydrated: () => ref.read(sessionProvider).isHydrated,
      isAuthenticated: () => ref.read(sessionProvider).isAuthenticated,
      sessionSettled: () {
        final done = Completer<void>();
        final sub = ref.listenManual<SessionState>(sessionProvider, (_, next) {
          if (next.isHydrated && !done.isCompleted) {
            done.complete();
          }
        });
        if (ref.read(sessionProvider).isHydrated && !done.isCompleted) {
          done.complete();
        }
        return done.future.whenComplete(sub.close);
      },
      enterProvisional: session.enterProvisional,
      catalogReady: () async {
        try {
          await ref.read(homeRoutesProvider.future);
        } on Object {
          // A failed catalog is the home screen's to show.
        }
      },
      coversReady: _warmCovers,
    );
  }

  Future<void> _warmCovers() async {
    try {
      final page = await ref.read(homeRoutesProvider.future);
      if (!mounted) {
        return;
      }
      final config = ref.read(appConfigProvider);
      final routes = page.items.take(AppPerf.preferCheapEffects ? 5 : 7);
      await Future.wait([
        for (final route in routes)
          if (AppImages.routeCoverProvider(
                config: config,
                coverImageUrl: route.coverImageUrl,
                fallbackSeed: route.slug,
                cacheWidth: 1080,
              )
              case final provider?)
            precacheImage(provider, context).catchError((Object _) {}),
      ]);
    } on Object {
      // Covers are best effort.
    }
  }

  Future<void> _run() async {
    final minimum = Future<void>.delayed(
      _reduceMotion ? Duration.zero : _timing.minimum,
    );
    final result = await runStartup(
      deps: _deps(),
      timing: _timing,
      onMilestone: (value) => _milestone = value,
      onSlowHint: (visible) => _hint.value = visible,
    );
    await minimum;
    // Let a running sunrise finish (it eases in), so the gate never fades
    // onto Welcome from a darker frame. If the layers are not even decoded
    // yet there is nothing to finish: the day picture is shown instead.
    if (_ticker != null && !_reachedDay.isCompleted) {
      final cutoff = Completer<void>();
      final timer = Timer(const Duration(milliseconds: 1500), cutoff.complete);
      await Future.any<void>([_reachedDay.future, cutoff.future]);
      timer.cancel();
    }
    if (!mounted || _finished) {
      return;
    }
    _progress.value = 1;
    await _waitForRouter(result.authenticated);
    if (!mounted || _finished) {
      return;
    }
    setState(() => _closing = true);
    // A cross-fade with nothing to fade (reduce-motion) has no end callback.
    if (_fadeDuration == Duration.zero) {
      _finish();
    }
  }

  /// Closes only once the router already shows the target screen: an
  /// authenticated person must not glimpse Welcome, a guest must not see a
  /// blank router.
  Future<void> _waitForRouter(bool authenticated) async {
    final router = ref.read(appRouterProvider);
    bool onTarget() {
      final onWelcome =
          router.routeInformationProvider.value.uri.path ==
          WelcomeScreen.routePath;
      return authenticated ? !onWelcome : onWelcome;
    }

    if (onTarget()) {
      return;
    }
    final done = Completer<void>();
    void listener() {
      if (onTarget() && !done.isCompleted) {
        done.complete();
      }
    }

    router.routeInformationProvider.addListener(listener);
    try {
      await Future.any<void>([
        done.future,
        Future<void>.delayed(_timing.routerSettle),
      ]);
    } finally {
      router.routeInformationProvider.removeListener(listener);
    }
  }

  Duration get _fadeDuration => _reduceMotion ? Duration.zero : _timing.fade;

  void _finish() {
    if (!mounted || _finished) {
      return;
    }
    _finished = true;
    _watchdog?.cancel();
    _ticker?.stop();
    // The layers (~11 MB decoded) go; «day» stays held for Welcome.
    _scene?.dispose();
    _scene = null;
    // Riverpod forbids changing a provider while the tree builds.
    unawaited(
      Future<void>.microtask(() {
        if (mounted) {
          ref.read(startupGateOpenProvider.notifier).state = false;
        }
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(startupGateOpenProvider);
    final showOverlay = _active && open;
    // While the gate is up the screen below neither speaks to screen readers,
    // nor animates, nor takes taps; it wakes up as the fade starts.
    final covered = showOverlay && !_closing;
    // The same wrappers stay in place after the gate is gone (only their flags
    // flip), so the router's Navigator below is never re-created — a different
    // tree shape would remount the whole app and flash the skeletons.
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: covered,
          child: TickerMode(
            enabled: !covered,
            child: IgnorePointer(ignoring: covered, child: widget.child),
          ),
        ),
        if (showOverlay)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _closing ? 0 : 1,
                duration: _fadeDuration,
                onEnd: _finish,
                child: _GateView(
                  progress: _progress,
                  ambient: _ambient,
                  frameTick: _frameTick,
                  hint: _hint,
                  reduceMotion: _reduceMotion,
                  scene: () => _scene,
                  dayFrame: () => _dayFrame,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _GateView extends StatelessWidget {
  const _GateView({
    required this.progress,
    required this.ambient,
    required this.frameTick,
    required this.hint,
    required this.reduceMotion,
    required this.scene,
    required this.dayFrame,
  });

  final ValueNotifier<double> progress;
  final ValueNotifier<double> ambient;
  final ValueNotifier<int> frameTick;
  final ValueNotifier<bool> hint;
  final bool reduceMotion;
  final LoadedScene? Function() scene;
  final LoadedFrame? Function() dayFrame;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ValueListenableBuilder<bool>(
        valueListenable: hint,
        builder: (context, slow, _) => Semantics(
          container: true,
          liveRegion: true,
          label: slow ? 'Проверяем соединение' : 'Загрузка',
          child: ExcludeSemantics(
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _ScenePainter(
                      progress: progress,
                      ambient: ambient,
                      frameTick: frameTick,
                      reduceMotion: reduceMotion,
                      scene: scene,
                      dayFrame: dayFrame,
                    ),
                  ),
                ),
                Align(
                  alignment: const Alignment(0, -0.41),
                  child: KrymtripLogo(
                    width: startupLogoWidth,
                    revealProgress: reduceMotion ? null : progress,
                  ),
                ),
                if (slow)
                  Positioned(
                    left: 24,
                    right: 24,
                    bottom: MediaQuery.paddingOf(context).bottom + 48,
                    child: Text(
                      'Проверяем соединение',
                      textAlign: TextAlign.center,
                      style: AppTypography.welcomeSubtitle.copyWith(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the winter preloader scene: one cohesive picture built from the
/// designer's layers (`Прелоадер НГ (1).svg`), lit from winter night to dawn,
/// with a forward-only cinematic parallax dolly-in (`1.00 -> 1.048 / 1.095`),
/// gently twinkling stars/garland/windows, and light falling snow.
///
/// Everything is drawn straight to the canvas with per-image paint (colour
/// matrix and alpha): no widget rebuilds and no full-screen `saveLayer`.
class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.progress,
    required this.ambient,
    required this.frameTick,
    required this.reduceMotion,
    required this.scene,
    required this.dayFrame,
  }) : super(repaint: Listenable.merge([progress, ambient, frameTick]));

  final ValueNotifier<double> progress;
  final ValueNotifier<double> ambient;
  final ValueNotifier<int> frameTick;
  final bool reduceMotion;
  final LoadedScene? Function() scene;
  final LoadedFrame? Function() dayFrame;

  static const _nightVeilStops = [0.0, 0.52, 0.85, 1.0];
  static const _nightVeilColors = [
    Color(0xFF02111C),
    Color(0xFF041E30),
    Color(0xFF0B2E42),
    Color(0x5912384C),
  ];

  static const _identity = <double>[
    1, 0, 0, 0, 0, //
    0, 1, 0, 0, 0, //
    0, 0, 1, 0, 0, //
    0, 0, 0, 1, 0, //
  ];

  /// Darkened and cool-desaturated winter night tone for landscape layers.
  static final _midNight = _lightMatrix(
    scale: const [0.44, 0.46, 0.52],
    add: const [0, 2, 6],
    desaturate: 0.25,
  );

  static final _fgNight = _lightMatrix(
    scale: const [0.42, 0.44, 0.49],
    add: const [0, 1, 5],
    desaturate: 0.22,
  );

  /// Deterministic snow particles in scene coordinates (786 × 1704).
  static final List<({double x, double y, double r, double vy, double vx, double phase, double alpha})>
  _flakes = List.generate(
    56,
    (i) => (
      x: (i * 73.13) % splashSceneWidth,
      y: (i * 191.7) % splashSceneHeight,
      r: 1.4 + (i % 5) * 0.72,
      vy: 24.0 + (i % 7) * 9.0,
      vx: -6.0 + (i % 5) * 3.0,
      phase: i * 0.9,
      alpha: 0.25 + (i % 4) * 0.16,
    ),
  );

  static List<double> _lightMatrix({
    required List<double> scale,
    required List<double> add,
    required double desaturate,
  }) {
    const lum = [0.2126, 0.7152, 0.0722];
    final m = <double>[];
    for (var c = 0; c < 3; c++) {
      for (var i = 0; i < 3; i++) {
        final keep = i == c ? 1 - desaturate : 0.0;
        m.add(scale[c] * (keep + desaturate * lum[i]));
      }
      m
        ..add(0)
        ..add(add[c]);
    }
    m.addAll(const [0, 0, 0, 1, 0]);
    return m;
  }

  static List<double> _lerpMatrix(List<double> a, List<double> b, double t) => [
    for (var i = 0; i < a.length; i++) a[i] + (b[i] - a[i]) * t,
  ];

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static double _smooth(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  static double _easeOutCubic(double t) {
    final x = t.clamp(0.0, 1.0);
    return 1 - math.pow(1 - x, 3).toDouble();
  }

  /// Draws [image] with a forward-only parallax transform anchored at ([px], [py]).
  void _drawLayer(
    Canvas canvas,
    ui.Image image, {
    required double scale,
    required double dy,
    required double py,
    double extraDy = 0,
    double opacity = 1.0,
    ColorFilter? filter,
  }) {
    if (opacity <= 0.001) {
      return;
    }
    const px = splashSceneWidth / 2;
    canvas
      ..save()
      ..translate(px, py + dy)
      ..scale(scale)
      ..translate(-px, -py + extraDy)
      ..drawImage(
        image,
        Offset.zero,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = filter
          ..color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0)),
      )
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value.clamp(0.0, 1.0);
    final amb = reduceMotion ? 0.0 : ambient.value;
    final loaded = scene();
    final day = dayFrame();

    // Fit width, anchor the snowy coast to the bottom; extra height extends sky.
    final scale = size.width / splashSceneWidth;
    final dh = splashSceneHeight * scale;
    final dy = size.height - dh;

    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = SplashFrames.daySkyColor)
      ..translate(0, dy)
      ..scale(scale);
    const sceneRect = Rect.fromLTWH(0, 0, splashSceneWidth, splashSceneHeight);
    final screenRect = Rect.fromLTWH(
      0,
      -dy / scale,
      size.width / scale,
      size.height / scale,
    ).inflate(1);

    if (loaded == null) {
      if (t >= 1 && day != null) {
        paintImage(
          canvas: canvas,
          rect: sceneRect,
          image: day.image,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        );
      } else {
        _paintNightVeil(canvas, sceneRect, screenRect, 0.86);
      }
      canvas.restore();
      return;
    }

    final camEase = reduceMotion ? 0.0 : _easeOutCubic(t);
    final daylight = _smooth((t - 0.42) / 0.58);

    // Forward-only cinema dolly-in: frame 0 is strictly 1.00x edge-to-edge.
    final skyScale = _lerp(1.0, 1.022, camEase);
    final midScale = _lerp(1.0, 1.048, camEase);
    final midDy = _lerp(0.0, -16.0, camEase);
    final fgScale = _lerp(1.0, 1.095, camEase);
    final fgDy = _lerp(0.0, 12.0, camEase);

    // 1. Base winter sky gradient + receding deep-night veil.
    paintImage(
      canvas: canvas,
      rect: sceneRect,
      image: loaded.sky.image,
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
    );
    final veilOpacity = _lerp(0.86, 0.0, _smooth((t - 0.06) / 0.78));
    _paintNightVeil(canvas, sceneRect, screenRect, veilOpacity);

    final midFilter = ColorFilter.matrix(
      _lerpMatrix(_midNight, _identity, _smooth((t - 0.08) / 0.82)),
    );
    final fgFilter = ColorFilter.matrix(
      _lerpMatrix(_fgNight, _identity, _smooth((t - 0.14) / 0.80)),
    );

    final starTwinkle = reduceMotion
        ? 1.0
        : 0.78 + 0.22 * math.sin(amb * 2.2);
    final garlandTwinkle = reduceMotion
        ? 1.0
        : 0.74 + 0.26 * math.sin(amb * 3.1);
    final windowTwinkle = reduceMotion
        ? 1.0
        : 0.90 + 0.10 * math.sin(amb * 1.4);
    final reflShimmer = reduceMotion
        ? 1.0
        : 0.90 + 0.10 * math.sin(amb * 2.6);

    for (var i = 0; i < splashSceneLayers.length; i++) {
      final layer = splashSceneLayers[i];
      final image = loaded.layers[i].image;
      switch (layer.name) {
        case 'stars':
          _drawLayer(
            canvas,
            image,
            scale: skyScale,
            dy: _lerp(0.0, -8.0, camEase),
            py: 400,
            opacity: _lerp(1.0, 0.76, daylight) * starTwinkle,
          );
        case 'clouds_cool':
          _drawLayer(
            canvas,
            image,
            scale: _lerp(skyScale, midScale, 0.5),
            dy: _lerp(0.0, -10.0, camEase),
            py: 940,
          );
        case 'clouds_warm':
          _drawLayer(
            canvas,
            image,
            scale: _lerp(skyScale, midScale, 0.5),
            dy: _lerp(0.0, -10.0, camEase),
            py: 940,
            opacity: _lerp(0.25, 1.0, _smooth((t - 0.12) / 0.55)),
          );
        case 'sun':
          final sunRise = _easeOutCubic((t - 0.16) / 0.64);
          _drawLayer(
            canvas,
            image,
            scale: midScale,
            dy: midDy,
            py: 1120,
            extraDy: _lerp(68.0, 0.0, sunRise),
            opacity: _smooth((t - 0.14) / 0.34),
          );
        case 'mid':
          _drawLayer(
            canvas,
            image,
            scale: midScale,
            dy: midDy,
            py: 1120,
            filter: midFilter,
          );
        case 'sun_reflections':
          _drawLayer(
            canvas,
            image,
            scale: midScale,
            dy: midDy,
            py: 1120,
            opacity: _smooth((t - 0.24) / 0.45) * reflShimmer,
          );
        case 'windows':
          _drawLayer(
            canvas,
            image,
            scale: midScale,
            dy: midDy,
            py: 1120,
            opacity: windowTwinkle,
          );
        case 'fg':
          _drawLayer(
            canvas,
            image,
            scale: fgScale,
            dy: fgDy,
            py: splashSceneHeight,
            filter: fgFilter,
          );
        case 'garland':
          final wake = _smooth((t - 0.05) / 0.35);
          _drawLayer(
            canvas,
            image,
            scale: fgScale,
            dy: fgDy,
            py: splashSceneHeight,
            opacity: _lerp(0.58, 1.0, wake) * garlandTwinkle,
          );
      }
    }

    // Light snowfall overlay above the winter scene.
    if (!reduceMotion) {
      final snowFade = _lerp(0.5, 0.95, _smooth(t / 0.5));
      final snowPaint = Paint()..style = PaintingStyle.fill;
      for (final f in _flakes) {
        final y = (f.y + f.vy * amb) % splashSceneHeight;
        final drift = math.sin(amb * 1.1 + f.phase) * 14.0;
        final x = (f.x + (f.vx * amb) + drift) % splashSceneWidth;
        snowPaint.color = Color.fromRGBO(230, 245, 255, f.alpha * snowFade);
        canvas.drawCircle(Offset(x < 0 ? x + splashSceneWidth : x, y), f.r, snowPaint);
      }
    }

    canvas.restore();
  }

  void _paintNightVeil(Canvas canvas, Rect rect, Rect cover, double opacity) {
    if (opacity <= 0.001) {
      return;
    }
    const gradRect = Rect.fromLTWH(0, 0, splashSceneWidth, 1240);
    canvas.drawRect(
      cover,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            for (final c in _nightVeilColors)
              c.withValues(alpha: c.a * opacity),
          ],
          stops: _nightVeilStops,
        ).createShader(gradRect),
    );
  }

  @override
  bool shouldRepaint(_ScenePainter old) => false;
}

/// The preloader scene frozen at [progress] (0 night, 1 day), without the
/// logo. For tests and design checks.
@visibleForTesting
class SplashScenePreview extends StatefulWidget {
  const SplashScenePreview({required this.progress, super.key});

  final double progress;

  @override
  State<SplashScenePreview> createState() => _SplashScenePreviewState();
}

class _SplashScenePreviewState extends State<SplashScenePreview> {
  late final _progress = ValueNotifier<double>(widget.progress);
  final _ambient = ValueNotifier<double>(0);
  final _tick = ValueNotifier<int>(0);
  LoadedScene? _scene;
  LoadedFrame? _day;

  /// Completes once the layers are decoded (tests wait on it).
  final loaded = Completer<void>();

  @override
  void initState() {
    super.initState();
    unawaited(() async {
      final scene = await LoadedScene.load();
      final day = await LoadedFrame.load(SplashFrames.day);
      if (!mounted) {
        scene?.dispose();
        day?.dispose();
        return;
      }
      _scene = scene;
      _day = day;
      _tick.value++;
      loaded.complete();
    }());
  }

  @override
  void didUpdateWidget(SplashScenePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    _progress.value = widget.progress;
  }

  @override
  void dispose() {
    _scene?.dispose();
    _day?.dispose();
    _progress.dispose();
    _ambient.dispose();
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _ScenePainter(
      progress: _progress,
      ambient: _ambient,
      frameTick: _tick,
      reduceMotion: false,
      scene: () => _scene,
      dayFrame: () => _day,
    ),
  );
}
