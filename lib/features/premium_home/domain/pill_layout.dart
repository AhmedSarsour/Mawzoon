import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size, TextDirection;

import 'package:flutter/rendering.dart' show Matrix4;

import '../../../core/menu/plate_segment.dart';

/// Where the food sits inside its square photo, in source pixels.
///
/// The photos are padded squares (food fills 58-78%), so the plate sizes the
/// food, not the image. Values come from `tool/gen_food_bounds.dart`.
final class FoodBox {
  /// A box [w]x[h] at ([x], [y]) in an [imageSize] square photo.
  const FoodBox(
    this.x,
    this.y,
    this.w,
    this.h, {
    required this.fingerprint,
    this.imageSize = 1024,
  });

  /// Left edge, top edge, width and height of the food, in source pixels.
  final double x, y, w, h;

  /// The photo's side, in source pixels.
  final double imageSize;

  /// First 16 hex of the photo's SHA-256: a stale box fails a test.
  final String fingerprint;

  /// Centre of the food inside the photo.
  Offset get centre => Offset(x + w / 2, y + h / 2);

  /// Taller than wide (a salmon fillet): lay it along the plate instead.
  bool get isTall => w / h < PillLayout.tallRatio;
}

/// One photo's place on the plate, in the plate box's coordinates.
final class FoodPlacement {
  const FoodPlacement._({
    required this.imageRect,
    required this.foodCentre,
    required this.quarterTurns,
  });

  /// The whole (padded) photo, before [quarterTurns] is applied.
  final Rect imageRect;

  /// The food's centre inside [imageRect], relative to [imageRect]'s centre.
  /// Use it as `Transform.rotate(origin: ...)` so a turn spins the food in place.
  final Offset foodCentre;

  /// 0, or 1 to lay a tall food along the plate (a quarter turn clockwise).
  final int quarterTurns;
}

/// The pill plate's maths: portion slots, food fit, and the 3D angle.
///
/// Pure and deterministic, so the layout is unit-tested, not eyeballed.
abstract final class PillLayout {
  /// Plate length / thickness. Lower = fatter pill, bigger food.
  static const double pillRatio = 2.4;

  /// Protein, carb, fibre share of the well's length, start edge first.
  static const List<double> portionShare = <double>[0.40, 0.35, 0.25];

  /// How far food may spill past its slot. Higher = bigger food, more overlap.
  static const double foodBleed = 1.15;

  /// The well's inset from the rim, as a fraction of the plate's width / height.
  static const double wellInsetX = 0.03, wellInsetY = 0.08;

  /// Below this width / height a food counts as tall and is turned 90 degrees.
  static const double tallRatio = 0.8;

  /// How far the plate leans back, radians (0 = top-down). Lower = flatter.
  static const double tilt = 0.66;

  /// How far the plate is turned on the table, radians (about 9 degrees).
  static const double turn = 0.157;

  /// The pill's inner well, where the food goes.
  static Rect well(Size plate) => Rect.fromLTRB(
        plate.width * wellInsetX,
        plate.height * wellInsetY,
        plate.width * (1 - wellInsetX),
        plate.height * (1 - wellInsetY),
      );

  /// [segment]'s share of the well. Protein is at the start edge: left in
  /// LTR, right in RTL. Slots touch, with no gap, and fill the well exactly.
  static Rect slot(Size plate, PlateSegment segment, TextDirection direction) {
    final Rect w = well(plate);
    double before = 0;
    for (int i = 0; i < segment.index; i++) {
      before += portionShare[i];
    }
    final double width = w.width * portionShare[segment.index];
    final double fromStart = w.width * before;
    final double left = direction == TextDirection.ltr
        ? w.left + fromStart
        : w.right - fromStart - width;
    return Rect.fromLTWH(left, w.top, width, w.height);
  }

  /// Sizes [box]'s food to fill [segment]'s slot (contain, times [foodBleed])
  /// and centres the food, not the photo, on it.
  static FoodPlacement place(
    Size plate,
    PlateSegment segment,
    FoodBox box,
    TextDirection direction,
  ) {
    final Rect s = slot(plate, segment, direction);
    final bool tall = box.isTall;
    final double fw = tall ? box.h : box.w, fh = tall ? box.w : box.h;
    final double scale = math.min(s.width / fw, s.height / fh) * foodBleed;
    final double side = box.imageSize * scale;
    final Offset c = box.centre * scale;
    final Rect image = Rect.fromLTWH(
      s.center.dx - c.dx,
      s.center.dy - c.dy,
      side,
      side,
    );
    return FoodPlacement._(
      imageRect: image,
      foodCentre: c - Offset(side / 2, side / 2),
      quarterTurns: tall ? 1 : 0,
    );
  }

  /// The plate's 3D angle: lean back by [tilt], turn on the table by [turn].
  ///
  /// The start-edge end (protein) is turned toward the guest, so it reads as
  /// the nearer end: anticlockwise in LTR, clockwise in RTL. Order matters:
  /// rotateX is outermost, so the plate turns on the table, then tilts.
  static Matrix4 transform({
    required TextDirection direction,
    required double perspective,
    Offset lean = Offset.zero,
    double swing = 0,
  }) {
    final double sign = direction == TextDirection.ltr ? -1 : 1;
    return Matrix4.identity()
      ..setEntry(3, 2, perspective)
      ..rotateX(tilt + lean.dy)
      ..rotateY(lean.dx)
      ..rotateZ(sign * turn + swing);
  }
}
