import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/core/pricing/offer_discount.dart';
import 'package:mawzoon/features/manager_suite/domain/customer_erasure.dart';
import 'package:mawzoon/features/manager_suite/domain/office.dart';
import 'package:mawzoon/features/manager_suite/domain/offers_admin.dart';

/// A busy evening, with every call recorded.
final class FakeOffice implements OfficeGateway, OfferSettingsAdmin {
  FakeOffice({this.unpaid = 2, this.moreActivity});

  /// The activity log's next page cursor; null: one page.
  final int? moreActivity;
  final List<int?> activityBefores = <int?>[];

  /// Orders not paid yet, in every summary.
  int unpaid;

  final List<String> summaries = <String>[];
  final List<(OrderFilter, String, String?)> orderCalls =
      <(OrderFilter, String, String?)>[];
  final List<CustomerSort> sorts = <CustomerSort>[];
  final List<String?> areas = <String?>[];

  @override
  Future<OfficeSummary?> summary(DateTime from, DateTime to) async {
    summaries.add('${sqlDate(from)}..${sqlDate(to)}');
    return OfficeSummary(
      current: OfficePeriod(
        collected: const Money(486000),
        collectedOrders: 52,
        unpaid: Money(unpaid * 9300),
        unpaidOrders: unpaid,
        completedOrders: 52,
        customers: 40,
        returningCustomers: 31,
        newCustomers: 9,
      ),
      previous: const OfficePeriod(
        collected: Money(433900),
        collectedOrders: 48,
        unpaid: Money.zero,
        unpaidOrders: 0,
        completedOrders: 48,
        customers: 40,
        returningCustomers: 33,
        newCustomers: 7,
      ),
      byHour: <int>[
        for (int h = 0; h < 24; h++)
          const <int, int>{
                11: 2, 12: 6, 13: 11, 14: 9, 15: 4, 16: 3, 17: 5, 18: 10, //
                19: 15, 20: 18, 21: 12, 22: 6, 23: 2,
              }[h] ??
              0,
      ],
      topPlates: const <TopPlate>[
        TopPlate(title: 'صدر دجاج مشوي بالأعشاب', plates: 18),
        TopPlate(title: 'انتركوت مدخّن', plates: 14),
        TopPlate(title: 'سلمون مشوي', plates: 11),
        TopPlate(title: 'كفتة مفرومة بالبهارات', plates: 9),
      ],
      discounts: const <String, Money>{
        'coupon': Money(16800),
        'bundle': Money(12000),
        'welcome': Money(7400),
        'stamp': Money(5000),
        'member': Money.zero,
      },
      cancelledOrders: 3,
      cancelled: const Money(21400),
      expiredOrders: 1,
      welcomeRedeemed: 4,
      welcomeGiven: const Money(7400),
      welcomeOrderedAgain: 2,
    );
  }

  @override
  Future<OfficeFunnel?> funnel(DateTime from, DateTime to) async =>
      const OfficeFunnel(
        appOpen: 1240,
        plateViewed: 812,
        orderTapped: 236,
        orderPlaced: 188,
        oldestEventAt: null,
      );

  OfficeOrderRow _row(int n, String status, {bool paid = true}) =>
      OfficeOrderRow(
        id: 'id$n',
        number: n,
        createdAt: DateTime(2026, 12, 2, 19, n % 60),
        status: status,
        paid: paid,
        paymentMethod: 'counter',
        orderType: 'PICKUP',
        plates: 2,
        total: const Money(11200),
        discount: Money.zero,
        discountLabel: null,
        customerName: 'سارة',
        phoneTail: '21',
        customerOrders: 3,
      );

