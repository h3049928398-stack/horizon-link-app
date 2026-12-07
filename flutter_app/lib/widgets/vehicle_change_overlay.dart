import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../core/car_catalog.dart';
import '../core/horizon_game.dart';
import '../services/car_thumbnail.dart';

const _vehicleChangeDuration = Duration(milliseconds: 6300);

/// A transient presentation of a real vehicle change, never part of a backup.
class VehicleChangeOverlay extends StatefulWidget {
  const VehicleChangeOverlay({
    super.key,
    required this.app,
    required this.child,
    this.active = true,
  });

  final AppController app;
  final Widget child;
  final bool active;

  @override
  State<VehicleChangeOverlay> createState() => _VehicleChangeOverlayState();
}

class _VehicleChangeOverlayState extends State<VehicleChangeOverlay>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _clock =
      AnimationController(
        vsync: this,
        duration: _vehicleChangeDuration,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _vehicle = null);
        }
      });
  late HorizonGame _game;
  int? _baseline;
  (HorizonGame, int)? _vehicle;
  bool _visible = false;
  bool _foreground = true;

  int? get _current {
    final app = widget.app;
    final frame = app.frame;
    return app.hasTelemetry &&
            frame.driving &&
            frame.carId > 0 &&
            frame.carId <= 0x7fffffff
        ? frame.carId
        : null;
  }

  bool get _enabled =>
      _visible && _foreground && widget.active && widget.app.settings.effects;

  @override
  void initState() {
    super.initState();
    _game = widget.app.game;
    _baseline = _current;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    widget.app.addListener(_changed);
  }

  void _cancel() {
    _clock.stop();
    _vehicle = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.isCurrentOf(context) ?? true);
    if (_visible != visible) {
      _visible = visible;
      _baseline = _current;
      _cancel();
    }
  }

  @override
  void didUpdateWidget(VehicleChangeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app != widget.app) {
      oldWidget.app.removeListener(_changed);
      widget.app.addListener(_changed);
      _game = widget.app.game;
      _baseline = _current;
      _cancel();
    } else if (oldWidget.active != widget.active) {
      _baseline = _current;
      _cancel();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _baseline = _current;
    setState(_cancel);
  }

  void _changed() {
    final current = _current;
    if (_game != widget.app.game) {
      _game = widget.app.game;
      _baseline = current;
      setState(_cancel);
      return;
    }
    if (!_enabled) {
      _baseline = current ?? _baseline;
      if (_vehicle != null) setState(_cancel);
      return;
    }
    if (current == null || current == _baseline) return;
    final previous = _baseline;
    _baseline = current;
    if (previous == null) return;
    // Latest wins. Never queue stale cars or wait for a network image.
    setState(() => _vehicle = (_game, current));
    _clock.forward(from: 0);
  }

  @override
  void dispose() {
    widget.app.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = _vehicle;
    final dark = switch (widget.app.settings.appearance) {
      AppAppearance.dark => true,
      AppAppearance.light => false,
      AppAppearance.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (vehicle != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: _VehiclePresentation(
                  key: ValueKey(vehicle),
                  game: vehicle.$1,
                  ordinal: vehicle.$2,
                  clock: _clock,
                  dark: dark,
                  language: widget.app.settings.language,
                  reduceMotion:
                      MediaQuery.disableAnimationsOf(context) ||
                      MediaQuery.accessibleNavigationOf(context),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _VehiclePresentation extends StatefulWidget {
  const _VehiclePresentation({
    super.key,
    required this.game,
    required this.ordinal,
    required this.clock,
    required this.dark,
    required this.language,
    required this.reduceMotion,
  });

  final HorizonGame game;
  final int ordinal;
  final Animation<double> clock;
  final bool dark;
  final String language;
  final bool reduceMotion;

  @override
  State<_VehiclePresentation> createState() => _VehiclePresentationState();
}

class _VehiclePresentationState extends State<_VehiclePresentation> {
  static const _out = Cubic(.23, 1, .32, 1);
  static const _move = Cubic(.77, 0, .175, 1);
  late final _catalog = CarCatalog.load(widget.game);

  double _phase(double ms, double start, double end, Curve curve) =>
      curve.transform(((ms - start) / (end - start)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => FutureBuilder<CarCatalog>(
    future: _catalog,
    builder: (context, snapshot) {
      final car = snapshot.data?[widget.ordinal];
      final brand =
          car?.brandFor(widget.language) ?? widget.game.name.toUpperCase();
      // Keep model identifiers intact, matching the garage's brand policy.
      final model = car?.name ?? '#${widget.ordinal}';
      final ink = widget.dark ? Colors.white : const Color(0xff19212b);
      final image = RepaintBoundary(
        child: CarThumbnail(
          game: widget.game,
          ordinal: widget.ordinal,
          enabled: car?.hasThumbnail ?? false,
          visibleBounds: car?.thumbnailBounds,
        ),
      );
      return Semantics(
        key: const ValueKey('vehicle-change-overlay'),
        liveRegion: true,
        label: '$brand $model',
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: widget.clock,
            builder: (context, _) {
              final ms =
                  widget.clock.value * _vehicleChangeDuration.inMilliseconds;
              final wash = _phase(ms, 0, 500, _out);
              final enter = _phase(ms, 500, 1500, _out);
              final dock = _phase(ms, 2100, 3100, _move);
              final type = _phase(ms, 3100, 4500, Curves.linear);
              final emblem = _phase(ms, 3100, 3600, _out);
              final exit = 1 - _phase(ms, 5700, 6300, _out);
              final reduced = widget.reduceMotion;
              return Opacity(
                opacity: exit,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(
                      opacity: wash,
                      child: ColoredBox(
                        key: const ValueKey('vehicle-change-backdrop'),
                        color: widget.dark
                            ? const Color(0xff34363b)
                            : Colors.white,
                      ),
                    ),
                    SafeArea(
                      child: LayoutBuilder(
                        builder: (context, bounds) {
                          final size = bounds.biggest;
                          final portrait = size.height > size.width;
                          final artworkBounds = car?.thumbnailBounds;
                          final aspect = artworkBounds == null
                              ? 16 / 9
                              : (1340 * artworkBounds.width) /
                                    (752 * artworkBounds.height);
                          // Size the visible vehicle, not the source's padding.
                          // Very tall vehicles also fit within the safe height.
                          final imageWidth = (size.width * .8).clamp(
                            0.0,
                            size.height * .88 * aspect,
                          );
                          final imageSize = Size(
                            imageWidth,
                            imageWidth / aspect,
                          );
                          final dockWidth = (size.width * .74).clamp(
                            0.0,
                            size.height * .70 * aspect,
                          );
                          final scale = dockWidth / imageWidth;
                          final center = Offset(
                            (size.width - imageSize.width) / 2,
                            (size.height - imageSize.height) / 2,
                          );
                          final destination = Offset(
                            size.width * .03,
                            size.height * .965 - dockWidth / aspect,
                          );
                          final target =
                              destination -
                              Offset(
                                imageSize.width * (1 - scale) / 2,
                                imageSize.height * (1 - scale) / 2,
                              );
                          final position = reduced
                              ? target
                              : Offset.lerp(center, target, dock)! +
                                    Offset(size.width * .22 * (1 - enter), 0);
                          return Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.hardEdge,
                            children: [
                              Positioned(
                                left: 0,
                                top: 0,
                                width: imageSize.width,
                                height: imageSize.height,
                                child: Transform.translate(
                                  key: const ValueKey('vehicle-change-car'),
                                  offset: position,
                                  child: Transform.scale(
                                    scale: reduced
                                        ? scale
                                        : 1 - (1 - scale) * dock,
                                    child: Opacity(
                                      opacity: enter,
                                      child: image,
                                    ),
                                  ),
                                ),
                              ),
                              if (car?.brandIcon case final String code)
                                Positioned(
                                  left: size.width * .05,
                                  top: size.height * .06,
                                  width: (size.width * .22).clamp(0, 150),
                                  height: (size.height * .20).clamp(0, 90),
                                  child: Opacity(
                                    key: const ValueKey('vehicle-change-brand'),
                                    opacity: reduced ? enter : emblem,
                                    child: Image.asset(
                                      'assets/brands/$code.png',
                                      fit: BoxFit.contain,
                                      // FER is a white monochrome emblem. Keep
                                      // its original alpha silhouette legible
                                      // on a light backdrop without tinting
                                      // any of the multicolour brand artwork.
                                      color: !widget.dark && code == 'FER'
                                          ? ink
                                          : null,
                                      colorBlendMode: BlendMode.srcIn,
                                      excludeFromSemantics: true,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              Positioned(
                                top: size.height * .1,
                                right: size.width * .06,
                                width: size.width * (portrait ? .86 : .48),
                                height: size.height * (portrait ? .4 : .7),
                                child: Opacity(
                                  opacity: reduced ? enter : (type > 0 ? 1 : 0),
                                  child: _title(
                                    brand,
                                    model,
                                    ink,
                                    reduced ? 1 : type,
                                    portrait,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );

  Widget _title(
    String brand,
    String model,
    Color ink,
    double progress,
    bool portrait,
  ) {
    final brandChars = brand.characters.toList();
    final modelChars = model.characters.toList();
    final count = ((brandChars.length + modelChars.length) * progress).floor();
    TextSpan run(List<String> chars, int offset, double fontSize) {
      final split = (count - offset).clamp(0, chars.length);
      return TextSpan(
        style: TextStyle(fontSize: fontSize),
        children: [
          TextSpan(text: chars.take(split).join()),
          TextSpan(
            text: chars.skip(split).join(),
            style: const TextStyle(color: Colors.transparent),
          ),
        ],
      );
    }

    // Invisible remaining characters reserve the final wrapping and geometry.
    return Text.rich(
      key: const ValueKey('vehicle-change-title'),
      TextSpan(
        children: [
          run(brandChars, 0, portrait ? 32 : 34),
          const TextSpan(text: '\n'),
          run(modelChars, brandChars.length, portrait ? 20 : 22),
        ],
      ),
      textAlign: TextAlign.right,
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineMedium!.copyWith(
        inherit: false,
        color: ink,
        fontWeight: FontWeight.w700,
        height: 1.3,
        decoration: TextDecoration.none,
      ),
    );
  }
}
