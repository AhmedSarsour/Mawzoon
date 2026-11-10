import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/stock_status.dart';
import '../../../core/nutrition/nutritional_summary.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../../core/pricing/money.dart';
import '../../plate_builder/domain/plate_selection.dart';
import 'delivery_address.dart';

/// What one plate costs, itemised.
///
/// Itemised rather than reduced to a total, because a guest who sees a figure
/// they did not expect should be able to find out why without contacting
/// anyone. Every line here is derived; nothing is stored.
///
/// Prices include VAT (Israeli consumer law: the price shown is the price
/// paid), so the VAT is extracted from the total, not added on top.
final class PriceBreakdown {
  const PriceBreakdown._({
    required this.base,
    required this.componentSurcharges,
    required this.loadUplift,
    required this.deliveryFee,
    required this.tax,
    this.plateCount = 1,
  });

  /// Prices [selection] for [mode].
  factory PriceBreakdown.forPlate({
    required PlateSelection selection,
    required FulfilmentMode mode,
  }) =>
      PriceBreakdown.forPlates(
        plates: <PlateSelection>[selection],
        mode: mode,
      );

  /// Prices several plates for [mode]. Delivery is charged once per order, not
  /// per plate (`place_order` does the same).
  factory PriceBreakdown.forPlates({
    required List<PlateSelection> plates,
    required FulfilmentMode mode,
  }) {
    final Money surcharges = Money.sum(<Money>[
      for (final PlateSelection p in plates) Money(p.surchargeMinorUnits),
    ]);
    final Money uplift = Money.sum(<Money>[
      for (final PlateSelection p in plates) _upliftFor(p),
    ]);
    final Money delivery =
        mode == FulfilmentMode.delivery ? standardDeliveryFee : Money.zero;
    final Money base = basePlatePrice * plates.length;
    final Money total = base + surcharges + uplift + delivery;

    return PriceBreakdown._(
      plateCount: plates.length,
      base: base,
      componentSurcharges: surcharges,
      loadUplift: uplift,
      deliveryFee: delivery,
      tax: total.includedTax(vatBasisPoints),
    );
  }

  /// The price of any plate before its components are counted.
  static const Money basePlatePrice = Money(4900);

  static Money _upliftFor(PlateSelection plate) => switch (plate.scale) {
        PortionScale.standardBalance => Money.zero,
        PortionScale.athleticLoad => athleticLoadUplift,
      };

  /// What one plate costs on its own: base, upgrades and uplift, no delivery.
  /// The figure the Duo/Family and plan-plate maths work from.
  static Money plateOnly(PlateSelection plate) =>
      basePlatePrice + Money(plate.surchargeMinorUnits) + _upliftFor(plate);

  /// A flat uplift for the Athletic Load. The guest is buying a bigger plate,
  /// not auditing a scale ticket.
  static const Money athleticLoadUplift = Money(1500);

  /// What delivery costs when the guest chooses it.
  static const Money standardDeliveryFee = Money(1200);

  /// Israeli VAT, in basis points (1800 = 18%). 0 for an exempt dealer
  /// (עוסק פטור). Mirrored in `public.pricing.vat_basis_points`.
  static const int vatBasisPoints = 1800;

  /// How many plates this prices.
  final int plateCount;

  /// The plates before components (the base price once per plate).
  final Money base;

  /// Upcharges for the chosen components.
  final Money componentSurcharges;

  /// The Athletic Load uplift, or zero.
  final Money loadUplift;

  /// Delivery, or zero for pickup.
  final Money deliveryFee;

  /// The VAT already inside [total].
  final Money tax;

  /// What the guest pays, VAT included.
  Money get total => base + componentSurcharges + loadUplift + deliveryFee;

  /// The charges a receipt shows, in order, skipping the zero ones. They add
  /// up to [total]; VAT is inside them, not another line ([includedTaxNote]).
  ///
  /// A row reading "Delivery 0.00" on a pickup order is noise pretending to be
  /// transparency.
  List<(LocalizedText, Money)> lines() => plateCount > 1
      ? <(LocalizedText, Money)>[
          // Each plate's own price sits on its row in the cart; here they are
          // one line, so the discount below it is read against a single figure.
          (
            LocalizedText(
              ar: arabicPlates(plateCount),
              en: '$plateCount plates',
            ),
            base + componentSurcharges + loadUplift,
          ),
          if (!deliveryFee.isZero)
            (const LocalizedText(ar: 'التوصيل', en: 'Delivery'), deliveryFee),
        ]
      : <(LocalizedText, Money)>[
        (const LocalizedText(ar: 'الطبق', en: 'Plate'), base),
        if (!componentSurcharges.isZero)
          (
            const LocalizedText(
              ar: 'إضافات المكوّنات',
              en: 'Component upgrades',
            ),
            componentSurcharges
          ),
        if (!loadUplift.isZero)
          (
            const LocalizedText(ar: 'الحِمل الرياضي', en: 'Athletic Load'),
            loadUplift
          ),
        if (!deliveryFee.isZero)
          (const LocalizedText(ar: 'التوصيل', en: 'Delivery'), deliveryFee),
      ];

