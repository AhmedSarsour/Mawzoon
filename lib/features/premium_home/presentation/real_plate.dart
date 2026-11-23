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
import '../domain/food_bounds.g.dart';
import '../domain/pill_layout.dart';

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

  /// Height / width of the whole widget (plate + shadow + steam headroom).
  static const double aspect = 0.56;

  /// The plate's width as a share of [width]; the rest leaves room for the turn.
  static const double plateShare = 0.88;

  /// Placeholder circle (no photo yet) as a share of its slot's short side.
  static const double discShare = 0.9;

  /// Finds the tilted plate layer (tests read its matrix).
  @visibleForTesting
  static const Key tiltKey = ValueKey<String>('plateTilt');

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

  Matrix4 _transform(TextDirection direction, double plateWidth) {
    final Offset lean =
        _animate ? (widget.lean?.value ?? Offset.zero) : Offset.zero;
    final double t = _wobble.value;
    final double swing = _wobble.isAnimating
        ? math.sin(t * math.pi * 3) * (1 - t) * RealPlate.wobbleAngle
        : 0;
    return PillLayout.transform(
      direction: direction,
      perspective: RealPlate.depth * RealPlate.depthPlate / plateWidth,
      lean: lean,
      swing: swing,
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextDirection direction = Directionality.of(context);
    final double width = widget.width;
    final double height = width * RealPlate.aspect;
    // Not square any more: a pill, so width and height are separate numbers.
    final double plateW = width * RealPlate.plateShare;
    final Size plate = Size(plateW, plateW / PillLayout.pillRatio);
    final double plateTop = (height - plate.height) / 2 + width * 0.03;
    final int decodePx = RealPlate.decodeWidth(context);
    return RepaintBoundary(
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Positioned(
              top: plateTop,
              child: AnimatedBuilder(
                animation: Listenable.merge(<Listenable?>[
                  _wobble,
                  widget.lean,
                ]),
                builder: (BuildContext context, Widget? child) => Transform(
                  key: RealPlate.tiltKey,
                  alignment: Alignment.center,
                  transform: _transform(direction, plateW),
                  child: child,
                ),
                child: SizedBox.fromSize(
                  size: plate,
                  child: Stack(
                    // Spilled food may poke past the box; never clip it.
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      const Positioned.fill(
                        child: CustomPaint(painter: _PorcelainPainter()),
                      ),
                      // Protein, carb, fibre: later ones sit on top.
                      for (final PlateSegment segment in PlateSegment.values)
                        _slot(segment, plate, direction, decodePx),
                    ],
                  ),
                ),
              ),
            ),
            if (_animate)
              Positioned(
                top: 0,
                width: plateW * 0.5,
                height: plateTop + plate.height * 0.5,
                child: _Steam(key: ValueKey<int>(_swaps)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _slot(
    PlateSegment segment,
    Size plate,
    TextDirection direction,
    int decodePx,
  ) {
    final IngredientOption? option = widget.selection.optionFor(segment);
    return Positioned.fill(
      child: AnimatedSwitcher(
        duration: _animate ? RealPlate.lift : Duration.zero,
        // The default layout clips; food may spill past its slot.
        layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: <Widget>[...previous, if (current != null) current],
        ),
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
            : _Placed(
                key: ValueKey<String?>(option.id),
                option: option,
                plate: plate,
                direction: direction,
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

/// One food at its place on the plate: sized by [PillLayout.place], turned a
/// quarter if it is tall. No photo bounds (should not happen): its slot.
class _Placed extends StatelessWidget {
  const _Placed({
    required this.option,
    required this.plate,
    required this.direction,
    required this.decodePx,
    required this.delay,
    required this.animate,
    super.key,
  });

  final IngredientOption option;
  final Size plate;
  final TextDirection direction;
  final int decodePx;
  final Duration delay;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final String? asset = option.imageAsset;
    final FoodBox? box = asset == null ? null : foodBounds[asset];
    final Rect slot = PillLayout.slot(plate, option.segment, direction);
    final double disc = math.min(slot.width, slot.height) * RealPlate.discShare;
    if (box == null) {
      return Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          Positioned.fromRect(
            rect: slot,
            child: _Food(
              option: option,
              decodePx: decodePx,
              delay: delay,
              animate: animate,
              disc: disc,
            ),
          ),
        ],
      );
    }
    final FoodPlacement p =
        PillLayout.place(plate, option.segment, box, direction);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fromRect(
          rect: p.imageRect,
          child: Transform.rotate(
            angle: p.quarterTurns * math.pi / 2,
            origin: p.foodCentre,
            child: _Food(
              option: option,
              decodePx: decodePx,
              delay: delay,
              animate: animate,
              disc: disc,
              foodCentre: p.foodCentre,
              quarterTurns: p.quarterTurns,
            ),
          ),
        ),
      ],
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
///
/// Lives inside the quarter-turn (if any), so [quarterTurns] is used to keep
/// "down" (the drop, the shadow) pointing down on screen.
class _Food extends StatefulWidget {
  const _Food({
    required this.option,
    required this.decodePx,
    required this.delay,
    required this.animate,
    required this.disc,
    this.foodCentre = Offset.zero,
    this.quarterTurns = 0,
  });

  final IngredientOption option;
  final int decodePx;
  final Duration delay;
  final bool animate;

  /// Diameter of the placeholder circle, in plate pixels.
  final double disc;

  /// The food's centre relative to the photo's centre (see [FoodPlacement]).
  final Offset foodCentre;
  final int quarterTurns;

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
        ? _Missing(option: widget.option, diameter: widget.disc)
        : _ShadowedPhoto(
            image: ResizeImage(AssetImage(asset), width: widget.decodePx),
            quarterTurns: widget.quarterTurns,
            fallback: _Disc(
              diameter: widget.disc,
              offset: widget.foodCentre,
              quarterTurns: widget.quarterTurns,
              child: _Missing(option: widget.option, diameter: widget.disc),
            ),
            placeholder: _Disc(
              diameter: widget.disc,
              offset: widget.foodCentre,
              quarterTurns: widget.quarterTurns,
              child: const _Silhouette(),
            ),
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
            // Up on screen, whichever way the photo is turned.
            offset: _down(widget.quarterTurns) * (-40 * (1 - t)),
            child: Transform.scale(
              scale: 1.12 - 0.12 * t,
              origin: widget.foodCentre,
              child: child,
            ),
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

/// "Down on screen" as a unit step in a photo turned [quarterTurns] clockwise.
Offset _down(int quarterTurns) =>
    quarterTurns == 0 ? const Offset(0, 1) : const Offset(1, 0);

/// A cutout with a soft shadow cast on the porcelain.
class _ShadowedPhoto extends StatelessWidget {
  const _ShadowedPhoto({
    required this.image,
    required this.fallback,
    required this.placeholder,
    required this.quarterTurns,
  });

  final ImageProvider image;
  final Widget fallback;
  final Widget placeholder;
  final int quarterTurns;

  @override
  Widget build(BuildContext context) {
    final Offset shadow = _down(quarterTurns) * 8;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          top: shadow.dy,
          bottom: -shadow.dy,
          left: shadow.dx,
          right: -shadow.dx,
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
                sync || frame != null ? child : placeholder,
          ),
        ),
      ],
    );
  }
}

/// Puts a placeholder circle at the food's centre inside a (possibly turned)
/// photo frame, turned back upright so its text can be read.
class _Disc extends StatelessWidget {
  const _Disc({
    required this.diameter,
    required this.offset,
    required this.quarterTurns,
    required this.child,
  });

  final double diameter;
  final Offset offset;
  final int quarterTurns;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: Transform.translate(
          offset: offset,
          child: Transform.rotate(
            angle: -quarterTurns * math.pi / 2,
            child: SizedBox.square(dimension: diameter, child: child),
          ),
        ),
      );
}

/// A faint circle: the food is still decoding. Fills what [_Disc] gives it.
class _Silhouette extends StatelessWidget {
  const _Silhouette();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0x14281A0A),
        ),
      );
}

