import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/cart_checkout/domain/delivery_address.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/plate_title.dart';
import 'package:mawzoon/features/cart_checkout/domain/saved_places.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';

final PlateSelection _chicken = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);
final PlateSelection _salmon = PlateSelection.empty
    .select(MawzoonCatalog.grilledSalmon)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

OrderDraft _draft(
  List<PlateSelection> plates, {
  FulfilmentMode mode = FulfilmentMode.pickup,
}) =>
    OrderDraft(
      plates: plates,
      mode: mode,
      payment: PaymentMethod.counter,
      address: mode == FulfilmentMode.delivery ? SavedPlaces.home : null,
    );

void main() {
  group('price', () {
    test('plates add up: each carries its own upgrades', () {
      final OrderDraft d = _draft(<PlateSelection>[_salmon, _chicken]);
      expect(d.platePrices, <Money>[const Money(5500), const Money(4900)]);
      expect(d.price.total, const Money(10400));
      expect(d.price.plateCount, 2);
    });

    test('an Athletic plate adds its uplift on its own plate only', () {
      final PlateSelection big =
          _chicken.copyWith(scale: PortionScale.athleticLoad);
      final OrderDraft d = _draft(<PlateSelection>[_chicken, big]);
      expect(d.platePrices, <Money>[
        const Money(4900),
        const Money(4900) + PriceBreakdown.athleticLoadUplift,
      ]);
    });

    test('delivery is charged once for the order', () {
      final OrderDraft d = _draft(
        <PlateSelection>[_chicken, _chicken],
        mode: FulfilmentMode.delivery,
      );
      expect(d.price.deliveryFee, PriceBreakdown.standardDeliveryFee);
      expect(
        d.price.total,
        const Money(9800) + PriceBreakdown.standardDeliveryFee,
      );
    });

    test('a single plate prices exactly as it did before', () {
      final PriceBreakdown one = PriceBreakdown.forPlate(
        selection: _salmon,
        mode: FulfilmentMode.pickup,
      );
      expect(one.total, const Money(5500));
      expect(one.lines().map(((LocalizedText, Money) l) => l.$1.ar), <String>[
        'الطبق',
        'إضافات المكوّنات',
      ]);
    });

    test('several plates read as one counted line, then delivery', () {
      final PriceBreakdown two = PriceBreakdown.forPlates(
        plates: <PlateSelection>[_salmon, _chicken],
        mode: FulfilmentMode.delivery,
      );
      final List<(LocalizedText, Money)> lines = two.lines();
      expect(lines.map(((LocalizedText, Money) l) => l.$1.ar), <String>[
        'طبقان',
        'التوصيل',
      ]);
      expect(lines.first.$2, const Money(10400));
      expect(
        lines.fold(Money.zero, (Money a, (LocalizedText, Money) l) => a + l.$2),
        two.total,
        reason: 'the lines add up to the total',
      );
    });

    test('plate title is the chef plate\'s name, else the three parts', () {
      final PlateSelection custom = PlateSelection.empty
          .select(MawzoonCatalog.grilledSalmon)
          .select(MawzoonCatalog.wholeBulgur)
          .select(MawzoonCatalog.mediterraneanSumacSalad);
      expect(
        plateTitleAr(custom),
        <String>[
          MawzoonCatalog.grilledSalmon.name.ar,
          MawzoonCatalog.wholeBulgur.name.ar,
          MawzoonCatalog.mediterraneanSumacSalad.name.ar,
        ].join(' · '),
      );
    });
  });

  group('the cart', () {
    test('removing a plate keeps the others, in order', () {
      final OrderDraft three =
          _draft(<PlateSelection>[_salmon, _chicken, _salmon]);
      expect(
        three.withoutPlate(1)!.plates,
        <PlateSelection>[_salmon, _salmon],
      );
    });

    test('removing the last plate leaves nothing to order', () {
      expect(_draft(<PlateSelection>[_chicken]).withoutPlate(0), isNull);
    });

    test('a position that is not there removes nothing', () {
      final OrderDraft d = _draft(<PlateSelection>[_chicken, _salmon]);
      expect(d.withoutPlate(5), isNull);
      expect(d.withoutPlate(-1), isNull);
    });

    test('the order-level choices survive removing a plate', () {
      final OrderDraft d = _draft(<PlateSelection>[_chicken, _salmon])
          .withCoupon('FIRST20')
          .withCredit(use: false)
          .withPhone('+972501234567');
      final OrderDraft left = d.withoutPlate(0)!;
      expect(left.couponCode, 'FIRST20');
      expect(left.useCredit, isFalse);
      expect(left.phone, '+972501234567');
    });

    test('two drafts are equal only if every plate matches', () {
      expect(
        _draft(<PlateSelection>[_chicken, _salmon]),
        _draft(<PlateSelection>[_chicken, _salmon]),
      );
      expect(
        _draft(<PlateSelection>[_chicken, _salmon]),
        isNot(_draft(<PlateSelection>[_chicken, _chicken])),
      );
      expect(
        _draft(<PlateSelection>[_chicken]),
        isNot(_draft(<PlateSelection>[_chicken, _chicken])),
      );
    });
  });

  group('can it be placed', () {
    test('every plate must be complete, not just the first', () {
      final OrderDraft d = _draft(<PlateSelection>[
        _chicken,
        PlateSelection.empty.select(MawzoonCatalog.grilledSalmon),
      ]);
      expect(d.blocker, isNotNull);
      expect(d.isPlaceable, isFalse);
    });

    test('a component gone from the second plate blocks the order, by name',
        () {
      final MenuAvailability gone = MenuAvailability(<String, StockStatus>{
        MawzoonCatalog.grilledSalmon.id: const SoldOut(
          reason: SoldOutReason.belowSafetyBuffer,
          portionsRemaining: 0,
        ),
      });
      final OrderDraft d = _draft(<PlateSelection>[_chicken, _salmon]);
      expect(d.isPlaceableIn(gone), isFalse);
      expect(
        d.blockerIn(gone)!.ar,
        contains(MawzoonCatalog.grilledSalmon.name.ar),
      );
      expect(_draft(<PlateSelection>[_chicken]).isPlaceableIn(gone), isTrue);
    });
  });
}
