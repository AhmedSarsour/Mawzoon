import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/nutrition/portion_scale.dart';
import '../core/pricing/money.dart';
import '../core/pricing/offer_discount.dart';
import '../core/menu/recipe_book.dart';
import '../features/cart_checkout/domain/delivery_address.dart';
import '../features/cart_checkout/domain/order_draft.dart';
import '../features/cart_checkout/domain/order_placement.dart';
import '../features/cart_checkout/presentation/order_gateway_scope.dart';
import '../features/counter_desk/application/plan_sale_controller.dart';
import '../features/counter_desk/domain/plan_desk.dart';
import '../features/counter_desk/presentation/plan_sale_screen.dart';
import '../features/curated_menu/data/signature_plate_catalog.dart';
import '../core/menu/ingredient_option.dart';
import '../core/menu/mawzoon_catalog.dart';
import '../features/kitchen_display/domain/kitchen_station.dart';
import '../features/kitchen_display/domain/kitchen_ticket.dart';
import '../features/kitchen_display/presentation/kitchen_ticket_card.dart';
import '../features/manager_suite/domain/offers_admin.dart';
import '../features/offers/presentation/invite_screen.dart';
import '../features/offers/presentation/plan_terms_screen.dart';
import '../features/plate_builder/domain/plate_selection.dart';
import '../features/manager_suite/presentation/offers_admin_screen.dart';
import '../features/offers/application/offers_controller.dart';
import '../features/offers/domain/offers.dart';
import '../features/offers/presentation/my_plan_screen.dart';
import '../features/offers/presentation/offers_scope.dart';
import '../features/offers/presentation/plans_screen.dart';
import '../features/premium_home/domain/guest_habits.dart';
import '../features/premium_home/presentation/premium_home_screen.dart';
import '../ui_primitives/menu/menu_scope.dart';
import '../ui_primitives/theme/theme.dart';

// A preview of the Module 14 screens on fake data, driven by a control file so
// each screen can be shot on a simulator without tapping. Not a product
// screen: `flutter run -t lib/main_offers_preview.dart --dart-define=CONTROL=<file>`.
// Every phone check here uses a FAKE verifier: no SMS provider exists yet.

const String _control = String.fromEnvironment('CONTROL');

final DateTime _now = DateTime.utc(2026, 11, 1, 12);

const List<OfferPlan> _plans = <OfferPlan>[
  OfferPlan(
    code: 'plates_12',
    nameAr: '12 طبقًا في الشهر',
    nameEn: '12 plates a month',
    price: Money(51600),
    plates: 12,
    memberBasisPoints: 0,
    earlyAccessHours: 48,
    periodDays: 30,
    rolloverCap: 4,
    isPack: false,
  ),
  OfferPlan(
    code: 'plates_20',
    nameAr: '20 طبقًا في الشهر',
    nameEn: '20 plates a month',
    price: Money(78000),
    plates: 20,
    memberBasisPoints: 0,
    earlyAccessHours: 72,
    periodDays: 30,
    rolloverCap: 4,
    isPack: false,
  ),
  OfferPlan(
    code: 'card',
    nameAr: 'بطاقة موزون',
    nameEn: 'Mawzoon Card',
    price: Money(2900),
    plates: 0,
    memberBasisPoints: 1000,
    earlyAccessHours: 24,
    periodDays: 30,
    rolloverCap: 0,
    isPack: false,
  ),
  OfferPlan(
    code: 'week_pack',
    nameAr: 'غداء الأسبوع',
    nameEn: 'Week pack',
    price: Money(21900),
    plates: 5,
    memberBasisPoints: 0,
    earlyAccessHours: 0,
    periodDays: 30,
    rolloverCap: 0,
    isPack: true,
  ),
];

OffersSnapshot _snap({
  bool verified = true,
  int credits = 0,
  Money saved = Money.zero,
  OfferMembership? membership,
  int early = 0,
  List<DishDrop> drops = const <DishDrop>[],
  List<OfferReward> rewards = const <OfferReward>[],
}) =>
    OffersSnapshot(
      serverNow: _now,
      phoneVerified: verified,
      credits: credits,
      memberBasisPoints: 0,
      earlyAccessHours: early,
      saved: saved,
      membership: membership,
      plans: _plans,
      drops: drops,
      bundles: const BundlePrices(duo: Money(8900), family: Money(17500)),
      rewards: rewards,
    );

