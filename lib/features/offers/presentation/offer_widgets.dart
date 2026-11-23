import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';

/// Tunable motion for the offer screens. Every animation below also has a
/// still version under reduce-motion ([MediaQuery.disableAnimationsOf]).
abstract final class OfferMotion {
  /// One slow breath of a food cutout. Longer = calmer.
  static const Duration breath = Duration(milliseconds: 5500);

  /// How big a cutout swells at the top of a breath (1.05 = 5% bigger).
  static const double breathScale = 1.05;

  /// The ember glow's pulse, same rhythm as the cutout.
  static const Duration glowPulse = Duration(milliseconds: 5500);

  /// Glow opacity at the bottom and the top of a pulse.
  static const double glowMin = 0.45;

  /// Glow opacity at the top of a pulse.
  static const double glowMax = 0.85;

  /// How often the button shine sweeps across.
  static const Duration ctaShinePeriod = Duration(seconds: 6);

  /// The shine's brightness (0 = invisible, 1 = white).
  static const double ctaShineAlpha = 0.34;

  /// How long one plate token takes to pop in.
  static const Duration tokenPop = Duration(milliseconds: 500);

  /// Gap between one token popping and the next.
  static const Duration tokenStagger = Duration(milliseconds: 90);

  /// Delay before the first token pops.
  static const Duration tokenLead = Duration(milliseconds: 300);

  /// How long a freshly earned stamp takes to pop in (plays once).
  static const Duration stampPop = Duration(milliseconds: 900);

  /// How long a cutout takes to fade when the selected plan changes.
  static const Duration crossFade = Duration(milliseconds: 500);
}

/// Whether motion should be skipped.
bool reduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// A cutout that breathes. Still under reduce-motion.
class Breathing extends StatefulWidget {
  /// Wraps [child].
  const Breathing({required this.child, super.key});

  /// What breathes.
  final Widget child;

  @override
  State<Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<Breathing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: OfferMotion.breath,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ScaleTransition(
          scale: Tween<double>(begin: 1, end: OfferMotion.breathScale).animate(
            CurvedAnimation(parent: _c, curve: Curves.easeInOut),
          ),
          child: widget.child,
        ),
      );
}

/// The ember light behind a cutout. Holds still under reduce-motion.
class GlowOrb extends StatefulWidget {
  /// Creates the glow.
  const GlowOrb({required this.color, this.size = 320, super.key});

  /// The light's hue.
  final Color color;

  /// Diameter.
  final double size;

  @override
  State<GlowOrb> createState() => _GlowOrbState();
}

class _GlowOrbState extends State<GlowOrb> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: OfferMotion.glowPulse,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Widget orb = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: <Color>[
            widget.color.withValues(alpha: 0.6),
            widget.color.withValues(alpha: 0),
          ],
          stops: const <double>[0, 0.68],
        ),
      ),
    );
    return IgnorePointer(
      child: RepaintBoundary(
        child: FadeTransition(
          opacity: Tween<double>(
            begin: OfferMotion.glowMin,
            end: OfferMotion.glowMax,
          ).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)),
          child: orb,
        ),
      ),
    );
  }
}

/// A food photo with the soft shadow cutouts need. Placeholders for now:
/// real photos replace the assets, not this widget.
class FoodCutout extends StatelessWidget {
  /// Creates the cutout.
  const FoodCutout(this.asset, {this.width, this.height, super.key});

  /// The asset path.
  final String asset;

  /// Fixed width, or null.
  final double? width;

  /// Fixed height, or null.
  final double? height;

  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        width: width,
        height: height,
        fit: BoxFit.contain,
        // Decoded near display size: these are big photos.
        cacheWidth: 640,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => SizedBox(width: width, height: height),
      );
}

