import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FragmentProgram, FragmentShader, ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/plate_segment.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/mawzoon_brand.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../plate_builder/domain/plate_selection.dart';

/// The hero: the kitchen's real photos on a porcelain plate seen at a tilt.
///
/// Not a 3D engine: a painted plate in perspective (`Matrix4` with a depth
/// term), a contact shadow, and three top-down cutouts with soft shadows.
/// Changing a dish is the screen's one peak moment: the old photo lifts away,
/// the new ones drop in one after another, the plate gives a small wobble and
/// a little steam rises. [lean] adds a faint parallax from device motion.
class RealPlate extends StatefulWidget {
  /// Creates the plate for [selection], [width] wide.
  const RealPlate({
    required this.selection,
    required this.width,
    this.lean,
    this.animate = true,
    super.key,
  });

  /// What's on it.
  final PlateSelection selection;

  /// Overall width; height is [aspect] × width.
  final double width;

  /// Extra rotation from device motion (dx around Y, dy around X, radians).
  final ValueListenable<Offset>? lean;

  /// False: no drop, wobble or steam (reduced motion, a plate in flight).
  final bool animate;

  /// Height / width of the whole widget (plate + shadow).
  static const double aspect = 0.86;

  /// How far the plate leans back, in radians (0 = seen from straight above).
  static const double tilt = 0.78;

  /// Perspective strength on a phone-sized plate. Higher = more dramatic.
  static const double depth = 0.0011;

  /// The plate width [depth] was tuned on. Depth is per pixel, so it's scaled
  /// by size: the same term on a tablet plate would clip its far edge.
  static const double depthPlate = 350;

  /// Delay between the three photos landing.
  static const Duration stagger = Duration(milliseconds: 70);

  /// One photo's drop.
  static const Duration drop = Duration(milliseconds: 460);

  /// The old photo lifting away.
  static const Duration lift = Duration(milliseconds: 120);

  /// How long the plate wobbles after a swap.
  static const Duration wobble = Duration(milliseconds: 520);

  /// The wobble's size, in radians (about 2 degrees).
  static const double wobbleAngle = 0.035;

  /// Pixel width photos are decoded at. Depends only on the screen, so the
  /// decoded image is the same cache entry at every plate size, and the home
  /// screen can decode the whole menu ahead of the first tap.
  static int decodeWidth(BuildContext context) =>
      (MediaQuery.sizeOf(context).shortestSide *
              0.6 *
              MediaQuery.devicePixelRatioOf(context))
          .round();

  @override
  State<RealPlate> createState() => _RealPlateState();
}

class _RealPlateState extends State<RealPlate> with TickerProviderStateMixin {
  late final AnimationController _wobble =
      AnimationController(vsync: this, duration: RealPlate.wobble);

  /// Bumped on each dish change: restarts the steam.
  int _swaps = 0;

