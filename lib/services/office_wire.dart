import '../core/pricing/money.dart';
import '../features/kitchen_display/domain/prep_forecast.dart';
import '../features/manager_suite/domain/customer_erasure.dart' show ErasePreview;
import '../features/manager_suite/domain/office.dart';

// How the office's `office_*` answers read
// (supabase/migrations/20261110120000_module15_loyalty_office.sql).
// Pure functions: no client, no I/O.

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
Money _money(Object? v) => Money(_int(v));
DateTime? _time(Object? v) => v is String ? DateTime.tryParse(v) : null;
String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

/// `current` / `previous` of `office_summary`.
OfficePeriod officePeriodFrom(Map<String, dynamic> m) => OfficePeriod(
      collected: _money(m['collected_minor_units']),
      collectedOrders: _int(m['collected_orders']),
      unpaid: _money(m['unpaid_minor_units']),
      unpaidOrders: _int(m['unpaid_orders']),
      completedOrders: _int(m['completed_orders']),
      customers: _int(m['customers']),
      returningCustomers: _int(m['returning_customers']),
      newCustomers: _int(m['new_customers']),
    );

/// `office_summary()`.
OfficeSummary officeSummaryFrom(Map<String, dynamic> row) {
  final Map<String, dynamic> cancelled =
      (row['cancelled'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
  final Map<String, dynamic> welcome =
      (row['welcome'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
  final List<int> hours = <int>[
    for (final Object? n in (row['by_hour'] as List<dynamic>?) ?? <Object?>[])
      _int(n),
  ];
  // Always 24 slots, so a short answer can't shift the chart.
  while (hours.length < 24) {
    hours.add(0);
  }
  return OfficeSummary(
    current: officePeriodFrom(row['current'] as Map<String, dynamic>),
    previous: officePeriodFrom(row['previous'] as Map<String, dynamic>),
    byHour: hours.sublist(0, 24),
    topPlates: <TopPlate>[
      for (final Map<String, dynamic> t
          in ((row['top_plates'] as List<dynamic>?) ?? <Object?>[])
              .cast<Map<String, dynamic>>())
        TopPlate(title: t['title'] as String, plates: _int(t['plates'])),
    ],
    discounts: <String, Money>{
      for (final MapEntry<String, dynamic> e
          in ((row['discounts'] as Map<String, dynamic>?) ??
                  const <String, dynamic>{})
              .entries)
        e.key: _money(e.value),
    },
    cancelledOrders: _int(cancelled['orders']),
    cancelled: _money(cancelled['minor_units']),
    expiredOrders: _int(cancelled['expired_orders']),
    welcomeRedeemed: _int(welcome['redeemed']),
    welcomeGiven: _money(welcome['minor_units']),
    welcomeOrderedAgain: _int(welcome['ordered_again']),
  );
}

/// `office_funnel()`.
OfficeFunnel officeFunnelFrom(Map<String, dynamic> row) => OfficeFunnel(
      appOpen: _int(row['app_open']),
      plateViewed: _int(row['plate_viewed']),
      orderTapped: _int(row['order_tapped']),
      orderPlaced: _int(row['order_placed']),
      oldestEventAt: _time(row['oldest_event_at']),
    );

/// The status word `office_orders` expects.
String orderFilterKey(OrderFilter f) => f.name;

/// A line of `office_orders` (and the head of `office_order`).
OfficeOrderRow officeOrderRowFrom(Map<String, dynamic> r) => OfficeOrderRow(
      id: r['id'] as String,
      number: _int(r['order_number']),
      createdAt: DateTime.parse(r['created_at'] as String),
      status: r['status'] as String,
      paid: r['paid'] == true || r['paid_at'] != null,
      paymentMethod: r['payment_method'] as String?,
      orderType: r['order_type'] as String?,
      plates: r['plates'] is num ? _int(r['plates']) : 0,
      total: _money(r['total_minor_units']),
      discount: _money(r['discount_minor_units']),
      discountLabel: _text(r['discount']),
      customerName: _text(r['customer_name']),
      phoneTail: _text(r['phone_tail']),
      customerOrders: _int(r['customer_orders']),
    );

/// `office_orders()`.
OrdersPage ordersPageFrom(Map<String, dynamic> row) => OrdersPage(
      rows: <OfficeOrderRow>[
        for (final Map<String, dynamic> r
            in ((row['rows'] as List<dynamic>?) ?? <Object?>[])
                .cast<Map<String, dynamic>>())
          officeOrderRowFrom(r),
      ],
      nextBefore: (row['next_before'] as num?)?.toInt(),
    );

/// `office_order()`.
OfficeOrderDetail officeOrderDetailFrom(Map<String, dynamic> row) =>
    OfficeOrderDetail(
      row: officeOrderRowFrom(row),
      plateTitles: <String>[
        for (final Map<String, dynamic> p
            in ((row['plates'] as List<dynamic>?) ?? <Object?>[])
                .cast<Map<String, dynamic>>())
          (p['title'] as String?) ?? '',
      ],
      events: <OrderEvent>[
        for (final Map<String, dynamic> e
            in ((row['events'] as List<dynamic>?) ?? <Object?>[])
                .cast<Map<String, dynamic>>())
          OrderEvent(
            kind: e['kind'] as String,
            toStatus: e['to_status'] as String?,
            at: DateTime.parse(e['at'] as String),
            actorName: _text(e['actor_name']),
            byStaff: e['by_staff'] == true,
          ),
      ],
      payments: <OrderPayment>[
        for (final Map<String, dynamic> p
            in ((row['payments'] as List<dynamic>?) ?? <Object?>[])
                .cast<Map<String, dynamic>>())
          OrderPayment(
            method: (p['method'] as String?) ?? '',
            amount: _money(p['amount_minor_units']),
            status: (p['status'] as String?) ?? '',
            staffName: _text(p['staff_name']),
            at: _time(p['at']),
          ),
      ],
      note: _text(row['note']),
    );

/// `office_customers()`.
List<OfficeCustomer> officeCustomersFrom(List<dynamic> rows) =>
    <OfficeCustomer>[
      for (final Map<String, dynamic> c in rows.cast<Map<String, dynamic>>())
        OfficeCustomer(
          hasPhone: c['key_kind'] == 'phone',
          name: _text(c['name']),
          phoneTail: _text(c['phone_tail']),
          orders: _int(c['orders']),
          spent: _money(c['spent_minor_units']),
          firstAt: _time(c['first_at']),
          lastAt: _time(c['last_at']),
          stamps: switch (c['stamps']) {
            final Map<String, dynamic> s => _int(s['stamps']),
            _ => null,
          },
          stampTarget: switch (c['stamps']) {
            final Map<String, dynamic> s => _int(s['target']),
            _ => null,
          },
        ),
    ];

/// `office_activity()`.
ActivityPage activityPageFrom(Map<String, dynamic> row) => ActivityPage(
      rows: <ActivityRow>[
        for (final Map<String, dynamic> r
            in ((row['rows'] as List<dynamic>?) ?? <Object?>[])
                .cast<Map<String, dynamic>>())
          ActivityRow(
            id: _int(r['id']),
            at: DateTime.parse(r['at'] as String),
            actorName: _text(r['actor_name']),
            area: (r['area'] as String?) ?? '',
            action: (r['action'] as String?) ?? '',
            target: _text(r['target']),
            changes: <String, (Object?, Object?)>{
              for (final MapEntry<String, dynamic> e
                  in ((r['changes'] as Map<String, dynamic>?) ??
                          const <String, dynamic>{})
                      .entries)
                if (e.value is List && (e.value as List<dynamic>).length == 2)
                  e.key: (
                    (e.value as List<dynamic>)[0],
                    (e.value as List<dynamic>)[1],
                  ),
            },
          ),
      ],
      nextBefore: (row['next_before'] as num?)?.toInt(),
    );

/// `prep_forecast()`.
PrepForecast prepForecastFrom(Map<String, dynamic> row) {
  if (row['enough_history'] != true) return PrepThin(_int(row['days']));
  return PrepReady(<PrepItem>[
    for (final Map<String, dynamic> i
        in ((row['items'] as List<dynamic>?) ?? <Object?>[])
            .cast<Map<String, dynamic>>())
      PrepItem(
        nameAr: (i['name_ar'] as String?) ?? '',
        nameEn: (i['name_en'] as String?) ?? '',
        unit: (i['unit'] as String?) ?? '',
        average: _int(i['average_minor_units']),
        stock: _int(i['stock_minor_units']),
      ),
  ]);
}

/// An `offer_settings` row.
OfferSettings offerSettingsFrom(Map<String, dynamic> r) => OfferSettings(
      duo: _money(r['duo_minor_units']),
      family: _money(r['family_minor_units']),
      referralFriend: _money(r['referral_friend_minor_units']),
      referralReward: _money(r['referral_reward_minor_units']),
      welcome: _money(r['welcome_minor_units']),
      welcomeDays: _int(r['welcome_days']),
      stampTarget: _int(r['stamp_target']),
      stampSignupBonus: _int(r['stamp_signup_bonus']),
      stampRewardDays: _int(r['stamp_reward_days']),
    );

/// `erase_customer(p, false)`: what would be erased.
ErasePreview erasePreviewFrom(Map<String, dynamic> row) => ErasePreview(
      phoneTail: _text(row['phone_tail']) ?? '',
      orders: _int(row['orders']),
      lastOrderNumber: row['last_order_number'] == null
          ? null
          : _int(row['last_order_number']),
      lastOrderAt: _time(row['last_order_at']),
    );
