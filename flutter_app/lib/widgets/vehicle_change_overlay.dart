import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../core/car_catalog.dart';
import '../core/brand_emblem.dart';
import '../core/horizon_game.dart';
import '../services/car_thumbnail.dart';
import 'brand_emblem.dart';

const _vehicleChangeDuration = Duration(milliseconds: 7900);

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
  late final _emblems = BrandEmblemCatalog.load();

  double _phase(double ms, double start, double end, Curve curve) =>
      curve.transform(((ms - start) / (end - start)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => FutureBuilder<CarCatalog>(
    future: _catalog,
    builder: (context, catalogSnapshot) => FutureBuilder<BrandEmblemCatalog>(
      future: _emblems,
      builder: (context, emblemSnapshot) {
        final car = catalogSnapshot.data?[widget.ordinal];
        final emblemData = emblemSnapshot.data?[car?.brandIcon];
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
                final reduced = widget.reduceMotion;
                final vehicleMs = ms - 1600;
                final enter = reduced
                    ? wash
                    : _phase(vehicleMs, 500, 1500, _out);
                final dock = _phase(vehicleMs, 2100, 3100, _move);
                final type = _phase(vehicleMs, 3100, 4500, Curves.linear);
                final emblem = _phase(ms, 0, 500, _out);
                final emblemDock = reduced
                    ? 1.0
                    : _phase(ms, 1100, 2100, _move);
                final exit = 1 - _phase(ms, 7300, 7900, _out);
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
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                center: const Alignment(-.24, .38),
                                radius: 1.25,
                                colors: widget.dark
                                    ? const [
                                        Color(0xff49525a),
                                        Color(0xff191e23),
                                        Color(0xff101215),
                                      ]
                                    : const [
                                        Colors.white,
                                        Color(0xffe6e9e6),
                                        Color(0xffd5dad7),
                                      ],
                                stops: const [0, .71, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                      SafeArea(
                        child: LayoutBuilder(
                          builder: (context, bounds) {
                            final size = bounds.biggest;
                            if (size.isEmpty) return const SizedBox.shrink();
                            final portrait = size.height > size.width;
                            final emblemAspect = emblemData?.aspect ?? 3.0;
                            const introFraction = .72;
                            final emblemWidth = (size.width * introFraction)
                                .clamp(
                                  0.0,
                                  size.height * introFraction * emblemAspect,
                                );
                            final emblemSize = Size(
                              emblemWidth,
                              emblemWidth / emblemAspect,
                            );
                            final emblemDockWidth = (size.width * .22)
                                .clamp(0.0, 150.0)
                                .clamp(
                                  0.0,
                                  (size.height * .2).clamp(0.0, 90.0) *
                                      emblemAspect,
                                );
                            final emblemScale = emblemDockWidth / emblemWidth;
                            final emblemPosition = Offset.lerp(
                              Offset(
                                (size.width - emblemSize.width) / 2,
                                (size.height - emblemSize.height) / 2,
                              ),
                              Offset(size.width * .05, size.height * .06),
                              emblemDock,
                            )!;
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
                            final carOffsetY = size.height * .02;
                            final center = Offset(
                              (size.width - imageSize.width) / 2,
                              (size.height - imageSize.height) / 2 + carOffsetY,
                            );
                            final destination = Offset(
                              size.width * .03,
                              size.height * .965 -
                                  dockWidth / aspect +
                                  carOffsetY,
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
                                Positioned(
                                  left: 0,
                                  top: 0,
                                  width: emblemSize.width,
                                  height: emblemSize.height,
                                  child: Transform.translate(
                                    offset: emblemPosition,
                                    child: Transform.scale(
                                      alignment: Alignment.topLeft,
                                      scale: 1 - (1 - emblemScale) * emblemDock,
                                      child: Opacity(
                                        key: const ValueKey(
                                          'vehicle-change-brand',
                                        ),
                                        opacity: emblem,
                                        child:
                                            emblemData != null &&
                                                car?.brandIcon != null
                                            ? BrandEmblem(
                                                code: car!.brandIcon!,
                                                data: emblemData,
                                                dark: widget.dark,
                                                displayScale:
                                                    1 -
                                                    (1 - emblemScale) *
                                                        emblemDock,
                                              )
                                            : FittedBox(
                                                child: Text(
                                                  brand,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .headlineMedium!
                                                      .copyWith(
                                                        inherit: false,
                                                        color: ink,
                                                        fontSize: 34,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: size.height * .1,
                                  right: size.width * .06,
                                  width: size.width * (portrait ? .86 : .48),
                                  height: size.height * (portrait ? .4 : .7),
                                  child: Opacity(
                                    opacity: reduced
                                        ? enter
                                        : (type > 0 ? 1 : 0),
                                    child: _title(
                                      brand,
                                      model,
                                      ink,
                                      reduced ? 1 : type,
                                      portrait,
                                      !reduced && type == 1
                                          ? ((ms - 6100) % 1000) / 1000
                                          : null,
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
    ),
  );

  Widget _title(
    String brand,
    String model,
    Color ink,
    double progress,
    bool portrait,
    double? sweep,
  ) {
    // Leave headroom for a visible white sheen in the dark presentation.
    final base = widget.dark && !widget.reduceMotion
        ? Color.lerp(ink, const Color(0xff34363b), .25)!
        : ink;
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
    final text = Text.rich(
      key: const ValueKey('vehicle-change-title'),
      TextSpan(
        children: [
          run(brandChars, 0, portrait ? 32 : 38),
          const TextSpan(text: '\n'),
          run(modelChars, brandChars.length, portrait ? 20 : 22),
        ],
      ),
      textAlign: TextAlign.right,
      textWidthBasis: TextWidthBasis.longestLine,
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.headlineMedium!.copyWith(
        inherit: false,
        color: base,
        fontWeight: FontWeight.w700,
        height: 1.2,
        decoration: TextDecoration.none,
      ),
    );
    return Align(
      alignment: Alignment.topRight,
      child: RepaintBoundary(
        key: const ValueKey('vehicle-change-title-surface'),
        child: sweep == null
            ? text
            : ShaderMask(
                key: const ValueKey('vehicle-change-title-sweep'),
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) {
                  // Project onto x+y: the band travels diagonally across both
                  // lines, and resets only when it is outside every glyph.
                  final extent = bounds.width + bounds.height;
                  final halfBand = extent * .12;
                  final distance = -halfBand + (extent + 2 * halfBand) * sweep;
                  final start = (distance - halfBand) / 2;
                  final end = (distance + halfBand) / 2;
                  return LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      base,
                      widget.dark ? ink : Color.lerp(ink, Colors.white, .32)!,
                      base,
                    ],
                  ).createShader(Rect.fromLTRB(start, start, end, end));
                },
                child: text,
              ),
      ),
    );
  }
}