  bool get _animate =>
      widget.animate && !MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(RealPlate old) {
    super.didUpdateWidget(old);
    final bool changed = old.selection.protein != widget.selection.protein ||
        old.selection.carb != widget.selection.carb ||
        old.selection.fiber != widget.selection.fiber;
    if (changed && _animate) {
      _swaps++;
      _wobble.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _wobble.dispose();
    super.dispose();
  }

  Matrix4 _transform() {
    final Offset lean =
        _animate ? (widget.lean?.value ?? Offset.zero) : Offset.zero;
    final double t = _wobble.value;
    final double swing = _wobble.isAnimating
        ? math.sin(t * math.pi * 3) * (1 - t) * RealPlate.wobbleAngle
        : 0;
    return Matrix4.identity()
      ..setEntry(
        3,
        2,
        RealPlate.depth * RealPlate.depthPlate / (widget.width * 0.9),
      )
      ..rotateX(RealPlate.tilt + lean.dy)
      ..rotateY(lean.dx)
      ..rotateZ(swing);
  }

  @override
  Widget build(BuildContext context) {
    final double width = widget.width;
    final double plate = width * 0.9;
    final int decodePx = RealPlate.decodeWidth(context);
    return RepaintBoundary(
      child: SizedBox(
        width: width,
        height: width * RealPlate.aspect,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // Contact shadow: where the plate meets the table.
            Positioned(
              bottom: width * 0.06,
              child: Transform.scale(
                scaleY: 0.22,
                child: Container(
                  width: plate * 0.95,
                  height: plate * 0.95,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        Color(0x9E000000),
                        Color(0x47000000),
                        Color(0x00000000),
                      ],
                      stops: <double>[0, 0.45, 0.72],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              child: AnimatedBuilder(
                animation: Listenable.merge(<Listenable?>[
                  _wobble,
                  widget.lean,
                ]),
                builder: (BuildContext context, Widget? child) => Transform(
                  alignment: const Alignment(0, 0.2),
                  transform: _transform(),
                  child: child,
                ),
                child: SizedBox(
                  width: plate,
                  height: plate,
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: CustomPaint(painter: _PorcelainPainter()),
                      ),
                      for (final PlateSegment segment in PlateSegment.values)
                        _slot(segment, plate, decodePx),
                    ],
                  ),
                ),
              ),
            ),
            if (_animate)
              Positioned(
                top: 0,
                width: plate * 0.7,
                height: width * RealPlate.aspect * 0.62,
                child: _Steam(key: ValueKey<int>(_swaps)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _slot(PlateSegment segment, double plate, int decodePx) {
    final IngredientOption? option = widget.selection.optionFor(segment);
    // Fractions of the plate: size, then the box's top/left inset.
    final (double size, double top, double left) = switch (segment) {
      PlateSegment.protein => (0.58, 0.10, 0.36),
      PlateSegment.smartCarb => (0.48, 0.15, 0.08),
      PlateSegment.vitalFiber => (0.50, 0.46, 0.26),
    };
    return Positioned(
      top: plate * top,
      left: plate * left,
      width: plate * size,
      height: plate * size,
      child: AnimatedSwitcher(
        duration: _animate ? RealPlate.lift : Duration.zero,
        // Incoming photos animate themselves; this only lifts the old one.
        transitionBuilder: (Widget child, Animation<double> animation) {
          if (child.key == ValueKey<String?>(option?.id)) return child;
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.12),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: option == null
            ? const SizedBox.shrink()
            : _Food(
                key: ValueKey<String?>(option.id),
                option: option,
                decodePx: decodePx,
                delay: _animate
                    ? RealPlate.stagger * segment.index
                    : Duration.zero,
                animate: _animate,
              ),
      ),
    );
  }
}

/// Steam rising off the plate for a moment. A fragment shader; if it can't
/// load (old GPU, tests) there is simply no steam.
class _Steam extends StatefulWidget {
  const _Steam({super.key});

  /// How long it rises. Zero switches steam off.
  static const Duration duration = Duration(milliseconds: 2800);

  static Future<FragmentProgram>? _program;

  @override
  State<_Steam> createState() => _SteamState();
}

class _SteamState extends State<_Steam> with SingleTickerProviderStateMixin {
  late final AnimationController _run;
  FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    // Not lazy: dispose can run before the shader ever loads.
    _run = AnimationController(vsync: this, duration: _Steam.duration);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final FragmentProgram program = await (_Steam._program ??=
          FragmentProgram.fromAsset('shaders/steam.frag'));
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
      unawaited(_run.forward());
    } catch (error) {
      debugPrint('steam unavailable: $error');
    }
  }

  @override
  void dispose() {
    _run.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final FragmentShader? shader = _shader;
    if (shader == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(
        painter: _SteamPainter(shader, _run),
        size: Size.infinite,
      ),
    );
  }
}

class _SteamPainter extends CustomPainter {
  _SteamPainter(this.shader, this.progress) : super(repaint: progress);

  final FragmentShader shader;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value <= 0 || progress.value >= 1) return;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, progress.value * 2)
      ..setFloat(3, progress.value);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_SteamPainter old) => false;
}

/// One photo landing on the plate.
class _Food extends StatefulWidget {
  const _Food({
    required this.option,
    required this.decodePx,
    required this.delay,
    required this.animate,
    super.key,
  });

  final IngredientOption option;
  final int decodePx;
  final Duration delay;
  final bool animate;

  @override
  State<_Food> createState() => _FoodState();
}

class _FoodState extends State<_Food> with SingleTickerProviderStateMixin {
  // The stagger lives inside the animation (an Interval), not in a timer: no
  // callback can outlive the widget.
  late final AnimationController _drop = AnimationController(
    vsync: this,
    duration: RealPlate.drop + widget.delay,
    value: widget.animate ? 0 : 1,
  );

  late final double _start = widget.delay.inMicroseconds /
      (RealPlate.drop + widget.delay).inMicroseconds;

  @override
  void initState() {
    super.initState();
    if (widget.animate) _drop.forward();
  }