/// A three-plate ticket mid-service, for the kitchen screenshot.
class _KitchenShot extends StatelessWidget {
  const _KitchenShot();

  @override
  Widget build(BuildContext context) {
    PlateSelection plate(
      ProteinOption p,
      CarbOption c,
      FiberOption f,
    ) =>
        PlateSelection.empty.select(p).select(c).select(f);
    KitchenTicket t = KitchenTicket.fromOrder(
      OrderDraft(
        plates: <PlateSelection>[
          plate(
            MawzoonCatalog.grilledSalmon,
            MawzoonCatalog.steamedBasmati,
            MawzoonCatalog.charredGardenVeggies,
          ),
          plate(
            MawzoonCatalog.smokedEntrecote,
            MawzoonCatalog.airFriedSpicedPotatoes,
            MawzoonCatalog.mediterraneanSumacSalad,
          ),
          plate(
            MawzoonCatalog.herbGrilledBreast,
            MawzoonCatalog.steamedBasmati,
            MawzoonCatalog.charredGardenVeggies,
          ),
        ],
        mode: FulfilmentMode.pickup,
        payment: PaymentMethod.counter,
      ),
      code: 'M-142',
      placedAt: DateTime.now().subtract(const Duration(minutes: 4)),
    );
    for (final KitchenStation s in KitchenStation.values) {
      t = t.toggle(s);
    }
    t = t.toggle(KitchenStation.grill, plate: 1);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: KitchenTicketCard(
            ticket: t,
            now: DateTime.now(),
            onStationTapped: (KitchenStation s, int p) {},
          ),
        ),
      ),
    );
  }
}

final class _Offers implements OffersGateway {
  OffersSnapshot? snap = _snap();
  CouponCheck? coupon = const CouponAccepted(
    CouponTerms(kind: CouponKind.percent, value: 2000),
  );

  @override
  Future<OffersSnapshot?> load() async => snap;

  @override
  Future<CouponCheck?> checkCoupon(String code) async => coupon;

  @override
  Future<bool> pause() async => true;

  @override
  Future<bool> resume() async => true;

  @override
  Future<Referral?> referral() async => const ReferralOpen(
        code: 'MZ-4K7Q2X',
        friend: Money(1500),
        reward: Money(1500),
        rewardsEarned: 0,
      );
}

final class _Verifier implements PhoneVerifier {
  @override
  Future<PhoneCodeRequest> requestCode(String e164) async =>
      PhoneCodeRequest.sent;

  @override
  Future<PhoneCodeResult> submitCode(String code) async =>
      PhoneCodeResult.verified;
}

final class _Orders implements OrderGateway {
  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async =>
      const OrderPlaced(
        orderId: 'o-1',
        orderNumber: 50,
        total: Money(3920),
        awaitingPayment: true,
        discount: Money(980),
        discountSource: DiscountSource.coupon,
      );
}

final class _Desk implements PlanDesk {
  @override
  Future<PlanSaleResult> sell({
    required String phone,
    required String planCode,
    required String idempotencyKey,
  }) async =>
      PlanSaleResult.sold;
}

final class _Admin implements OffersAdmin {
  @override
  Future<bool> isManager() async => true;

  @override
  Future<List<AdminCoupon>?> coupons() async => const <AdminCoupon>[
        AdminCoupon(
          code: 'FIRST20',
          kind: CouponKind.percent,
          value: 2000,
          firstOrderOnly: true,
        ),
        AdminCoupon(
          code: 'WELCOMEBACK',
          kind: CouponKind.fixed,
          value: 1500,
          maxRedemptions: 50,
        ),
      ];

  @override
  Future<AdminResult> saveCoupon(AdminCoupon coupon) async => AdminResult.ok;

  @override
  Future<List<AdminPlan>?> plans() async => const <AdminPlan>[];

  @override
  Future<AdminResult> savePlan(AdminPlan plan) async => AdminResult.ok;

