import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../features/account/domain/account_deletion.dart';
import '../features/account/domain/analytics_consent.dart';
import '../features/account/domain/past_order.dart';
import '../features/account/presentation/account_scope.dart';
import '../features/manager_suite/domain/customer_erasure.dart';
import '../features/manager_suite/presentation/erase_customer_sheet.dart';

import '../features/kitchen_display/application/kitchen_board_controller.dart';
import '../features/kitchen_display/presentation/kitchen_board_screen.dart';
import '../core/menu/stock_status.dart';
import '../features/manager_suite/application/manager_suite_controller.dart';
import '../features/manager_suite/domain/inventory_ledger.dart';
import '../features/manager_suite/domain/office.dart';
import '../features/manager_suite/presentation/manager_shell.dart';
import '../features/offers/presentation/deals_screen.dart';
import '../features/order_tracking/domain/tracked_order.dart';
import '../features/order_tracking/presentation/order_status_screen.dart';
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

const OfferPrograms _programs = OfferPrograms(
  welcome: Money(1500),
  welcomeDays: 30,
  stampTarget: 8,
  stampSignupBonus: 1,
  stampRewardDays: 60,
);

OffersSnapshot _snap({
  bool verified = true,
  int credits = 0,
  Money saved = Money.zero,
  OfferMembership? membership,
  int early = 0,
  List<DishDrop> drops = const <DishDrop>[],
  List<OfferReward> rewards = const <OfferReward>[],
  bool programs = false,
  LoyaltyCard? loyalty,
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
      programs: programs ? _programs : null,
      loyalty: loyalty,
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

  @override
  Future<MemberPerks?> claimPerks() async => const PerksClosed();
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

final class _History implements OrderHistory {
  @override
  Future<List<HistoryOrder>?> recent({int limit = 10}) async => <HistoryOrder>[
        HistoryOrder(
          id: 'p1',
          number: 214,
          createdAt: DateTime.utc(2026, 11, 9),
          total: const Money(4900),
          stage: OrderStage.done,
          plates: <HistoryPlate>[
            HistoryPlate(
              title: 'سلمون مشوي · أرز بسمتي',
              proteinId: MawzoonCatalog.grilledSalmon.id,
              carbId: MawzoonCatalog.steamedBasmati.id,
              fiberId: MawzoonCatalog.charredGardenVeggies.id,
              scale: PortionScale.standardBalance,
            ),
          ],
        ),
        HistoryOrder(
          id: 'p2',
          number: 198,
          createdAt: DateTime.utc(2026, 11, 3),
          total: const Money(8900),
          stage: OrderStage.done,
          plates: <HistoryPlate>[
            HistoryPlate(
              title: 'انتركوت مدخّن · برغل',
              proteinId: MawzoonCatalog.smokedEntrecote.id,
              carbId: MawzoonCatalog.wholeBulgur.id,
              fiberId: MawzoonCatalog.mediterraneanSumacSalad.id,
              scale: PortionScale.standardBalance,
            ),
            HistoryPlate(
              title: 'دجاج مشوي · أرز',
              proteinId: MawzoonCatalog.herbGrilledBreast.id,
              carbId: MawzoonCatalog.steamedBasmati.id,
              fiberId: MawzoonCatalog.charredGardenVeggies.id,
              scale: PortionScale.standardBalance,
            ),
          ],
        ),
      ];
}

/// Fake office numbers for the Today tab screenshot.
final class _Office implements OfficeGateway, OfferSettingsAdmin {
  OfficePeriod _p(int c, int o) => OfficePeriod(
        collected: Money(c),
        collectedOrders: o,
        unpaid: const Money(28800),
        unpaidOrders: 6,
        completedOrders: o,
        customers: 90,
        returningCustomers: 37,
        newCustomers: 53,
      );

  @override
  Future<OfficeSummary?> summary(DateTime from, DateTime to) async =>
      OfficeSummary(
        current: _p(585200, 119),
        previous: _p(522500, 110),
        byHour: <int>[
          for (int h = 0; h < 24; h++)
            const <int, int>{11: 3, 12: 14, 13: 22, 14: 11, 15: 5, 16: 4, 17: 7, 18: 16, 19: 21, 20: 15, 21: 8, 22: 2}[h] ?? 0,
        ],
        topPlates: const <TopPlate>[
          TopPlate(title: 'جمرة التوازن', plates: 41),
          TopPlate(title: 'دخان وبرغل', plates: 29),
          TopPlate(title: 'سماق وكينوا', plates: 23),
        ],
        discounts: const <String, Money>{
          'welcome': Money(28500),
          'stamp': Money(14400),
          'bundle': Money(9800),
          'coupon': Money(8500),
        },
        cancelledOrders: 3,
        cancelled: const Money(14100),
        expiredOrders: 0,
        welcomeRedeemed: 74,
        welcomeGiven: const Money(111000),
        welcomeOrderedAgain: 34,
      );

  @override
  Future<OfficeFunnel?> funnel(DateTime from, DateTime to) async =>
      const OfficeFunnel(
        appOpen: 412,
        plateViewed: 356,
        orderTapped: 141,
        orderPlaced: 118,
        oldestEventAt: null,
      );

  @override
  Future<OrdersPage?> orders({
    required DateTime from,
    required DateTime to,
    OrderFilter filter = OrderFilter.all,
    String? search,
    int? before,
    int limit = 30,
  }) async =>
      const OrdersPage(rows: <OfficeOrderRow>[], nextBefore: null);

  @override
  Future<OfficeOrderDetail?> order(String id) async => null;

  @override
  Future<List<OfficeCustomer>?> customers(
    CustomerSort sort, {
    int offset = 0,
    int limit = 50,
  }) async =>
      const <OfficeCustomer>[];

  @override
  Future<ActivityPage?> activity({
    String? area,
    int? before,
    int limit = 50,
  }) async =>
      const ActivityPage(rows: <ActivityRow>[], nextBefore: null);

  @override
  Future<OfferSettings?> settings() async => null;

  @override
  Future<AdminResult> saveSettings(Map<String, Object?> changes) async =>
      AdminResult.ok;
}

/// A kitchen board mid-service with the pull list, "next" and low stock.
class _BoardShot extends StatefulWidget {
  const _BoardShot();

  @override
  State<_BoardShot> createState() => _BoardShotState();
}

class _BoardShotState extends State<_BoardShot> {
  late final KitchenBoardController _board = KitchenBoardController();
  final ValueNotifier<MenuAvailability> _stock =
      ValueNotifier<MenuAvailability>(
    MenuAvailability(<String, StockStatus>{
      MawzoonCatalog.grilledSalmon.id: const RunningLow(portionsRemaining: 6),
      MawzoonCatalog.sweetPotatoWedges.id: const SoldOut(
        reason: SoldOutReason.belowSafetyBuffer,
        portionsRemaining: 0,
      ),
    }),
  );

  @override
  void initState() {
    super.initState();
    PlateSelection plate(ProteinOption p, CarbOption c, FiberOption f) =>
        PlateSelection.empty.select(p).select(c).select(f);
    KitchenTicket t(String code, int minutes, List<PlateSelection> plates) =>
        KitchenTicket.fromOrder(
          OrderDraft(
            plates: plates,
            mode: FulfilmentMode.pickup,
            payment: PaymentMethod.counter,
          ),
          code: code,
          placedAt: DateTime.now().subtract(Duration(minutes: minutes)),
        );
    final PlateSelection a = plate(
      MawzoonCatalog.smokedEntrecote,
      MawzoonCatalog.wholeBulgur,
      MawzoonCatalog.mediterraneanSumacSalad,
    );
    final PlateSelection b = plate(
      MawzoonCatalog.herbGrilledBreast,
      MawzoonCatalog.steamedBasmati,
      MawzoonCatalog.charredGardenVeggies,
    );
    _board
      ..receive(t('M-209', 14, <PlateSelection>[b]))
      ..receive(t('M-211', 9, <PlateSelection>[a, a, a, a]))
      ..receive(t('M-214', 2, <PlateSelection>[a]));
  }

  @override
  void dispose() {
    _board.dispose();
    _stock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      KitchenBoardScreen(controller: _board, availability: _stock);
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
  final AnalyticsConsent _consent = AnalyticsConsent(store: _PreviewConsentStore());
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
      case 'm15-out':
        await _set(_snap(verified: false, programs: true));
        await _go(const DealsScreen());
      case 'm15-home-out':
        await _set(_snap(verified: false, programs: true));
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
      case 'm15-in':
        await _set(
          _snap(
            programs: true,
            loyalty: const LoyaltyCard(stamps: 5, target: 8, lifetime: 5),
            rewards: <OfferReward>[
              OfferReward(
                code: 'WL-AAAA',
                value: const Money(1500),
                endsAt: _now.add(const Duration(days: 29)),
                kind: RewardKind.welcome,
              ),
            ],
          ),
        );
        await _go(const DealsScreen());
      case 'm15-account':
        await _set(
          _snap(
            programs: true,
            loyalty: const LoyaltyCard(stamps: 5, target: 8, lifetime: 5),
            rewards: <OfferReward>[
              OfferReward(
                code: 'WL-AAAA',
                value: const Money(1500),
                endsAt: _now.add(const Duration(days: 29)),
                kind: RewardKind.welcome,
              ),
            ],
          ),
        );
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        final Element? e = _find(
          (Widget w) => w.key == const ValueKey<String>('account.button'),
        );
        if (e != null) await _press(e);
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      case 'm15-checkout':
        _offers.coupon = const CouponAccepted(
          CouponTerms(kind: CouponKind.fixed, value: 1500),
        );
        await _set(
          _snap(
            programs: true,
            loyalty: const LoyaltyCard(stamps: 5, target: 8, lifetime: 5),
            rewards: <OfferReward>[
              OfferReward(
                code: 'WL-AAAA',
                value: const Money(1500),
                endsAt: _now.add(const Duration(days: 29)),
                kind: RewardKind.welcome,
              ),
            ],
          ),
        );
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _tapContaining('اطلب الآن');
        await Future<void>.delayed(const Duration(milliseconds: 1600));
      case 'm15-receipt':
        await _set(
          _snap(
            programs: true,
            loyalty: const LoyaltyCard(stamps: 5, target: 8, lifetime: 5),
          ),
        );
        await _go(
          OrderStatusScreen(
            orderId: 'o-1',
            initial: TrackedOrder(
              id: 'o-1',
              number: 214,
              stage: OrderStage.awaitingPayment,
              total: const Money(3300),
              dueAt: DateTime.now().add(const Duration(minutes: 12)),
              discount: const Money(1500),
              discountSource: DiscountSource.coupon,
              plates: const <TrackedPlate>[
                TrackedPlate(title: 'جمرة التوازن', price: Money(4800)),
              ],
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      case 'm15-today':
        final ManagerSuiteController suite = ManagerSuiteController(
          ledger: InventoryLedger.stockedFor(60),
        );
        await _go(
          ManagerShell(controller: suite, offers: _Admin(), office: _Office()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      case 'm15-kitchen':
        await _go(const _BoardShot());
        await Future<void>.delayed(const Duration(milliseconds: 800));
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
      case 'm16-account':
        await _run('m15-account');
        await _scrollTo('account.delete');
      case 'm16-delete':
        await _run('m16-account');
        final Element? del = _find(
          (Widget w) => w.key == const ValueKey<String>('account.delete'),
        );
        if (del != null) await _press(del);
        await Future<void>.delayed(const Duration(milliseconds: 1000));
      case 'm16-checkout':
        await _run('m15-checkout');
        await _tapContaining('توصيل');
        await Future<void>.delayed(const Duration(milliseconds: 600));
      case 'm16-erase':
        _nav.currentState!.popUntil((Route<dynamic> r) => r.isFirst);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        unawaited(
          showEraseCustomerSheet(_nav.currentContext!, eraser: _PreviewEraser()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 900));
        await _type('0541234518');
        final Element? look = _find(
          (Widget w) => w.key == const ValueKey<String>('erase.lookup'),
        );
        if (look != null) await _press(look);
        await Future<void>.delayed(const Duration(milliseconds: 600));
        final Element? tick = _find(
          (Widget w) => w.key == const ValueKey<String>('erase.verified'),
        );
        if (tick != null) await _press(tick);
        await _scrollTo('erase.confirm');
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

  /// Scrolls the nearest scrollable so the keyed widget is on screen.
  Future<void> _scrollTo(String key) async {
    final Element? e = _find((Widget w) => w.key == ValueKey<String>(key));
    if (e != null) {
      await Scrollable.ensureVisible(e, duration: Duration.zero);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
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
        builder: (BuildContext context, Widget? app) => AccountScope(
          deleter: _PreviewDeleter(),
          analytics: _consent,
          openUrl: (Uri _) async => true,
          child: OffersScope(
          controller: _controller,
          verifier: _Verifier(),
          verifiedPhone: () => '972501234567',
          child: OrderGatewayScope(
            gateway: _Orders(),
            history: _History(),
            child: MenuScope(
              book: RecipeBook.published,
              child: app!,
            ),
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

// Preview-only fakes for the Module 16 screens: nothing is really deleted.
final class _PreviewDeleter implements AccountDeleter {
  @override
  Future<DeleteOutcome> deleteMyAccount() async => DeleteOutcome.failed;
}

final class _PreviewConsentStore implements ConsentStore {
  bool? _v;

  @override
  Future<bool?> read() async => _v;

  @override
  Future<void> write(bool enabled) async => _v = enabled;
}

final class _PreviewEraser implements CustomerEraser {
  @override
  Future<ErasePreviewAnswer> preview(String e164) async =>
      const ErasePreviewAnswer(
        EraseResult.ok,
        ErasePreview(phoneTail: '18', orders: 3, lastOrderNumber: 214),
      );

  @override
  Future<EraseResult> erase(String e164) async => EraseResult.failed;
}