  /// "Includes 18% VAT: 7.47 ₪" — or null with no VAT (exempt dealer).
  (LocalizedText, Money)? get includedTaxNote {
    if (vatBasisPoints == 0) return null;
    final String rate = vatBasisPoints % 100 == 0
        ? '${vatBasisPoints ~/ 100}'
        : (vatBasisPoints / 100).toString();
    return (
      LocalizedText(ar: 'يشمل ضريبة $rate%', en: 'Includes $rate% VAT'),
      tax,
    );
  }

  @override
  String toString() => 'PriceBreakdown(total: $total)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PriceBreakdown &&
          other.plateCount == plateCount &&
          other.base == base &&
          other.componentSurcharges == componentSurcharges &&
          other.loadUplift == loadUplift &&
          other.deliveryFee == deliveryFee &&
          other.tax == tax;

  @override
  int get hashCode => Object.hash(
        plateCount,
        base,
        componentSurcharges,
        loadUplift,
        deliveryFee,
        tax,
      );
}

/// An order the guest has not placed yet.
///
/// Immutable, like everything else in the domain: each change to the sheet
/// produces a new draft, so the sheet can never show a total computed from a
/// selection that has since changed underneath it.
///
/// One or more plates. Order-level choices (how it leaves, payment, coupon)
/// apply to all of them.
final class OrderDraft {
  /// Creates a draft.
  const OrderDraft({
    required this.plates,
    required this.mode,
    required this.payment,
    this.address,
    this.note,
    this.phone,
    this.couponCode,
    this.useCredit = true,
  });

  /// The most plates an order holds when the server hasn't said otherwise
  /// (`offer_settings.max_plates`). The server enforces its own number.
  static const int defaultMaxPlates = 4;

  /// The plates being ordered, in the order the guest added them. Never empty:
  /// the sheet closes when the last one is removed.
  final List<PlateSelection> plates;

  /// Delivery or pickup.
  final FulfilmentMode mode;

  /// How the guest is paying.
  final PaymentMethod payment;

  /// Where it goes. Required for delivery, meaningless for pickup.
  final DeliveryAddress? address;

  /// A note for the kitchen.
  final String? note;

  /// The guest's mobile, normalised (`+9725XXXXXXXX`; see `israeliMobile`).
  /// Required for delivery, so the driver can call; optional for pickup.
  final String? phone;

  /// The coupon the guest typed. The server decides whether it applies: a bigger
  /// discount beats it, and then it isn't spent.
  final String? couponCode;

  /// Whether prepaid plates may be spent on this order.
  final bool useCredit;

  /// The first plate. For the things that think in one meal (the post-meal
  /// reflection); anything that sells or cooks goes through [plates].
  PlateSelection get firstPlate => plates.first;

  /// The first plate's nutrition, for the same one-meal readers.
  NutritionalSummary get summary => firstPlate.summary;

  /// What each plate costs on its own (no delivery), in cart order. The
  /// discount engine works from these.
  List<Money> get platePrices => <Money>[
        for (final PlateSelection p in plates) PriceBreakdown.plateOnly(p),
      ];

  /// The itemised price of the whole order.
  PriceBreakdown get price =>
      PriceBreakdown.forPlates(plates: plates, mode: mode);

  /// The first plate's components, in build order.
  List<IngredientOption> get components => componentsOf(firstPlate);

  /// [plate]'s components, in build order.
  static List<IngredientOption> componentsOf(PlateSelection plate) =>
      <IngredientOption>[
        if (plate.protein != null) plate.protein!,
        if (plate.carb != null) plate.carb!,
        if (plate.fiber != null) plate.fiber!,
      ];

  /// Whether this draft can be placed.
  ///
  /// Three conditions, and the sheet never has to guess which one is missing:
  /// a complete plate, and for delivery, somewhere to deliver it.
  bool get isPlaceable => isPlaceableIn(MenuAvailability.everything);

  /// Whether this draft can be placed against [availability].
  bool isPlaceableIn(MenuAvailability availability) =>
      blockerIn(availability) == null;

  /// Components on any plate the kitchen can no longer make.
  ///
  /// The plates themselves are never edited to remove them. A guest who
  /// assembled something while the last tray of it was being sold has not made
  /// a mistake, and silently deleting their choice at the payment step is how
  /// an app gets accused of changing an order. They are told which one, by
  /// name, and they change it.
  List<IngredientOption> unavailableIn(MenuAvailability availability) =>
      <IngredientOption>[
        for (final PlateSelection plate in plates)
          for (final IngredientOption component in componentsOf(plate))
            if (!availability.canOrder(component.id)) component,
      ];