  @override
  Future<List<AdminDrop>?> drops() async => const <AdminDrop>[];

  @override
  Future<AdminResult> setDrop(String itemId, DateTime? publicFrom) async =>
      AdminResult.ok;

  @override
  Future<List<AdminSale>?> sales() async => <AdminSale>[
        AdminSale(
          id: 's1',
          planCode: 'plates_12',
          amount: const Money(51600),
          createdAt: DateTime.utc(2026, 11, 1),
        ),
      ];

  @override
  Future<RefundOutcome> refund(String saleId) async =>
      const RefundOutcome(AdminResult.ok, amount: Money(12900));
}

/// Runs the preview app.
void runOffersPreview() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _PreviewApp());
}

class _PreviewApp extends StatefulWidget {
  const _PreviewApp();

  @override
  State<_PreviewApp> createState() => _PreviewAppState();
}

class _PreviewAppState extends State<_PreviewApp> {
  final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();
  final _Offers _offers = _Offers();
  late final OffersController _controller = OffersController(
    gateway: _offers,
  );
  String _last = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_controller.load());
    if (_control.isNotEmpty) {
      _poll = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _check(),
      );
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final File f = File(_control);
    if (!f.existsSync()) return;
    final String step = f.readAsStringSync().trim();
    if (step.isEmpty || step == _last) return;
    _last = step;
    await _run(step);
  }

  OfferMembership _member({DateTime? paused}) => OfferMembership(
        planCode: 'plates_12',
        periodEnd: _now.add(const Duration(days: 20)),
        pausedUntil: paused,
        pauseUsed: paused != null,
      );

  Future<void> _set(OffersSnapshot s) async {
    _offers.snap = s;
    await _controller.load();
  }

  Future<void> _go(Widget screen) async {
    _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    unawaited(
      _nav.currentState!.push<void>(
        MaterialPageRoute<void>(builder: (BuildContext _) => screen),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }

  Future<void> _run(String step) async {
    switch (step) {
      case 'plans':
        await _set(_snap());
        await _go(const PlansScreen(poll: Duration(seconds: 1)));
      case 'plans-card':
        await _run('plans');
        await _tap('بطاقة موزون');
      case 'plans-pack':
        await _run('plans');
        await _tap('غداء الأسبوع');
      case 'phone':
        await _set(_snap(verified: false));
        await _go(const PlansScreen(poll: Duration(seconds: 1)));
        await _tapContaining('انضم بـ');
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await _type('0501234567');
      case 'counter':
        await _run('plans');
        await _tapContaining('انضم بـ');
        await Future<void>.delayed(const Duration(milliseconds: 600));
      case 'welcome':
        await _run('counter');
        await _set(
          _snap(credits: 12, saved: Money.zero, membership: _member()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 1800));
      case 'myplan':
        await _set(
          _snap(
            credits: 9,
            saved: const Money(21600),
            membership: _member(),
          ),
        );
        await _go(const MyPlanScreen());
      case 'myplan-paused':
        await _set(
          _snap(
            saved: const Money(21600),
            membership: _member(paused: _now.add(const Duration(days: 20))),
          ),
        );
        await _go(const MyPlanScreen());
      case 'home':
        await _set(
          _snap(
            credits: 9,
            early: 48,
            membership: _member(),
            drops: <DishDrop>[
              DishDrop(
                itemId: SignaturePlateCatalog.koftaAlDente.id,
                publicFrom: _now.add(const Duration(hours: 30)),
                openToMe: true,
              ),
            ],
          ),
        );
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
      case 'early':
        await _run('home');
        await Future<void>.delayed(const Duration(milliseconds: 600));
        await _tap('لك قبل الجميع');
        await Future<void>.delayed(const Duration(milliseconds: 600));
      case 'checkout':
        await _set(_snap());
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _tapContaining('اطلب الآن');
        await Future<void>.delayed(const Duration(milliseconds: 900));
      case 'checkout-coupon':
        await _run('checkout');
        await _tap('عندك كوبون؟');
        await Future<void>.delayed(const Duration(milliseconds: 400));
        await _type('first20');
        await _tap('طبّق');
        await Future<void>.delayed(const Duration(milliseconds: 600));
      case 'checkout-plan':
        await _set(_snap(credits: 9));
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _tapContaining('اطلب الآن');
        await Future<void>.delayed(const Duration(milliseconds: 900));
      case 'checkout2':
        // One plate, "add a plate", then order again: the cart holds two.
        await _set(
          _snap(
            rewards: <OfferReward>[
              OfferReward(
                code: 'RW-7KQ2M9XA',
                value: const Money(1500),
                endsAt: _now.add(const Duration(days: 52)),
              ),
            ],
          ),
        );
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _tapContaining('اطلب الآن');
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await _tapContaining('أضف طبقًا');
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await _tapContaining('اطلب الآن');
        await Future<void>.delayed(const Duration(milliseconds: 900));
      case 'invite':
        await _set(
          _snap(
            rewards: <OfferReward>[
              OfferReward(
                code: 'RW-7KQ2M9XA',
                value: const Money(1500),
                endsAt: _now.add(const Duration(days: 52)),
              ),
            ],
          ),
        );
        await _go(
          const InviteScreen(
            referral: ReferralOpen(
              code: 'MZ-4K7Q2X',
              friend: Money(1500),
              reward: Money(1500),
              rewardsEarned: 1,
            ),
          ),
        );
      case 'kitchen':
        await _go(const _KitchenShot());
      case 'terms':
        await _go(const PlanTermsScreen());
      case 'cashier':
        final PlanSaleController c = PlanSaleController(
          desk: _Desk(),
          loadPlans: () async => _plans,
        );
        await _go(PlanSaleScreen(controller: c));
        await _type('0501234567');
        await _tap('12 طبقًا في الشهر');
        await _tap('تم الدفع');
      case 'cashier-sold':
        await _run('cashier');
        await _tap('نعم');
        await Future<void>.delayed(const Duration(milliseconds: 500));
      case 'manager':
        await _go(
          Scaffold(
            body: SafeArea(child: OffersAdminScreen(admin: _Admin())),
          ),
        );
    }
  }

  // ── Scripted fingers ──────────────────────────────────────────────────────

  Element? _find(bool Function(Widget) test) {
    Element? found;
    void walk(Element e) {
      if (found != null) return;
      if (test(e.widget) && e.renderObject is RenderBox) {
        found = e;
        return;
      }
      e.visitChildren(walk);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(walk);
    return found;
  }

  Future<void> _press(Element e) async {
    final RenderBox box = e.renderObject! as RenderBox;
    final Offset p = box.localToGlobal(box.size.center(Offset.zero));
    final GestureBinding g = GestureBinding.instance;
    g.handlePointerEvent(PointerAddedEvent(position: p));
    g.handlePointerEvent(PointerDownEvent(position: p));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    g.handlePointerEvent(PointerUpEvent(position: p));
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  Future<void> _tap(String text) async {
    final Element? e = _find((Widget w) => w is Text && w.data == text);
    if (e != null) await _press(e);
  }

  Future<void> _tapContaining(String text) async {
    final Element? e =
        _find((Widget w) => w is Text && (w.data ?? '').contains(text));
    if (e != null) await _press(e);
  }

  /// Types as a keyboard would, so onChanged fires.
  Future<void> _type(String text) async {
    final Element? e = _find((Widget w) => w is EditableText);
    if (e == null) return;
    final EditableTextState state =
        (e as StatefulElement).state as EditableTextState;
    state.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      SelectionChangedCause.keyboard,
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        navigatorKey: _nav,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.dark,
        locale: const Locale('ar'),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        builder: (BuildContext context, Widget? app) => OffersScope(
          controller: _controller,
          verifier: _Verifier(),
          verifiedPhone: () => '972501234567',
          child: OrderGatewayScope(
            gateway: _Orders(),
            child: MenuScope(
              book: RecipeBook.published,
              child: app!,
            ),
          ),
        ),
        home: PremiumHomeScreen(
          store: MemoryHabitStore(
            GuestHabits.fresh.welcome(PortionScale.standardBalance),
          ),
          habits: GuestHabits.fresh.welcome(PortionScale.standardBalance),
          clock: () => DateTime(2026, 11, 1, 13),
        ),
      );
}