  @override
  void dispose() {
    _drop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String? asset = widget.option.imageAsset;
    final Widget photo = asset == null
        ? _Missing(option: widget.option)
        : _ShadowedPhoto(
            image: ResizeImage(AssetImage(asset), width: widget.decodePx),
            fallback: _Missing(option: widget.option),
          );
    return AnimatedBuilder(
      animation: _drop,
      builder: (BuildContext context, Widget? child) {
        final double v = Interval(_start, 1).transform(_drop.value);
        final double t = Curves.easeOutBack.transform(v);
        final double fade = Curves.easeOut.transform(v);
        return Opacity(
          opacity: fade.clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, -40 * (1 - t)),
            child: Transform.scale(scale: 1.12 - 0.12 * t, child: child),
          ),
        );
      },
      child: Semantics(
        label: widget.option.name.resolve(context.appLanguage),
        image: true,
        child: photo,
      ),
    );
  }
}

/// A cutout with a soft shadow cast on the porcelain.
class _ShadowedPhoto extends StatelessWidget {
  const _ShadowedPhoto({required this.image, required this.fallback});

  final ImageProvider image;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fill(
            top: 8,
            bottom: -8,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: Image(
                image: image,
                color: const Color(0x73281A0A),
                colorBlendMode: BlendMode.srcIn,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
          Positioned.fill(
            child: Image(
              image: image,
              errorBuilder: (_, __, ___) => fallback,
              // Still decoding: a soft silhouette, never a hole or a spinner.
              frameBuilder: (
                BuildContext context,
                Widget child,
                int? frame,
                bool sync,
              ) =>
                  sync || frame != null ? child : const _Silhouette(),
            ),
          ),
        ],
      );
}

class _Silhouette extends StatelessWidget {
  const _Silhouette();

  @override
  Widget build(BuildContext context) => const Center(
        child: FractionallySizedBox(
          widthFactor: 0.7,
          heightFactor: 0.7,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0x14281A0A),
            ),
          ),
        ),
      );
}

/// No photo yet: a tinted disc with the dish name, never a broken image.
class _Missing extends StatelessWidget {
  const _Missing({required this.option});

  final IngredientOption option;

  @override
  Widget build(BuildContext context) {
    final Color tint = switch (option.segment) {
      PlateSegment.protein => context.colors.protein,
      PlateSegment.smartCarb => context.colors.carb,
      PlateSegment.vitalFiber => context.colors.fiber,
    };
    return Center(
      child: FractionallySizedBox(
        widthFactor: 0.8,
        heightFactor: 0.8,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tint.withValues(alpha: 0.28),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: MawzoonText(
                option.name.resolve(context.appLanguage),
                style: context.type.caption,
                color: MawzoonBrand.smokedObsidian,
                textAlign: TextAlign.center,
                maxLines: 2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Porcelain, painted: a thick body, a lit rim, a shallow well, a highlight.
/// Material tones come from the brand's linen and stone, shaded toward black.
class _PorcelainPainter extends CustomPainter {
  static const Color _white = MawzoonBrand.warmCulinaryLinen;
  static const Color _stone = MawzoonBrand.softSteamedStone;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2;
    Color shade(Color base, double t) => Color.lerp(base, Colors.black, t)!;

    // Body: the plate's thickness, seen under the rim.
    canvas.drawCircle(
      c.translate(0, r * 0.06),
      r,
      Paint()..color = shade(_stone, 0.38),
    );
    // Rim.
    final Rect rim = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.44),
          radius: 1.1,
          colors: <Color>[Colors.white, _white, shade(_stone, 0.1)],
          stops: const <double>[0, 0.45, 1],
        ).createShader(rim),
    );
    // Well, with its inner shadow along the top edge.
    final double wr = r * 0.8;
    final Rect well = Rect.fromCircle(center: c, radius: wr);
    canvas.drawCircle(
      c,
      wr,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.24),
          colors: <Color>[Colors.white, _white, shade(_stone, 0.05)],
          stops: const <double>[0, 0.7, 1],
        ).createShader(well),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(well));
    canvas.drawCircle(
      c.translate(0, r * 0.05),
      wr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.12
        ..color = shade(_stone, 0.35).withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.06),
    );
    canvas.restore();
    // Specular highlight on the rim, top-start.
    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(-r * 0.42, -r * 0.62),
        width: r * 0.7,
        height: r * 0.28,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
    );
    // A hairline where rim meets well.
    canvas.drawCircle(
      c,
      wr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, r * 0.006)
        ..color = shade(_stone, 0.18).withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_PorcelainPainter oldDelegate) => false;
}

/// The plate's dish line: component names joined, in the guest's language.
String componentsLine(PlateSelection s, AppLanguage language) => <String>[
      if (s.protein != null) s.protein!.name.resolve(language),
      if (s.carb != null) s.carb!.name.resolve(language),
      if (s.fiber != null) s.fiber!.name.resolve(language),
    ].join(' · ');