/// The primary button: ember, one per screen, with a slow shine.
class ShineCta extends StatefulWidget {
  /// Creates the button.
  const ShineCta({
    required this.label,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  /// What it says.
  final String label;

  /// Null disables it.
  final VoidCallback? onPressed;

  /// Shows a spinner instead of the label.
  final bool busy;

  @override
  State<ShineCta> createState() => _ShineCtaState();
}

class _ShineCtaState extends State<ShineCta>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: OfferMotion.ctaShinePeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context) || widget.onPressed == null) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void didUpdateWidget(ShineCta old) {
    super.didUpdateWidget(old);
    if (widget.onPressed == null) {
      _c.stop();
    } else if (!_c.isAnimating && !reduceMotion(context)) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool live = widget.onPressed != null && !widget.busy;
    final Color fill = widget.onPressed == null
        ? context.colors.structure
        : context.colors.ember;
    return TactileFeedbackWell(
      onPressed: live ? widget.onPressed : null,
      enabled: live,
      semanticLabel: widget.label,
      child: Container(
        height: 58,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(18),
          boxShadow: widget.onPressed == null
              ? null
              : <BoxShadow>[
                  BoxShadow(
                    color: context.colors.ember.withValues(alpha: 0.38),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            if (widget.onPressed != null && !reduceMotion(context))
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (BuildContext context, _) {
                      // Rests for the first 72% of the period, then sweeps.
                      final double t = ((_c.value - 0.72) / 0.28).clamp(0, 1);
                      return Align(
                        alignment: AlignmentDirectional(-1.6 + t * 4.2, 0),
                        child: FractionallySizedBox(
                          widthFactor: 0.3,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: <Color>[
                                  Colors.white.withValues(alpha: 0),
                                  Colors.white.withValues(
                                    alpha: OfferMotion.ctaShineAlpha,
                                  ),
                                  Colors.white.withValues(alpha: 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            widget.busy
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: context.colors.onEmber,
                    ),
                  )
                : MawzoonText(
                    widget.label,
                    style: context.type.buttonLabel.copyWith(fontSize: 18),
                    color: widget.onPressed == null
                        ? context.colors.inkFaint
                        : context.colors.onEmber,
                  ),
          ],
        ),
      ),
    );
  }
}

/// A quiet outlined button for secondary actions.
class QuietButton extends StatelessWidget {
  /// Creates the button.
  const QuietButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  /// What it says.
  final String label;

  /// Null disables it.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onPressed,
        enabled: onPressed != null,
        semanticLabel: label,
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.colors.hairline),
          ),
          child: MawzoonText(
            label,
            style: context.type.capsuleLabel,
            color: onPressed == null
                ? context.colors.inkFaint
                : context.colors.ink,
          ),
        ),
      );
}

/// A row of plate tokens that pop in one after another. All present at once
/// under reduce-motion.
class PlateTokens extends StatefulWidget {
  /// Creates [count] tokens.
  const PlateTokens({required this.count, this.filled, super.key});

  /// How many tokens.
  final int count;

  /// How many are lit; the rest are dim. Null: all lit.
  final int? filled;

  @override
  State<PlateTokens> createState() => _PlateTokensState();
}

class _PlateTokensState extends State<PlateTokens>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: OfferMotion.tokenLead +
        OfferMotion.tokenStagger * widget.count +
        OfferMotion.tokenPop,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int lit = widget.filled ?? widget.count;
    final int totalMs = _c.duration!.inMilliseconds;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: <Widget>[
        for (int i = 0; i < widget.count; i++)
          AnimatedBuilder(
            animation: _c,
            builder: (BuildContext context, _) {
              final double startMs =
                  (OfferMotion.tokenLead + OfferMotion.tokenStagger * i)
                      .inMilliseconds
                      .toDouble();
              final double t = ((_c.value * totalMs - startMs) /
                      OfferMotion.tokenPop.inMilliseconds)
                  .clamp(0, 1);
              // Overshoots to 1.15 at 70% then settles: a pop, not a fade.
              final double scale = t < 0.7
                  ? 0.3 + (1.15 - 0.3) * (t / 0.7)
                  : 1.15 - 0.15 * ((t - 0.7) / 0.3);
              return Opacity(
                opacity: t,
                child: Transform.scale(
                  scale: math.max(scale, 0),
                  child: _Token(lit: i < lit),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Token extends StatelessWidget {
  const _Token({required this.lit});

  final bool lit;

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: lit
              ? RadialGradient(
                  center: const Alignment(-0.3, -0.4),
                  colors: <Color>[context.colors.carb, context.colors.ember],
                )
              : null,
          color: lit ? null : context.colors.track,
          boxShadow: lit
              ? <BoxShadow>[
                  BoxShadow(
                    color: context.colors.ember.withValues(alpha: 0.5),
                    blurRadius: 14,
                  ),
                ]
              : null,
        ),
      );
}

/// A thin segmented meter (12 plates, 9 left).
class SegmentMeter extends StatelessWidget {
  /// Creates the meter.
  const SegmentMeter({required this.total, required this.filled, super.key});

  /// Segments in all.
  final int total;

  /// Segments lit.
  final int filled;

  @override
  Widget build(BuildContext context) => Row(
        children: <Widget>[
          for (int i = 0; i < total; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: Container(
                height: 9,
                decoration: BoxDecoration(
                  color:
                      i < filled ? context.colors.carb : context.colors.track,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ],
        ],
      );
}

/// A check mark and a line, for a list of perks.
class PerkRow extends StatelessWidget {
  /// Creates the row.
  const PerkRow(this.text, {super.key});

  /// The perk.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 3),
              child: Icon(
                Icons.check_rounded,
                size: 16,
                color: context.colors.olive,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: MawzoonText(
                text,
                style: context.type.body.copyWith(fontSize: 14),
                color: context.colors.ink,
              ),
            ),
          ],
        ),
      );
}
