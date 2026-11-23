import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/kitchen_display/domain/prep_forecast.dart';
import 'package:mawzoon/features/manager_suite/domain/office.dart';
import 'package:mawzoon/services/office_wire.dart';

Map<String, dynamic> _period(int collected) => <String, dynamic>{
      'collected_minor_units': collected,
      'collected_orders': 2,
      'unpaid_minor_units': 288,
      'unpaid_orders': 1,
      'completed_orders': 3,
      'customers': 4,
      'returning_customers': 1,
      'new_customers': 3,
    };

void main() {
  test('office_summary reads whole', () {
    final OfficeSummary s = officeSummaryFrom(<String, dynamic>{
      'current': _period(9800),
      'previous': _period(0),
      'by_hour': <int>[0, 0, 5],
      'top_plates': <Map<String, dynamic>>[
        <String, dynamic>{
          'title': 'جمرة',
          'signature_plate_id': 'x',
          'plates': 41
        },
      ],
      'discounts': <String, dynamic>{'welcome': 1500, 'credit': 4900},
      'cancelled': <String, dynamic>{
        'orders': 3,
        'minor_units': 14100,
        'expired_orders': 2,
      },
      'welcome': <String, dynamic>{
        'redeemed': 4,
        'minor_units': 6000,
        'ordered_again': 1,
      },
    });
    expect(s.current.collected, const Money(9800));
    expect(s.current.averageOrder, const Money(4900));
    expect(s.current.returningPercent, 25);
    expect(s.byHour.length, 24, reason: 'short answers are padded');
    expect(peakHour(s.byHour), 2);
    expect(s.topPlates.single.plates, 41);
    expect(s.discountTotal, const Money(6400));
    expect((s.cancelledOrders, s.expiredOrders), (3, 2));
    expect(s.welcomeAgainPercent, 25);
  });

  test('no orders: no average, no percent, no division by zero', () {
    final OfficePeriod p = officePeriodFrom(<String, dynamic>{
      'collected_minor_units': 0,
      'collected_orders': 0,
      'customers': 0,
    });
    expect(p.averageOrder, isNull);
    expect(p.returningPercent, isNull);
    expect(changePercent(5, 0), isNull);
    expect(changePercent(150, 100), 50);
    expect(changePercent(50, 100), -50);
  });

  test('funnel: the biggest drop is named', () {
    final OfficeFunnel f = officeFunnelFrom(<String, dynamic>{
      'app_open': 412,
      'plate_viewed': 356,
      'order_tapped': 141,
      'order_placed': 118,
      'oldest_event_at': '2026-09-01T00:00:00Z',
    });
    final (FunnelStep, FunnelStep, int)? d = f.biggestDrop;
    expect(d, (FunnelStep.plateViewed, FunnelStep.orderTapped, 215));
    expect(f.oldestEventAt, isNotNull);
  });

  test('orders: rows, the 2-digit tail, and the next page', () {
    final OrdersPage p = ordersPageFrom(<String, dynamic>{
      'rows': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'a',
          'order_number': 214,
          'created_at': '2026-11-10T17:42:00Z',
          'status': 'ASSEMBLING',
          'paid': true,
          'plates': 1,
          'total_minor_units': 3300,
          'discount_minor_units': 1500,
          'discount': 'welcome',
          'customer_name': 'أحمد',
          'phone_tail': '18',
          'customer_orders': 6,
        },
      ],
      'next_before': 214,
    });
    expect(p.nextBefore, 214);
    final OfficeOrderRow r = p.rows.single;
    expect((r.number, r.phoneTail, r.returning), (214, '18', true));
    expect(r.discountLabel, 'welcome');
    expect(r.paid, isTrue);
  });

  test('an order from before events existed has an empty timeline', () {
    final OfficeOrderDetail d = officeOrderDetailFrom(<String, dynamic>{
      'id': 'a',
      'order_number': 3,
      'created_at': '2026-10-01T10:00:00Z',
      'status': 'COMPLETED',
      'total_minor_units': 100,
      'discount_minor_units': 0,
      'customer_orders': 1,
      'plates': <Map<String, dynamic>>[
        <String, dynamic>{'title': 'طبق'}
      ],
      'events': <Object?>[],
      'payments': <Object?>[],
    });
    expect(d.events, isEmpty);
    expect(d.plateTitles, <String>['طبق']);
  });

  test('customers: phone vs account, stamps optional', () {
    final List<OfficeCustomer> c = officeCustomersFrom(<Map<String, dynamic>>[
      <String, dynamic>{
        'key_kind': 'phone',
        'name': 'رامي',
        'phone_tail': '42',
        'orders': 23,
        'spent_minor_units': 110400,
        'last_at': '2026-11-10T10:00:00Z',
        'stamps': <String, dynamic>{'stamps': 7, 'target': 8},
      },
      <String, dynamic>{
        'key_kind': 'account',
        'orders': 2,
        'spent_minor_units': 9600,
        'stamps': null,
      },
    ]);
    expect((c[0].hasPhone, c[0].stamps, c[0].stampTarget), (true, 7, 8));
    expect((c[1].hasPhone, c[1].stamps, c[1].name), (false, null, null));
  });

  test('activity: changes become old/new pairs; a system row has no actor', () {
    final ActivityPage p = activityPageFrom(<String, dynamic>{
      'rows': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 9,
          'at': '2026-11-10T10:00:00Z',
          'actor_name': null,
          'area': 'offers',
          'action': 'update',
          'target': 'x',
          'changes': <String, dynamic>{
            'welcome_minor_units': <int>[1000, 1500],
          },
        },
      ],
      'next_before': 9,
    });
    expect(p.rows.single.actorName, isNull);
    expect(p.rows.single.changes['welcome_minor_units'], (1000, 1500));
    expect(p.nextBefore, 9);
  });

  test('prep forecast: thin history and ready', () {
    expect(
      prepForecastFrom(<String, dynamic>{'enough_history': false, 'days': 2}),
      isA<PrepThin>(),
    );
    final PrepReady r = prepForecastFrom(<String, dynamic>{
      'enough_history': true,
      'days': 4,
      'items': <Map<String, dynamic>>[
        <String, dynamic>{
          'name_ar': 'سلمون',
          'name_en': 'Salmon',
          'unit': 'gram',
          'average_minor_units': 4200,
          'stock_minor_units': 9000,
        },
      ],
    }) as PrepReady;
    expect(r.items.single.average, 4200);
  });

  test('settings: only changed keys are sent', () {
    final OfferSettings a = offerSettingsFrom(<String, dynamic>{
      'duo_minor_units': 8900,
      'family_minor_units': 17500,
      'referral_friend_minor_units': 1500,
      'referral_reward_minor_units': 1500,
      'welcome_minor_units': 1500,
      'welcome_days': 30,
      'stamp_target': 8,
      'stamp_signup_bonus': 1,
      'stamp_reward_days': 60,
    });
    final OfferSettings b = OfferSettings(
      duo: a.duo,
      family: a.family,
      referralFriend: a.referralFriend,
      referralReward: a.referralReward,
      welcome: const Money(2000),
      welcomeDays: a.welcomeDays,
      stampTarget: 6,
      stampSignupBonus: a.stampSignupBonus,
      stampRewardDays: a.stampRewardDays,
    );
    expect(b.changesFrom(a), <String, Object?>{
      'welcome_minor_units': 2000,
      'stamp_target': 6,
    });
    expect(a.changesFrom(a), isEmpty);
    expect(a.problem, isNull);
  });

  test('settings: a gift stamp count not below the target is refused', () {
    final OfferSettings s = OfferSettings(
      duo: const Money(1),
      family: const Money(1),
      referralFriend: const Money(1),
      referralReward: const Money(1),
      welcome: const Money(1),
      welcomeDays: 30,
      stampTarget: 3,
      stampSignupBonus: 3,
      stampRewardDays: 60,
    );
    expect(s.problem, 'stamp_signup_bonus');
  });
}
