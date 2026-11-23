import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/launch_switches.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/menu/menu_scope.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';
import '../../../ui_primitives/controls/macro_capsule.dart';
import '../../../ui_primitives/controls/mawzoon_input_decoration.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../services/idempotency_key.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/application/offers_controller.dart';
import '../../offers/domain/deal_copy.dart';
import '../../offers/domain/offer_copy.dart';
import '../../offers/domain/offer_rules.dart';
import '../../offers/domain/offers.dart';
import '../../offers/presentation/offers_scope.dart';
import '../../account/presentation/privacy_notice.dart';
import '../../offers/presentation/verify_flow.dart';
import '../../curated_menu/domain/signature_match.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../../plate_builder/domain/plate_selection.dart';
import '../../premium_home/presentation/real_plate.dart';
import '../domain/delivery_address.dart';
import '../domain/guest_phone.dart';
import '../domain/order_draft.dart';
import '../domain/order_placement.dart';
import '../domain/saved_places.dart';
import 'order_gateway_scope.dart';

/// What the checkout ended with.
final class CheckoutResult {
  /// Creates a result.
  const CheckoutResult({
    required this.draft,
    this.placed,
    this.openOrderId,
    this.addPlate = false,
    this.emptied = false,
    this.rewardDeclined = false,
    this.wonKind,
  });

  /// What the winning discount was when it was a welcome / stamp reward; the
  /// receipt needs to know a stamp plate was free.
  final RewardKind? wonKind;

  /// The guest took the auto-applied reward off. Kept for this cart only, so
  /// reopening the sheet after "add a plate" doesn't put it back.
  final bool rewardDeclined;

  /// The order as the guest confirmed it.
  final OrderDraft draft;

  /// The guest tapped "add a plate": nothing was placed, [draft] holds the
  /// plates so far, and the builder opens for the next one.
  final bool addPlate;

  /// The guest removed the last plate: nothing is left to order.
  final bool emptied;

  /// The kitchen's answer, or null when no [OrderGatewayScope] was present
  /// (a test or preview confirming locally).
  final OrderPlaced? placed;

  /// Set when the server refused because this guest already has an unpaid
  /// order: the home screen opens that one instead.
  final String? openOrderId;
}

/// Opens the checkout sheet for [plates] and returns the placed order.
///
/// Returns `null` if the guest dismissed it. With an [OrderGatewayScope] above
/// it, the sheet only closes once the kitchen has the order.
///
/// [phone] is the guest's remembered mobile, if any: delivery then needs no
/// typing at all. [allowAddPlate] is off on a shared kiosk, which sells one
/// plate at a time.
Future<CheckoutResult?> showCheckoutSheet(
  BuildContext context, {
  required List<PlateSelection> plates,
  String? phone,
  bool offerDelivery = LaunchSwitches.delivery,
  bool offerCard = LaunchSwitches.cardPayment,
  bool allowAddPlate = true,
  LocalizedText? notice,
  bool rewardDeclined = false,
}) {
  return showModalBottomSheet<CheckoutResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    // Lifts the sheet above the keyboard while the phone field is in use.
    builder: (BuildContext context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: CheckoutSheet(
        plates: plates,
        phone: phone,
        offerDelivery: offerDelivery,
        offerCard: offerCard,
        allowAddPlate: allowAddPlate,
        notice: notice,
        rewardDeclined: rewardDeclined,
      ),
    ),
  );
}

/// The checkout sheet.
///
/// ## Two taps
///
/// The sheet opens already answerable: the default address is selected, the
/// fastest payment method is selected, and the total is already computed. The
/// guest's second tap places the order. Everything else on the sheet is there
/// to be *changed*, not to be filled in — which is the difference between a
/// checkout and a form.
///
/// Nothing here asks for a card number. A hungry person typing sixteen digits
/// is a hungry person abandoning an order.
class CheckoutSheet extends StatefulWidget {
  /// Creates the sheet.
  const CheckoutSheet({
    required this.plates,
    this.phone,
    this.offerDelivery = LaunchSwitches.delivery,
    this.offerCard = LaunchSwitches.cardPayment,
    this.allowAddPlate = true,
    this.notice,
    this.rewardDeclined = false,
    super.key,
  });

  /// One line above the cart, e.g. plates "order again" could not rebuild.
  final LocalizedText? notice;

  /// The guest already removed the auto-applied reward from this cart.
  final bool rewardDeclined;

  /// The plates being ordered, in cart order.
  final List<PlateSelection> plates;

  /// Whether "add a plate" is offered. Off for the kiosk.
  final bool allowAddPlate;

  /// The guest's remembered mobile (normalised), or null the first time.
  final String? phone;

  /// Whether delivery is offered. Off: pickup only, no mode switch shown.
  final bool offerDelivery;

  /// Whether paying by card in the app is offered.
  final bool offerCard;

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  late OrderDraft _draft = OrderDraft(
    plates: widget.plates,
    mode:
        widget.offerDelivery ? FulfilmentMode.delivery : FulfilmentMode.pickup,
    // Preselected. A checkout that opens with nothing chosen has quietly made
    // the guest do the work twice.
    payment: widget.offerDelivery && widget.offerCard
        ? PaymentMethod.card
        : PaymentMethod.counter,
    address: SavedPlaces.defaultAddress,
    phone: widget.phone,
  );

  bool _placing = false;

  /// Once the cart has held 2 plates it stays a list, so taking plates out
  /// one by one ends at an empty cart (back to the builder), never at a
  /// single-plate card with nothing to remove.
  late final bool _cartMode = widget.plates.length > 1;

  /// A remembered phone reads as one line until the guest asks to change it.
  late bool _editingPhone = widget.phone == null;
  late final TextEditingController _phoneText =
      TextEditingController(text: localPart(widget.phone));

  /// One key per order attempt. Kept while an attempt's outcome is unknown,
  /// so a retry after a lost answer finds the first order instead of making a
  /// second one.
  String _idempotencyKey = newIdempotencyKey();
  bool _outcomeUnknown = false;

