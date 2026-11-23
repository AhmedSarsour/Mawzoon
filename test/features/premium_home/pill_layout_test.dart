import 'dart:io';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:flutter/rendering.dart' show Matrix4, MatrixUtils;
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/menu/ingredient_option.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/plate_segment.dart';
import 'package:mawzoon/features/premium_home/domain/food_bounds.g.dart';
import 'package:mawzoon/features/premium_home/domain/pill_layout.dart';

const Size plate = Size(343, 343 / PillLayout.pillRatio);
const List<TextDirection> both = <TextDirection>[
  TextDirection.ltr,
  TextDirection.rtl,
];

/// The food's own rect on the plate (ignores the turn for a tall food).
Rect foodRect(FoodPlacement p, FoodBox b) {
  final double s = p.imageRect.width / b.imageSize;
  final bool tall = p.quarterTurns.isOdd;
  // From the measured box, not from p.foodCentre: an independent check.
  // A quarter turn about the food's centre leaves that centre in place.
  final Offset c = p.imageRect.topLeft + b.centre * s;
  expect(
    (p.imageRect.center + p.foodCentre - c).distance,
    lessThan(1e-9),
    reason: 'rotation origin',
  );
  return Rect.fromCenter(
    center: c,
    width: (tall ? b.h : b.w) * s,
    height: (tall ? b.w : b.h) * s,
  );
}

void main() {
  group('slots', () {
    for (final TextDirection d in both) {
      test('fill the well 40/35/25 with no gaps ($d)', () {
        final Rect well = PillLayout.well(plate);
        final List<Rect> s = PlateSegment.values
            .map((PlateSegment g) => PillLayout.slot(plate, g, d))
            .toList();
        expect(s.map((Rect r) => r.width / well.width).toList(), <Matcher>[
          closeTo(0.40, 1e-9),
          closeTo(0.35, 1e-9),
          closeTo(0.25, 1e-9),
        ]);
        // Neighbours touch: each slot's inner edge is the next one's outer edge.
        for (int i = 0; i < 2; i++) {
          final double shared = d == TextDirection.ltr
              ? s[i].right - s[i + 1].left
              : s[i + 1].right - s[i].left;
          expect(shared, closeTo(0, 1e-9));
        }
        final Rect union = s.reduce((Rect a, Rect b) => a.expandToInclude(b));
        expect(union.left, closeTo(well.left, 1e-9));
        expect(union.right, closeTo(well.right, 1e-9));
      });
    }

    test('protein sits at the start edge', () {
      final Rect well = PillLayout.well(plate);
      expect(
        PillLayout.slot(plate, PlateSegment.protein, TextDirection.ltr).left,
        closeTo(well.left, 1e-9),
      );
      expect(
        PillLayout.slot(plate, PlateSegment.protein, TextDirection.rtl).right,
        closeTo(well.right, 1e-9),
      );
    });
  });

  group('food fit', () {
    for (final IngredientOption o in MawzoonCatalog.all) {
      final String? asset = o.imageAsset;
      if (asset == null) continue;
      for (final TextDirection d in both) {
        test('${o.id} fills its slot, centred ($d)', () {
          final FoodBox b = foodBounds[asset]!;
          final Rect slot = PillLayout.slot(plate, o.segment, d);
          final Rect food =
              foodRect(PillLayout.place(plate, o.segment, b, d), b);
          expect(food.center.dx, closeTo(slot.center.dx, 1e-6));
          expect(food.center.dy, closeTo(slot.center.dy, 1e-6));
          // No gap: the food reaches past the slot on its limiting side.
          final double cover =
              (food.width / slot.width) > (food.height / slot.height)
                  ? food.width / slot.width
                  : food.height / slot.height;
          expect(cover, closeTo(PillLayout.foodBleed, 1e-9));
        });
      }
    }

    test('only tall food is turned', () {
      expect(
        foodBounds['assets/food/components/protein_grilled_salmon.webp']!
            .isTall,
        isTrue,
      );
      expect(
        foodBounds['assets/food/components/protein_herb_grilled_breast.webp']!
            .isTall,
        isFalse,
      );
    });
  });

  group('3D angle', () {
    for (final TextDirection d in both) {
      test('protein end turns toward the guest ($d)', () {
        final Matrix4 m =
            PillLayout.transform(direction: d, perspective: 0.001);
        Offset projected(PlateSegment g) => MatrixUtils.transformPoint(
              m,
              PillLayout.slot(plate, g, d).center - plate.center(Offset.zero),
            );
        // Lower on screen = nearer the guest.
        expect(
          projected(PlateSegment.protein).dy,
          greaterThan(projected(PlateSegment.vitalFiber).dy),
        );
      });
    }
  });

  group('food bounds table', () {
    test('every catalogue photo is measured and fresh', () {
      for (final IngredientOption o in MawzoonCatalog.all) {
        final String? asset = o.imageAsset;
        if (asset == null) continue;
        final FoodBox? b = foodBounds[asset];
        expect(
          b,
          isNotNull,
          reason:
              '$asset not measured: run `dart run tool/gen_food_bounds.dart`',
        );
        final String print = sha256
            .convert(File(asset).readAsBytesSync())
            .toString()
            .substring(0, 16);
        expect(
          b!.fingerprint,
          print,
          reason: '$asset changed: run `dart run tool/gen_food_bounds.dart`',
        );
        expect(b.x + b.w, lessThanOrEqualTo(b.imageSize));
        expect(b.y + b.h, lessThanOrEqualTo(b.imageSize));
      }
    });
  });
}