  @override
  Future<OrdersPage?> orders({
    required DateTime from,
    required DateTime to,
    OrderFilter filter = OrderFilter.all,
    String? search,
    int? before,
    int limit = 30,
  }) async {
    orderCalls.add((filter, '${sqlDate(from)}..${sqlDate(to)}', search));
    return OrdersPage(
      rows: <OfficeOrderRow>[
        _row(1048, 'ASSEMBLING'),
        _row(1047, 'AWAITING_PAYMENT', paid: false),
        _row(1046, 'READY'),
      ],
      nextBefore: null,
    );
  }

  @override
  Future<OfficeOrderDetail?> order(String id) async => null;

  @override
  Future<List<OfficeCustomer>?> customers(
    CustomerSort sort, {
    int offset = 0,
    int limit = 50,
  }) async {
    sorts.add(sort);
    return <OfficeCustomer>[
      OfficeCustomer(
        hasPhone: true,
        name: 'رامي',
        phoneTail: '42',
        orders: 23,
        spent: const Money(110400),
        firstAt: DateTime(2026, 10, 3),
        lastAt: DateTime(2026, 12, 1),
        stamps: 7,
        stampTarget: 8,
      ),
    ];
  }

  @override
  Future<ActivityPage?> activity({
    String? area,
    int? before,
    int limit = 50,
  }) async {
    areas.add(area);
    activityBefores.add(before);
    return ActivityPage(
      rows: <ActivityRow>[
        ActivityRow(
          id: 1,
          at: DateTime(2026, 12, 2, 9),
          actorName: 'لينا',
          area: 'stock',
          action: 'count',
          target: 'chicken_breast',
          changes: const <String, (Object?, Object?)>{},
        ),
      ],
      nextBefore: before == null ? moreActivity : null,
    );
  }

  @override
  Future<OfferSettings?> settings() async => null;

  @override
  Future<AdminResult> saveSettings(Map<String, Object?> changes) async =>
      AdminResult.ok;
}

/// Coupons and nothing else of note.
final class FakeOffersAdmin implements OffersAdmin {
  FakeOffersAdmin({this.manager, List<AdminCoupon>? coupons})
      : rows = coupons ??
            <AdminCoupon>[
              const AdminCoupon(
                code: 'FIRST20',
                kind: CouponKind.percent,
                value: 2000,
                firstOrderOnly: true,
              ),
              AdminCoupon(
                code: 'SUMMER10',
                kind: CouponKind.percent,
                value: 1000,
                maxRedemptions: 100,
                endsAt: DateTime(2026, 12, 4, 23, 59),
              ),
              const AdminCoupon(
                code: 'RAMADAN',
                kind: CouponKind.percent,
                value: 1500,
                active: false,
              ),
            ];

  /// Answers "manager?"; yes when null.
  final Future<bool> Function()? manager;
  List<AdminCoupon> rows;
  final List<AdminCoupon> saved = <AdminCoupon>[];
  AdminResult writeResult = AdminResult.ok;

  @override
  Future<bool> isManager() => manager?.call() ?? Future<bool>.value(true);

  @override
  Future<List<AdminCoupon>?> coupons() async => rows;

  @override
  Future<AdminResult> saveCoupon(AdminCoupon coupon) async {
    saved.add(coupon);
    return writeResult;
  }

  @override
  Future<List<AdminPlan>?> plans() async => const <AdminPlan>[];

  @override
  Future<AdminResult> savePlan(AdminPlan plan) async => writeResult;

  @override
  Future<List<AdminDrop>?> drops() async => const <AdminDrop>[];

  @override
  Future<AdminResult> setDrop(String itemId, DateTime? publicFrom) async =>
      writeResult;

  @override
  Future<List<AdminSale>?> sales() async => const <AdminSale>[];

  @override
  Future<RefundOutcome> refund(String saleId) async =>
      const RefundOutcome(AdminResult.failed);
}

/// Erases nobody.
final class FakeEraser implements CustomerEraser {
  @override
  Future<ErasePreviewAnswer> preview(String e164) async =>
      const ErasePreviewAnswer(EraseResult.notFound);

  @override
  Future<EraseResult> erase(String e164) async => EraseResult.failed;
}