  /// The kitchen's refusal, shown on the button until the guest changes
  /// something.
  LocalizedText? _refusal;

  /// Shown on a still-live button: try again.
  LocalizedText? _retryNotice;

  // Coupon (O4). The terms are the server's answer to `check_coupon`; the
  // total shown is a preview and the server re-prices on placing.
  final TextEditingController _couponText = TextEditingController();
  bool _couponOpen = false;
  bool _checkingCoupon = false;
  CouponTerms? _couponTerms;
  LocalizedText? _couponNote;
  bool _couponNoteIsError = false;
  bool _askedOffers = false;

  /// The guest took the welcome / stamp reward off this cart: don't put it
  /// back by itself (the tap chip stays, to undo).
  late bool _rewardDeclined = widget.rewardDeclined;

  /// The reward code the sheet already tried to apply by itself, so a refusal
  /// or a removal is never retried in a loop.
  String? _autoTried;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // One quiet retry if the offers never loaded; the sheet works without them.
    final OffersController? offers = OffersScope.peek(context)?.controller;
    if (!_askedOffers && offers != null && offers.snapshot == null) {
      _askedOffers = true;
      offers.load();
    }
    _maybeAutoApply(OffersScope.maybeOf(context)?.controller);
  }

  /// Puts the best welcome / stamp reward in the coupon slot with no tap. It
  /// is an ordinary coupon code: the server still checks it and picks the one
  /// best discount. Quiet on refusal (the tap chip is still there).
  void _maybeAutoApply(OffersController? offers) {
    final OffersSnapshot? snap = offers?.snapshot;
    final DateTime? now = offers?.serverNow;
    if (offers == null ||
        snap == null ||
        now == null ||
        _rewardDeclined ||
        _checkingCoupon ||
        _draft.couponCode != null) {
      return;
    }
    final OfferReward? reward = autoReward(snap, now);
    if (reward == null || reward.code == _autoTried) return;
    _autoTried = reward.code;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      setState(() => _checkingCoupon = true);
      final CouponCheck? check = await offers.checkCoupon(reward.code);
      if (!mounted) return;
      setState(() {
        _checkingCoupon = false;
        if (check is CouponAccepted && _draft.couponCode == null) {
          _couponTerms = check.terms;
          _couponNote = null;
        }
      });
      if (check is CouponAccepted && _draft.couponCode == null) {
        _update(_draft.withCoupon(reward.code), haptic: false);
      }
    });
  }

  @override
  void dispose() {
    _phoneText.dispose();
    _couponText.dispose();
    super.dispose();
  }

  /// Checks the typed code. A phone proof comes first when the account has
  /// none; skipping it just leaves the order at full price.
  Future<void> _applyCoupon() async {
    final String code = _couponText.text.trim().toUpperCase();
    final OffersScope? scope = OffersScope.peek(context);
    if (code.isEmpty || scope == null || _checkingCoupon) return;
    setState(() {
      _checkingCoupon = true;
      _couponNote = null;
    });
    final OffersController offers = scope.controller;
    CouponCheck? check;
    if (offers.snapshot?.phoneVerified == false) {
      check = const CouponRefused(CouponRefusal.phoneUnverified);
    } else {
      check = await offers.checkCoupon(code);
    }
    if (!mounted) return;
    if (check is CouponRefused &&
        check.reason == CouponRefusal.phoneUnverified &&
        scope.verifier != null) {
      final String? phone = await verifyPhoneAndClaim(
        context,
        reason: const LocalizedText(
          ar: 'نؤكد رقمك مرة واحدة حتى لا يُستخدم الكوبون مرتين',
          en: "We confirm your number once so a coupon can't be used twice",
        ),
      );
      if (!mounted) return;
      if (phone == null) {
        setState(() => _checkingCoupon = false);
        return;
      }
      check = await offers.checkCoupon(code);
      if (!mounted) return;
    }
    setState(() {
      _checkingCoupon = false;
      switch (check) {
        case CouponAccepted(:final CouponTerms terms):
          _couponTerms = terms;
          _couponNote = null;
        case CouponRefused(:final CouponRefusal reason):
          _couponTerms = null;
          _couponNote = couponRefusalText(reason);
          _couponNoteIsError = true;
        case null:
          // Unreachable: the order goes ahead at full price.
          _couponTerms = null;
          _couponNote = const LocalizedText(
            ar: 'تعذّر التحقق من الكوبون الآن. يمكنك الطلب بالسعر الكامل',
            en: "Couldn't check the coupon now. You can order at full price",
          );
          _couponNoteIsError = true;
      }
    });
    _update(_draft.withCoupon(_couponTerms == null ? null : code));
  }

  void _removeCoupon() {
    final OffersSnapshot? snap =
        OffersScope.peek(context)?.controller.snapshot;
    final RewardKind? kind = _appliedKind(snap);
    if (kind == RewardKind.welcome || kind == RewardKind.stamp) {
      _rewardDeclined = true;
    }
    _couponText.clear();
    setState(() {
      _couponTerms = null;
      _couponNote = null;
    });
    _update(_draft.withCoupon(null));
  }

  /// What kind of reward the coupon in the slot is, or null for a typed code.
  RewardKind? _appliedKind(OffersSnapshot? snap) {
    final String? code = _draft.couponCode;
    if (code == null || snap == null) return null;
    for (final OfferReward r in snap.rewards) {
      if (r.code == code) return r.kind;
    }
    return null;
  }

  /// Typing is not a choice: no haptic per keystroke.
  void _typePhone(String text) => _update(
        _draft.withPhone(israeliMobile(text)),
        haptic: false,
      );

  void _update(OrderDraft next, {bool haptic = true}) {
    if (next == _draft) return;
    if (haptic) MawzoonHaptics.selection();
    setState(() {
      _draft = next;
      _refusal = null;
      _retryNotice = null;
      if (!_outcomeUnknown) _idempotencyKey = newIdempotencyKey();
    });
  }

  /// Takes plate [index] out. The last one leaving closes the sheet.
  void _removePlate(int index) {
    final OrderDraft? next = _draft.withoutPlate(index);
    if (next == null) {
      MawzoonHaptics.selection();
      Navigator.of(context).pop(CheckoutResult(rewardDeclined: _rewardDeclined, draft: _draft, emptied: true));
      return;
    }
    _update(next);
  }

  /// Back to the builder for one more plate; the plates so far travel back.
  void _addPlate() {
    MawzoonHaptics.selection();
    Navigator.of(context).pop(CheckoutResult(rewardDeclined: _rewardDeclined, draft: _draft, addPlate: true));
  }

  /// A reward from the offers snapshot goes into the coupon field and is
  /// checked like a typed code: one tap.
  Future<void> _useReward(String code) async {
    _couponText.text = code;
    setState(() => _couponOpen = true);
    await _applyCoupon();
  }

  Future<void> _place() async {
    if (!_draft.isPlaceableIn(MenuScope.of(context).availability) ||
        _placing ||
        _refusal != null) {
      return;
    }
    final OrderGatewayScope? scope = OrderGatewayScope.maybeOf(context);
    setState(() {
      _placing = true;
      _retryNotice = null;
    });
    MawzoonHaptics.medium();
    if (scope == null) {
      Navigator.of(context).pop(CheckoutResult(rewardDeclined: _rewardDeclined, draft: _draft));
      return;
    }

    final PlaceOrderOutcome outcome = await scope.gateway.place(
      _draft,
      idempotencyKey: _idempotencyKey,
    );
    if (!mounted) return;
    switch (outcome) {
      case OrderPlaced():
        // The server's word on which discount won, not the preview's.
        final RewardKind? won = outcome.discountSource == DiscountSource.coupon
            ? _appliedKind(OffersScope.peek(context)?.controller.snapshot)
            : null;
        Navigator.of(context).pop(
          CheckoutResult(
            rewardDeclined: _rewardDeclined,
            draft: _draft,
            placed: outcome,
            wonKind: won,
          ),
        );
      case OrderRefused(retryable: true):
        setState(() {
          _placing = false;
          _outcomeUnknown = false;
          _retryNotice = outcome.message;
        });
      case OrderRefused(
          reason: RefusalReason.unpaidOrderOpen,
          :final String openOrderId,
        ):
        Navigator.of(context).pop(
          CheckoutResult(rewardDeclined: _rewardDeclined, draft: _draft, openOrderId: openOrderId),
        );
      case OrderRefused(
          reason: RefusalReason.couponInvalid || RefusalReason.phoneUnverified,
        ):
        // The server said no to the coupon, not to the order: drop the coupon,
        // say why, and leave the button live at the full price.
        setState(() {
          _placing = false;
          _outcomeUnknown = false;
          _couponTerms = null;
          _couponOpen = true;
          _couponNote = couponRefusalText(
            outcome.reason == RefusalReason.phoneUnverified
                ? CouponRefusal.phoneUnverified
                : outcome.couponRefusal ?? CouponRefusal.other,
          );
          _couponNoteIsError = true;
        });
        _update(_draft.withCoupon(null), haptic: false);
      case OrderRefused():
        if (outcome.reason == RefusalReason.soldOut ||
            outcome.reason == RefusalReason.menuChanged) {
          scope.onMenuStale?.call();
        }
        setState(() {
          _placing = false;
          _outcomeUnknown = false;
          _refusal = outcome.message;
        });
      case OrderUnreachable():
        setState(() {
          _placing = false;
          _outcomeUnknown = true;
          _retryNotice = OrderUnreachable.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final OffersSnapshot? offers =
        OffersScope.maybeOf(context)?.controller.snapshot;
    final OrderPreview preview = previewOrder(
      _draft,
      offers: offers,
      coupon: _couponTerms,
    );
    final int maxPlates = offers?.maxPlates ?? OrderDraft.defaultMaxPlates;
    final bool canAdd =
        widget.allowAddPlate && _draft.plates.length < maxPlates;
    final DateTime? serverNow =
        OffersScope.maybeOf(context)?.controller.serverNow;
    final RewardKind? appliedKind = _appliedKind(offers);
    // The coupon in the slot only names itself when it really won the discount.
    final RewardKind? wonKind =
        preview.discount.source == DiscountSource.coupon ? appliedKind : null;
    final OfferReward? auto = offers == null || serverNow == null
        ? null
        : autoReward(offers, serverNow);
    // The tap chip: a reward the guest can still add. While the sheet is about
    // to apply one by itself, no chip flashes first.
    final bool autoPending =
        auto != null && !_rewardDeclined && auto.code != _autoTried;
    OfferReward? reward;
    if (_draft.couponCode == null &&
        !_checkingCoupon &&
        !autoPending &&
        offers != null &&
        offers.rewards.isNotEmpty) {
      for (final OfferReward r in offers.rewards) {
        final bool autoKind =
            r.kind == RewardKind.welcome || r.kind == RewardKind.stamp;
        if (!autoKind || _rewardDeclined || r.code == _autoTried) {
          reward = r;
          break;
        }
      }
    }
    final OfferReward? tapReward = reward;
    final String? stampNote = stampLine(
      card: offers?.loyalty,
      earned: stampsEarned(
        plates: _draft.plates.length,
        creditPlates: preview.discount.creditPlates,
        redeemsStampReward: wonKind == RewardKind.stamp,
      ),
      language: language,
    );

    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.space.snug,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.canvas,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(context.space.radiusPlatter),
          ),
          border: Border.all(color: context.colors.hairline),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const _Grabber(),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: context.space.comfortable,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (widget.notice != null)
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            bottom: context.space.snug,
                          ),
                          child: MawzoonText(
                            widget.notice!.resolve(language),
                            key: const ValueKey<String>('checkout.notice'),
                            style: context.type.caption,
                            color: context.colors.ember,
                          ),
                        ),
                      if (_cartMode)
                        _CartList(
                          plates: _draft.plates,
                          onRemove: _removePlate,
                        )
                      else
                        _PlateSummary(draft: _draft),
                      if (widget.allowAddPlate)
                        _AddPlateRow(
                          canAdd: canAdd,
                          maxPlates: maxPlates,
                          count: _draft.plates.length,
                          bundles: offers?.bundles,
                          onAdd: _addPlate,
                        ),
                      SizedBox(height: context.space.loose),
                      if (widget.offerDelivery) ...<Widget>[
                        const _SectionLabel(
                          text: LocalizedText(
                            ar: 'كيف تستلم',
                            en: 'How you get it',
                          ),
                        ),
                        SizedBox(height: context.space.snug),
                        _ModeSwitch(
                          mode: _draft.mode,
                          onChanged: (FulfilmentMode mode) =>
                              _update(_draft.withMode(mode)),
                        ),
                      ] else
                        const _PickupLine(),
                      if (_draft.mode == FulfilmentMode.delivery) ...<Widget>[
                        SizedBox(height: context.space.base),
                        _AddressPicker(
                          selected: _draft.address,
                          onChanged: (DeliveryAddress address) =>
                              _update(_draft.copyWith(address: address)),
                        ),
                        SizedBox(height: context.space.snug),
                        _PhoneEntry(
                          phone: _draft.phone,
                          editing: _editingPhone,
                          controller: _phoneText,
                          onChanged: _typePhone,
                          onEdit: () => setState(() => _editingPhone = true),
                        ),
                      ],
                      SizedBox(height: context.space.loose),
                      const _SectionLabel(
                        text: LocalizedText(
                          ar: 'طريقة الدفع',
                          en: 'Payment',
                        ),
                      ),
                      SizedBox(height: context.space.snug),
                      _PaymentPicker(
                        methods: <PaymentMethod>[
                          PaymentMethod.counter,
                          if (widget.offerCard) PaymentMethod.card,
                        ],
                        mode: _draft.mode,
                        selected: _draft.payment,
                        onChanged: (PaymentMethod method) =>
                            _update(_draft.copyWith(payment: method)),
                      ),
                      // Offers never block ordering: no answer from the server
                      // means no offer UI, and the guest pays the full price.
                      if (offers != null) ...<Widget>[
                        SizedBox(height: context.space.loose),
                        if (tapReward != null)
                          _RewardChip(
                            reward: tapReward,
                            now: OffersScope.maybeOf(context)
                                ?.controller
                                .serverNow,
                            onUse: () => _useReward(tapReward.code),
                          ),
                        _CouponSection(
                          open: _couponOpen,
                          controller: _couponText,
                          checking: _checkingCoupon,
                          applied: _draft.couponCode,
                          terms: _couponTerms,
                          note: _couponNote,
                          noteIsError: _couponNoteIsError,
                          outbid: _draft.couponCode != null &&
                              preview.discount.source !=
                                  DiscountSource.coupon,
                          rewardKind: appliedKind,
                          onOpen: () => setState(() => _couponOpen = true),
                          onApply: _applyCoupon,
                          onRemove: _removeCoupon,
                        ),
                        if (offers.credits > 0)
                          _CreditToggle(
                            plates: _draft.plates.length,
                            using: _draft.useCredit,
                            onChanged: (bool use) =>
                                _update(_draft.withCredit(use: use)),
                          ),
                      ],
                      SizedBox(height: context.space.loose),
                      _PriceLines(
                        breakdown: _draft.price,
                        preview: preview,
                        plates: _draft.plates.length,
                        rewardKind: wonKind,
                      ),
                      SizedBox(height: context.space.base),
                    ],
                  ),
                ),
              ),
              _ConfirmBar(
                draft: _draft,
                total: preview.total,
                placing: _placing,
                refusal: _refusal,
                retryNotice: _retryNotice,
                stampNote: stampNote,
                onPlace: _place,
                language: language,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.symmetric(
          vertical: context.space.base,
        ),
        child: Container(
          width: 38,
          height: 4,
          decoration: BoxDecoration(
            color: context.colors.inkFaint,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final LocalizedText text;

  @override
  Widget build(BuildContext context) => MawzoonText(
        text.resolve(context.appLanguage),
        style: context.type.sectionTitle,
      );
}

/// What is being ordered, restated so the guest can confirm without going back.
class _PlateSummary extends StatelessWidget {
  const _PlateSummary({required this.draft});

  final OrderDraft draft;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Container(
      padding: EdgeInsetsDirectional.all(context.space.base),
      decoration: BoxDecoration(
        color: context.colors.structure,
        borderRadius: context.space.surfaceRadius,
        border: Border.all(color: context.colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const BalanceBadge(size: 18),
              SizedBox(width: context.space.snug),
              MawzoonText(
                draft.summary.framing.headline.resolve(language),
                style: context.type.capsuleLabel,
                color: context.colors.olive,
              ),
              const Spacer(),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '${draft.summary.displayKilocalories} kcal · '
                  'P${draft.summary.displayProteinGrams}',
                  style: context.type.macroUnit
                      .copyWith(color: context.colors.inkSoft),
                ),
              ),
            ],
          ),
          SizedBox(height: context.space.snug),
          for (final IngredientOption option in draft.components)
            Padding(
              padding: EdgeInsetsDirectional.only(top: context.space.tight),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: context.colors
                          .toneForSegmentOrdinal(option.segment.ordinal),
                    ),
                  ),
                  SizedBox(width: context.space.snug),
                  Expanded(
                    child: MawzoonText(
                      option.name.resolve(language),
                      style: context.type.caption,
                      color: context.colors.inkSoft,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Several plates as rows: a picture, the name, its own price, and a remove
/// button the size of a thumb. Removing is one tap, no confirmation: adding
/// the plate back is one more.
class _CartList extends StatelessWidget {
  const _CartList({required this.plates, required this.onRemove});

  final List<PlateSelection> plates;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey<String>('cart.list'),
        children: <Widget>[
          for (int i = 0; i < plates.length; i++)
            Padding(
              padding: EdgeInsetsDirectional.only(
                bottom: i == plates.length - 1 ? 0 : context.space.snug,
              ),
              child: _CartRow(
                index: i,
                plate: plates[i],
                onRemove: () => onRemove(i),
              ),
            ),
        ],
      );
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    required this.index,
    required this.plate,
    required this.onRemove,
  });

  final int index;
  final PlateSelection plate;
  final VoidCallback onRemove;

  /// The picture's width.
  static const double thumb = 64;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final SignaturePlate? signature = signaturePlateFor(plate);
    final String name = signature?.name.resolve(language) ??
        plate.protein?.name.resolve(language) ??
        '';
    final Money surcharge = Money(plate.surchargeMinorUnits);
    final String note = <String>[
      if (!surcharge.isZero)
        ar
            ? 'الإضافات تزيد ${surcharge.format(language)}'
            : 'Upgrades add ${surcharge.format(language)}',
      if (plate.scale == PortionScale.athleticLoad)
        plate.scale.label.resolve(language),
    ].join(' · ');
    return Container(
      key: ValueKey<String>('cart.row.$index'),
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.space.snug,
        vertical: context.space.tight,
      ),
      decoration: BoxDecoration(
        color: context.colors.structure,
        borderRadius: context.space.surfaceRadius,
        border: Border.all(color: context.colors.hairline),
      ),
      child: Row(
        children: <Widget>[
          ExcludeSemantics(
            child: SizedBox(
              width: thumb,
              height: thumb * RealPlate.aspect,
              child: RealPlate(selection: plate, width: thumb, animate: false),
            ),
          ),
          SizedBox(width: context.space.snug),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  name,
                  style: context.type.capsuleLabel,
                  color: context.colors.ink,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                MawzoonText(
                  note.isEmpty ? componentsLine(plate, language) : note,
                  style: context.type.caption,
                  color: context.colors.inkSoft,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          SizedBox(width: context.space.snug),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              PriceBreakdown.plateOnly(plate).format(language),
              style: context.type.macroUnit.copyWith(color: context.colors.ink),
            ),
          ),
          TactileFeedbackWell(
            onPressed: onRemove,
            semanticLabel: ar ? 'احذف $name' : 'Remove $name',
            child: SizedBox(
              width: context.space.thumbTarget,
              height: context.space.thumbTarget,
              child: Icon(
                Icons.close_rounded,
                size: 20,
                color: context.colors.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "+ add a plate", and under it, once, what a bigger order would cost.
/// Von Restorff would put it in a box; Hick's law says one quiet link: the
/// guest who wanted one plate shouldn't feel sold to.
class _AddPlateRow extends StatelessWidget {
  const _AddPlateRow({
    required this.canAdd,
    required this.maxPlates,
    required this.count,
    required this.bundles,
    required this.onAdd,
  });

  final bool canAdd;
  final int maxPlates;
  final int count;
  final BundlePrices? bundles;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final String? hint = canAdd ? bundleHint(count, bundles, language) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (canAdd)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TactileFeedbackWell(
              onPressed: onAdd,
              semanticLabel: ar ? 'أضف طبقًا' : 'Add a plate',
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(minHeight: context.space.thumbTarget),
                child: Center(
                  widthFactor: 1,
                  child: MawzoonText(
                    ar ? '+ أضف طبقًا' : '+ Add a plate',
                    key: const ValueKey<String>('cart.add'),
                    style: context.type.capsuleLabel,
                    color: context.colors.ember,
                  ),
                ),
              ),
            ),
          )
        else
          Padding(
            padding: EdgeInsetsDirectional.only(top: context.space.snug),
            child: MawzoonText(
              ar
                  ? 'الحد الأقصى ${platesCounted(maxPlates, language)} في الطلب'
                  : 'Up to ${platesCounted(maxPlates, language)} per order',
              style: context.type.caption,
              color: context.colors.inkFaint,
            ),
          ),
        if (hint != null)
          MawzoonText(
            hint,
            key: const ValueKey<String>('cart.hint'),
            style: context.type.caption,
            color: context.colors.inkSoft,
          ),
      ],
    );
  }
}