  /// Why the order cannot be placed, or `null` when it can.
  LocalizedText? get blocker => blockerIn(MenuAvailability.everything);

  /// Why the order cannot be placed against [availability], or `null`.
  ///
  /// Order matters. An incomplete plate is the guest's next step whatever the
  /// store says, so it is reported first; being told a component is off while
  /// two compartments are still empty is an answer to a question nobody asked.
  LocalizedText? blockerIn(MenuAvailability availability) {
    if (plates.any((PlateSelection p) => !p.isComplete)) {
      return const LocalizedText(
        ar: 'أكمل أقسام الطبق الثلاثة',
        en: 'Finish all three compartments',
      );
    }
    final List<IngredientOption> gone = unavailableIn(availability);
    if (gone.isNotEmpty) return soldOutBlocker(gone.first);
    if (mode == FulfilmentMode.delivery && address == null) {
      return needsAddressBlocker;
    }
    if (mode == FulfilmentMode.delivery && phone == null) {
      return needsPhoneBlocker;
    }
    if (mode == FulfilmentMode.delivery && payment.pickupOnly) {
      return PaymentMethod.pickupOnlyReason;
    }
    return null;
  }

  /// What the guest reads when a delivery has no number to call.
  static const LocalizedText needsPhoneBlocker = LocalizedText(
    ar: 'أضف رقم جوالك للتوصيل',
    en: 'Add your phone number for delivery',
  );

  /// What the guest reads when [component] can't be made any more — locally
  /// or because the kitchen's server said so at the last moment.
  static LocalizedText soldOutBlocker(IngredientOption component) =>
      LocalizedText(
        ar: 'نفد ${component.name.ar} — اختر بديلًا',
        en: '${component.name.en} just sold out — pick another',
      );

  /// What the guest reads when a delivery has nowhere to go.
  static const LocalizedText needsAddressBlocker = LocalizedText(
    ar: 'اختر عنوان التوصيل',
    en: 'Choose a delivery address',
  );

  /// A copy for [next] mode. Moving to delivery swaps a pickup-only payment
  /// for card, so the guest isn't left holding a choice that can't work.
  OrderDraft withMode(FulfilmentMode next) => copyWith(
        mode: next,
        payment: next == FulfilmentMode.delivery && payment.pickupOnly
            ? PaymentMethod.card
            : null,
      );

  /// Returns a copy with the given fields replaced.
  ///
  /// [address] is kept when omitted; switching to pickup does not discard it,
  /// so a guest who changes their mind twice does not have to pick it again.
  OrderDraft copyWith({
    List<PlateSelection>? plates,
    FulfilmentMode? mode,
    PaymentMethod? payment,
    DeliveryAddress? address,
    String? note,
  }) =>
      OrderDraft(
        plates: plates ?? this.plates,
        mode: mode ?? this.mode,
        payment: payment ?? this.payment,
        address: address ?? this.address,
        note: note ?? this.note,
        phone: phone,
        couponCode: couponCode,
        useCredit: useCredit,
      );

  /// A copy without the plate at [index]. Null when it was the last one: the
  /// order is empty, and the sheet goes back to the builder.
  OrderDraft? withoutPlate(int index) {
    if (index < 0 || index >= plates.length || plates.length == 1) return null;
    return copyWith(
      plates: <PlateSelection>[
        for (int i = 0; i < plates.length; i++)
          if (i != index) plates[i],
      ],
    );
  }

  /// A copy with [code] as its coupon; null removes it.
  OrderDraft withCoupon(String? code) => OrderDraft(
        plates: plates,
        mode: mode,
        payment: payment,
        address: address,
        note: note,
        phone: phone,
        couponCode: code,
        useCredit: useCredit,
      );

  /// A copy that does or doesn't spend prepaid plates.
  OrderDraft withCredit({required bool use}) => OrderDraft(
        plates: plates,
        mode: mode,
        payment: payment,
        address: address,
        note: note,
        phone: phone,
        couponCode: couponCode,
        useCredit: use,
      );

  @override
  String toString() => 'OrderDraft(${plates.length} plates, ${mode.name}, '
      '${payment.name}, ${price.total})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OrderDraft &&
          listEquals(other.plates, plates) &&
          other.mode == mode &&
          other.payment == payment &&
          other.address == address &&
          other.note == note &&
          other.phone == phone &&
          other.couponCode == couponCode &&
          other.useCredit == useCredit;

  /// A copy with [phone] replaced — including by null, which [copyWith]
  /// can't express.
  OrderDraft withPhone(String? phone) => OrderDraft(
        plates: plates,
        mode: mode,
        payment: payment,
        address: address,
        note: note,
        phone: phone,
        couponCode: couponCode,
        useCredit: useCredit,
      );

  @override
  int get hashCode => Object.hash(
        Object.hashAll(plates),
        mode,
        payment,
        address,
        note,
        phone,
        couponCode,
        useCredit,
      );
}