/// No photo yet: a tinted disc with the dish name, never a broken image.
/// A circle is the food's shape, so it stays round on the pill plate.
class _Missing extends StatelessWidget {
  const _Missing({required this.option, required this.diameter});

  final IngredientOption option;
  final double diameter;

  @override
  Widget build(BuildContext context) {
    final Color tint = switch (option.segment) {
      PlateSegment.protein => context.colors.protein,
      PlateSegment.smartCarb => context.colors.carb,
      PlateSegment.vitalFiber => context.colors.fiber,
    };
    return Center(
      child: SizedBox.square(
        dimension: diameter,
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

/// Elongates a radial gradient into an ellipse that fits a wide pill.
class _Stretch extends GradientTransform {
  const _Stretch(this.scaleX);

  final double scaleX;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final Offset c = bounds.center;
    return Matrix4.translationValues(c.dx, c.dy, 0)
      ..multiply(Matrix4.diagonal3Values(scaleX, 1, 1))
      ..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
  }
}

/// Porcelain, painted as a pill: a thick body, a lit rim, a shallow well, a
/// highlight, and the contact shadow. Tones come from the brand's linen and
/// stone, shaded toward black. The rim is blank on purpose (no logo, ever).
class _PorcelainPainter extends CustomPainter {
  const _PorcelainPainter();

  static const Color _white = MawzoonBrand.warmCulinaryLinen;
  static const Color _stone = MawzoonBrand.softSteamedStone;

  /// A stadium: straight sides, fully round ends.
  static RRect _pill(Rect r) =>
      RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));

  @override
  void paint(Canvas canvas, Size size) {
    final Rect box = Offset.zero & size;
    final double h = size.height;
    Color shade(Color base, double t) => Color.lerp(base, Colors.black, t)!;

    // Contact shadow on the table, below and a little narrower than the plate.
    final Rect shadow =
        Rect.fromLTRB(size.width * 0.04, h * 0.22, size.width * 0.96, h * 1.16);
    canvas.drawRRect(
      _pill(shadow),
      Paint()
        ..color = const Color(0x59281A0A)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.1),
    );
    // Body: the plate's thickness, seen under the rim.
    canvas.drawRRect(
      _pill(box.translate(0, h * 0.06)),
      Paint()..color = shade(_stone, 0.38),
    );
    // Rim.
    canvas.drawRRect(
      _pill(box),
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.44),
          radius: 1.1,
          colors: <Color>[Colors.white, _white, shade(_stone, 0.1)],
          stops: const <double>[0, 0.45, 1],
          transform: _Stretch(size.width / h),
        ).createShader(box),
    );
    // Well, with its inner shadow along the top edge.
    final Rect wellBox = PillLayout.well(size);
    final RRect well = _pill(wellBox);
    canvas.drawRRect(
      well,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.24),
          colors: <Color>[Colors.white, _white, shade(_stone, 0.05)],
          stops: const <double>[0, 0.7, 1],
          transform: _Stretch(wellBox.width / wellBox.height),
        ).createShader(wellBox),
    );
    canvas.save();
    canvas.clipRRect(well);
    canvas.drawRRect(
      well.shift(Offset(0, h * 0.04)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = h * 0.09
        ..color = shade(_stone, 0.35).withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.045),
    );
    canvas.restore();
    // Specular highlight on the rim, top-left (the light does not mirror).
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.28, h * 0.04),
        width: size.width * 0.3,
        height: h * 0.05,
      ),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.03),
    );
    // A hairline where rim meets well.
    canvas.drawRRect(
      well,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, h * 0.008)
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