/// A referral reward waiting to be spent: one tap puts it in the coupon field.
class _RewardChip extends StatelessWidget {
  const _RewardChip({
    required this.reward,
    required this.now,
    required this.onUse,
  });

  final OfferReward reward;

  /// The server's time now, for "ends in N days". Null: no countdown shown.
  final DateTime? now;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final String worth = ar
        ? 'خصم ${ltr(shekels(reward.value, language))}'
        : '${shekels(reward.value, language)} off';
    final DateTime? ends = reward.endsAt;
    final DateTime? at = now;
    String? left;
    if (ends != null && at != null) {
      final int days = (ends.difference(at).inHours / 24).ceil().clamp(1, 9999);
      left = ar
          ? 'تنتهي بعد ${daysCounted(days, language)}'
          : 'Ends in ${daysCounted(days, language)}';
    }
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
      child: TactileFeedbackWell(
        onPressed: onUse,
        semanticLabel: ar ? 'استخدم مكافأتك: $worth' : 'Use your reward: $worth',
        child: Container(
          key: const ValueKey<String>('reward.chip'),
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.base,
            vertical: context.space.snug,
          ),
          decoration: BoxDecoration(
            borderRadius: context.space.surfaceRadius,
            border: Border.all(color: context.colors.carb),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.card_giftcard_rounded,
                size: 20,
                color: context.colors.carb,
              ),
              SizedBox(width: context.space.snug),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    MawzoonText(
                      worth,
                      style: context.type.capsuleLabel,
                      color: context.colors.carb,
                    ),
                    if (left != null)
                      MawzoonText(
                        left,
                        style: context.type.caption,
                        color: context.colors.inkSoft,
                      ),
                  ],
                ),
              ),
              MawzoonText(
                ar ? 'استخدمه' : 'Use it',
                style: context.type.capsuleLabel,
                color: context.colors.ember,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// With delivery off there is nothing to choose: one line says how and when.
class _PickupLine extends StatelessWidget {
  const _PickupLine();

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Row(
      children: <Widget>[
        Icon(
          Icons.storefront_outlined,
          size: 20,
          color: context.colors.inkSoft,
        ),
        SizedBox(width: context.space.snug),
        Expanded(
          child: MawzoonText(
            language == AppLanguage.arabic
                ? 'استلام من المطعم · ${FulfilmentMode.pickup.estimate.ar}'
                : 'Pickup at the restaurant · '
                    '${FulfilmentMode.pickup.estimate.en}',
            style: context.type.caption,
            color: context.colors.inkSoft,
          ),
        ),
      ],
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final FulfilmentMode mode;
  final ValueChanged<FulfilmentMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Row(
      children: <Widget>[
        for (final FulfilmentMode option in FulfilmentMode.values)
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: option == FulfilmentMode.values.last
                    ? 0
                    : context.space.snug,
              ),
              child: _Choice(
                selected: option == mode,
                onPressed: () => onChanged(option),
                semanticLabel: option.label.resolve(language),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    MawzoonText(
                      option.label.resolve(language),
                      style: context.type.capsuleLabel,
                      color: option == mode
                          ? context.colors.ink
                          : context.colors.inkSoft,
                    ),
                    MawzoonText(
                      // The real question behind "delivery or pickup" is
                      // "when do I eat", so the answer is on the control.
                      option.estimate.resolve(language),
                      style: context.type.tagLabel,
                      color: context.colors.inkFaint,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Saved addresses, one tap each.
///
/// Recognised by the label the guest gave them — "Home", "The gym" — because
/// nobody identifies their own address from the street line while hungry.
class _AddressPicker extends StatelessWidget {
  const _AddressPicker({required this.selected, required this.onChanged});

  final DeliveryAddress? selected;
  final ValueChanged<DeliveryAddress> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Column(
      children: <Widget>[
        for (final DeliveryAddress address in SavedPlaces.all)
          Padding(
            padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
            child: _Choice(
              selected: address.id == selected?.id,
              onPressed: () => onChanged(address),
              semanticLabel: '${address.label.resolve(language)}, '
                  '${address.summary}',
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        MawzoonText(
                          address.label.resolve(language),
                          style: context.type.dishName,
                        ),
                        MawzoonText(
                          address.summary,
                          style: context.type.caption,
                          color: context.colors.inkFaint,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (address.directions != null)
                          MawzoonText(
                            address.directions!,
                            style: context.type.tagLabel,
                            color: context.colors.inkFaint,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (address.id == selected?.id) const BalanceBadge(size: 18),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The delivery phone: a field the first time, one line once remembered.
///
/// Shown only under delivery (a pickup guest is standing at the counter), and
/// it says why it's asked — a number with a stated use is one people give.
class _PhoneEntry extends StatelessWidget {
  const _PhoneEntry({
    required this.phone,
    required this.editing,
    required this.controller,
    required this.onChanged,
    required this.onEdit,
  });

  final String? phone;
  final bool editing;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final String? remembered = phone;

    if (!editing && remembered != null) {
      return Container(
        constraints: BoxConstraints(minHeight: context.space.thumbTarget),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.hairline)),
        ),
        child: Row(
          children: <Widget>[
            // Label over number, not beside it: a phone number can't be
            // ellipsised, and side by side it overflows a 390pt phone.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  MawzoonText(
                    ar ? 'جوال التوصيل' : 'Delivery phone',
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      formatIsraeliMobile(remembered),
                      style: context.type.dishName
                          .copyWith(color: context.colors.ink),
                    ),
                  ),
                ],
              ),
            ),
            TactileFeedbackWell(
              onPressed: onEdit,
              semanticLabel: ar ? 'تغيير رقم الجوال' : 'Change phone number',
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: context.space.thumbTarget,
                  minWidth: context.space.thumbTarget,
                ),
                child: Center(
                  child: MawzoonText(
                    ar ? 'تغيير' : 'Change',
                    style: context.type.capsuleLabel,
                    color: context.colors.olive,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        MawzoonText(
          ar ? 'رقم جوالك' : 'Your phone',
          style: context.type.capsuleLabel,
          color: context.colors.ink,
        ),
        SizedBox(height: context.space.tight),
        Directionality(
          // A phone number reads left to right inside an Arabic sentence.
          textDirection: TextDirection.ltr,
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            keyboardType: TextInputType.phone,
            autofillHints: const <String>[
              AutofillHints.telephoneNumberNational,
            ],
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
              LengthLimitingTextInputFormatter(10),
            ],
            cursorColor: context.colors.ember,
            style: context.type.body.copyWith(
              color: context.colors.ink,
              fontWeight: FontWeight.w600,
            ),
            decoration: mawzoonInputDecoration(
              context,
              hint: '05X-XXX-XXXX',
            ),
          ),
        ),
        SizedBox(height: context.space.tight),
        MawzoonText(
          ar
              ? 'للسائق فقط إن احتاج أن يصل إليك. نحفظه لطلبك القادم.'
              : 'Only for the driver, if they need to reach you. '
                  'Saved for your next order.',
          style: context.type.caption,
          color: context.colors.inkSoft,
        ),
      ],
    );
  }
}

/// Counter or card, as big cards with what happens next written on them.
class _PaymentPicker extends StatelessWidget {
  const _PaymentPicker({
    required this.methods,
    required this.mode,
    required this.selected,
    required this.onChanged,
  });

  final List<PaymentMethod> methods;
  final FulfilmentMode mode;
  final PaymentMethod selected;
  final ValueChanged<PaymentMethod> onChanged;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Column(
      children: <Widget>[
        for (final PaymentMethod method in methods)
          Padding(
            padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
            child: Builder(
              builder: (BuildContext context) {
                // Greyed with its reason, not hidden: a missing option makes
                // the guest wonder where it went.
                final bool usable =
                    !(method.pickupOnly && mode == FulfilmentMode.delivery);
                final bool chosen = usable && method == selected;
                return _Choice(
                  selected: chosen,
                  enabled: usable,
                  onPressed: () => onChanged(method),
                  semanticLabel: method.label.resolve(language),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        method == PaymentMethod.counter
                            ? Icons.storefront_outlined
                            : Icons.credit_card_outlined,
                        size: 28,
                        color: chosen
                            ? context.colors.olive
                            : context.colors.inkSoft,
                      ),
                      SizedBox(width: context.space.base),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            MawzoonText(
                              method.label.resolve(language),
                              style: context.type.dishName,
                              color: usable ? null : context.colors.inkFaint,
                            ),
                            MawzoonText(
                              (usable
                                      ? method.detail
                                      : PaymentMethod.pickupOnlyReason)
                                  .resolve(language),
                              style: context.type.tagLabel,
                              color: context.colors.inkFaint,
                            ),
                          ],
                        ),
                      ),
                      if (chosen) const BalanceBadge(size: 18),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// A selectable row, shared by every picker on the sheet.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.onPressed,
    required this.child,
    required this.semanticLabel,
    this.enabled = true,
  });

  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;
  final Widget child;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: enabled ? onPressed : null,
        enabled: enabled,
        selected: selected,
        semanticLabel: semanticLabel,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          width: double.infinity,
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          padding: EdgeInsetsDirectional.all(context.space.base),
          decoration: BoxDecoration(
            color: selected
                ? context.colors.structureElevated
                : enabled
                    ? context.colors.structure
                    : context.colors.canvas,
            borderRadius: context.space.controlRadius,
            border: Border.all(
              color: selected ? context.colors.olive : context.colors.hairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: child,
        ),
      );
}

class _PriceLines extends StatelessWidget {
  const _PriceLines({
    required this.breakdown,
    required this.preview,
    required this.plates,
    this.rewardKind,
  });

  /// What the coupon is when it won the discount (a welcome or stamp reward
  /// names itself); null for a typed code or when another discount won.
  final RewardKind? rewardKind;

  final PriceBreakdown breakdown;

  /// How many plates are in the order: it names Duo or Family.
  final int plates;

  /// The discount and the VAT on the discounted total.
  final OrderPreview preview;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final (LocalizedText, Money)? vatNote = breakdown.includedTaxNote;
    final bool discounted = !preview.discount.amount.isZero;
    return Column(
      children: <Widget>[
        for (final (LocalizedText label, Money amount, bool good) in <(
          LocalizedText,
          Money,
          bool
        )>[
          for (final (LocalizedText l, Money a) in breakdown.lines())
            (l, a, false),
          if (discounted)
            (
              discountLabel(
                preview.discount.source,
                plates: plates,
                creditPlates: preview.discount.creditPlates,
                rewardKind: rewardKind,
              ),
              Money(-preview.discount.amount.minorUnits),
              true,
            ),
          // VAT sits inside the total, so it follows the discounted amount.
          if (vatNote != null) (vatNote.$1, preview.tax, false),
        ])
          Padding(
            padding: EdgeInsetsDirectional.only(bottom: context.space.tight),
            child: Row(
              children: <Widget>[
                MawzoonText(
                  label.resolve(language),
                  style: context.type.caption,
                  color: good ? context.colors.olive : context.colors.inkSoft,
                ),
                const Spacer(),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    amount.format(language),
                    style: context.type.macroUnit.copyWith(
                      color:
                          good ? context.colors.olive : context.colors.inkSoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// "Got a coupon?" — a link until tapped, then a field. One discount per
/// order: the server picks the best, and says so when the coupon loses.
class _CouponSection extends StatelessWidget {
  const _CouponSection({
    required this.open,
    required this.controller,
    required this.checking,
    required this.applied,
    required this.terms,
    required this.note,
    required this.noteIsError,
    required this.outbid,
    required this.onOpen,
    required this.onApply,
    required this.onRemove,
    this.rewardKind,
  });

  /// What the applied coupon is, when it is one of the guest's rewards.
  final RewardKind? rewardKind;

  final bool open;
  final TextEditingController controller;
  final bool checking;
  final String? applied;
  final CouponTerms? terms;
  final LocalizedText? note;
  final bool noteIsError;
  final bool outbid;
  final VoidCallback onOpen;
  final VoidCallback onApply;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final CouponTerms? accepted = terms;
    if (accepted != null && applied != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.sell_outlined, size: 18, color: context.colors.olive),
              SizedBox(width: context.space.snug),
              if (rewardKind == RewardKind.welcome ||
                  rewardKind == RewardKind.stamp)
                MawzoonText(
                  discountLabel(
                    DiscountSource.coupon,
                    rewardKind: rewardKind,
                  ).resolve(language),
                  key: const ValueKey<String>('coupon.reward'),
                  style: context.type.capsuleLabel,
                  color: context.colors.ink,
                )
              else
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    applied!,
                    style: context.type.capsuleLabel
                        .copyWith(color: context.colors.ink),
                  ),
                ),
              SizedBox(width: context.space.snug),
              Expanded(
                child: MawzoonText(
                  couponWorth(accepted, language),
                  style: context.type.caption,
                  color: context.colors.olive,
                ),
              ),
              TactileFeedbackWell(
                onPressed: onRemove,
                semanticLabel: ar ? 'إزالة الكوبون' : 'Remove coupon',
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: context.space.thumbTarget,
                    minWidth: context.space.thumbTarget,
                  ),
                  child: Center(
                    child: MawzoonText(
                      ar ? 'إزالة' : 'Remove',
                      style: context.type.capsuleLabel,
                      color: context.colors.inkSoft,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (outbid)
            MawzoonText(
              rewardKind != null
                  ? (ar
                      ? 'خصم واحد لكل طلب، واخترنا لك الأوفر. مكافأتك محفوظة لطلب قادم'
                      : 'One discount per order, and we picked the better one. '
                          'Your reward is kept for a later order')
                  : ar
                      ? 'خصم واحد لكل طلب، واخترنا لك الأوفر. لن يُستهلك الكوبون'
                      : 'One discount per order, and we picked the better one. '
                          'The coupon is not used up',
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
        ],
      );
    }
    if (!open) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TactileFeedbackWell(
          onPressed: onOpen,
          semanticLabel: ar ? 'عندك كوبون؟' : 'Have a coupon?',
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: context.space.thumbTarget),
            child: Center(
              widthFactor: 1,
              child: MawzoonText(
                ar ? 'عندك كوبون؟' : 'Have a coupon?',
                style: context.type.capsuleLabel,
                color: context.colors.ember,
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: TextField(
                  key: const ValueKey<String>('coupon-field'),
                  controller: controller,
                  enabled: !checking,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9_-]')),
                    LengthLimitingTextInputFormatter(24),
                  ],
                  onSubmitted: (_) => onApply(),
                  cursorColor: context.colors.ember,
                  style: context.type.body.copyWith(
                    color: context.colors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: mawzoonInputDecoration(
                    context,
                    hint: ar ? 'اكتب الكوبون' : 'Coupon code',
                  ),
                ),
              ),
            ),
            SizedBox(width: context.space.snug),
            TactileFeedbackWell(
              onPressed: checking ? null : onApply,
              enabled: !checking,
              semanticLabel: ar ? 'تطبيق الكوبون' : 'Apply coupon',
              child: Container(
                constraints: BoxConstraints(
                  minHeight: context.space.thumbTarget,
                  minWidth: 72,
                ),
                alignment: Alignment.center,
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: context.space.base,
                ),
                decoration: BoxDecoration(
                  borderRadius: context.space.controlRadius,
                  border: Border.all(color: context.colors.ember),
                ),
                child: checking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : MawzoonText(
                        ar ? 'طبّق' : 'Apply',
                        style: context.type.capsuleLabel,
                        color: context.colors.ember,
                      ),
              ),
            ),
          ],
        ),
        if (note != null)
          Padding(
            padding: EdgeInsetsDirectional.only(top: context.space.tight),
            child: MawzoonText(
              note!.resolve(language),
              style: context.type.caption,
              color: noteIsError ? context.colors.ember : context.colors.olive,
            ),
          ),
      ],
    );
  }
}

/// Lets a guest keep their plan's plates for later (or spend one now).
class _CreditToggle extends StatelessWidget {
  const _CreditToggle({
    required this.plates,
    required this.using,
    required this.onChanged,
  });

  final int plates;
  final bool using;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final bool many = plates > 1;
    final String label = using
        ? (many
            ? (ar ? 'ادفع هذه الأطباق بدون خطتي' : "Pay for these, don't use my plan")
            : (ar ? 'ادفع هذا الطبق بدون خطتي' : "Pay for this plate, don't use my plan"))
        : (many
            ? (ar ? 'استخدم أطباقًا من خطتي' : 'Use plates from my plan')
            : (ar ? 'استخدم طبقًا من خطتي' : 'Use a plate from my plan'));
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TactileFeedbackWell(
        onPressed: () => onChanged(!using),
        semanticLabel: label,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          child: Center(
            widthFactor: 1,
            child: MawzoonText(
              label,
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

/// The second tap.
class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.draft,
    required this.total,
    required this.placing,
    required this.onPlace,
    required this.language,
    this.refusal,
    this.retryNotice,
    this.stampNote,
  });

  /// "This order adds you a stamp · 6 of 8", or null when it adds none.
  final String? stampNote;

  final OrderDraft draft;

  /// The previewed total, discounts included. The receipt shows the server's.
  final Money total;
  final bool placing;
  final VoidCallback onPlace;
  final AppLanguage language;

  /// The kitchen's last "no". Disables the button, like a local blocker.
  final LocalizedText? refusal;

  /// Replaces the label on a live button after a failed send.
  final LocalizedText? retryNotice;

  @override
  Widget build(BuildContext context) {
    final LocalizedText? blocker = refusal ??
        draft.blockerIn(
          MenuScope.of(context).availability,
        );
    final bool ready = blocker == null && !placing;

    return Container(
      padding: EdgeInsetsDirectional.all(context.space.comfortable),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.hairline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              MawzoonText(
                language == AppLanguage.arabic ? 'الإجمالي' : 'Total',
                style: context.type.capsuleLabel,
                color: context.colors.inkSoft,
              ),
              const Spacer(),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  total.format(language),
                  style: context.type.sectionTitle
                      .copyWith(color: context.colors.ink),
                ),
              ),
            ],
          ),
          // The notice goes where details are asked for: delivery takes an
          // address and a phone. Pickup (and the shared kiosk) asks for neither.
          if (draft.mode == FulfilmentMode.delivery)
            const PrivacyNotice()
          else
            SizedBox(height: context.space.base),
          TactileFeedbackWell(
            onPressed: ready ? onPlace : null,
            enabled: ready,
            semanticLabel:
                language == AppLanguage.arabic ? 'تأكيد الطلب' : 'Place order',
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(minHeight: context.space.thumbTarget),
              alignment: Alignment.center,
              padding: EdgeInsetsDirectional.symmetric(
                vertical: context.space.base,
              ),
              decoration: BoxDecoration(
                color: ready ? context.colors.ember : context.colors.structure,
                borderRadius: context.space.pillRadius,
                border:
                    ready ? null : Border.all(color: context.colors.hairline),
              ),
              child: MawzoonText(
                // When it cannot be placed, the button says what is missing
                // rather than sitting grey and silent.
                blocker?.resolve(language) ??
                    retryNotice?.resolve(language) ??
                    (language == AppLanguage.arabic
                        ? 'تأكيد الطلب'
                        : 'Place order'),
                style: context.type.buttonLabel,
                color: ready ? context.colors.onEmber : context.colors.inkFaint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (stampNote != null)
            Padding(
              padding: EdgeInsetsDirectional.only(top: context.space.snug),
              child: MawzoonText(
                stampNote!,
                key: const ValueKey<String>('checkout.stamp'),
                style: context.type.caption,
                color: context.colors.inkSoft,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}
