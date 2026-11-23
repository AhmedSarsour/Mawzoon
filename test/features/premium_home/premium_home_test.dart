import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/core/nutrition/portion_scale.dart';
import 'package:mawzoon/core/pricing/money.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_placement.dart';
import 'package:mawzoon/features/cart_checkout/presentation/order_gateway_scope.dart';
import 'package:mawzoon/features/curated_menu/data/signature_plate_catalog.dart';
import 'package:mawzoon/features/order_tracking/domain/tracked_order.dart';
import 'package:mawzoon/features/order_tracking/presentation/order_status_screen.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/features/order_tracking/domain/ready_notice.dart';
import 'package:mawzoon/features/premium_home/domain/event_log.dart';
import 'package:mawzoon/features/premium_home/domain/guest_habits.dart';
import 'package:mawzoon/features/premium_home/presentation/premium_entry.dart';
import 'package:mawzoon/features/premium_home/presentation/premium_home_screen.dart';
import 'package:mawzoon/features/premium_home/presentation/real_plate.dart';
import 'package:mawzoon/features/premium_home/presentation/welcome_screen.dart';
import 'package:mawzoon/ui_primitives/menu/menu_scope.dart';
import 'package:mawzoon/ui_primitives/motion/motion.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

const BundledMawzoonFonts _fonts = BundledMawzoonFonts();
final DateTime _now = DateTime(2026, 10, 27, 13);

const PlateSelection _kofta = PlateSelection(
  protein: MawzoonCatalog.koftaSpicedMince,
  carb: MawzoonCatalog.wholeWheatPasta,
  fiber: MawzoonCatalog.mediterraneanSumacSalad,
  scale: PortionScale.athleticLoad,
);

MenuAvailability _soldOut(Set<String> ids) =>
    MenuAvailability(<String, StockStatus>{
      for (final String id in ids)
        id: const SoldOut(
          reason: SoldOutReason.belowSafetyBuffer,
          portionsRemaining: 0,
        ),
    });

Finder _well(String label) => find.byWidgetPredicate(
      (Widget w) => w is TactileFeedbackWell && w.semanticLabel == label,
    );

Finder _wellStarting(String prefix) => find.byWidgetPredicate(
      (Widget w) =>
          w is TactileFeedbackWell &&
          (w.semanticLabel?.startsWith(prefix) ?? false),
    );

final class _Tracker implements OrderTracker {
  TrackedOrder? open;

  @override
  Stream<TrackedOrder?> watch(String orderId) =>
      Stream<TrackedOrder?>.value(open);

  @override
  Future<TrackedOrder?> openOrder() async => open;

  @override
  Future<CancelResult> cancel(String orderId) async => CancelResult.cancelled;
}

final class _Gateway implements OrderGateway {
  @override
  Future<PlaceOrderOutcome> place(
    OrderDraft draft, {
    required String idempotencyKey,
  }) async =>
      OrderPlaced(
        orderId: 'o-1',
        orderNumber: 50,
        total: draft.price.total,
        awaitingPayment: true,
        paymentDueAt: DateTime(2026, 10, 27, 14),
      );
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(390, 844),
  MenuAvailability availability = MenuAvailability.everything,
  AppLanguage language = AppLanguage.arabic,
  Brightness brightness = Brightness.dark,
  _Tracker? tracker,
  double textScale = 1,
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(brightness, language: language, fonts: _fonts),
      locale: Locale(language.code),
      supportedLocales: mawzoonSupportedLocales,
      localizationsDelegates: mawzoonLocalizationsDelegates,
      builder: (BuildContext context, Widget? app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: MenuScope(
          availability: availability,
          child: tracker == null
              ? app!
              : OrderGatewayScope(
                  gateway: _Gateway(),
                  tracker: tracker,
                  child: app!,
                ),
        ),
      ),
      home: home,
    ),
  );
  // Two frames: habits/open-order lookups are async, then their routes build.
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

PremiumHomeScreen _home(GuestHabits habits, [MemoryHabitStore? store]) =>
    PremiumHomeScreen(
      store: store ?? MemoryHabitStore(habits),
      habits: habits,
      clock: () => _now,
    );

final GuestHabits _welcomed =
    GuestHabits.fresh.welcome(PortionScale.standardBalance);

void main() {
  group('first look', () {
    testWidgets('opens on a complete chef plate with a live order button',
        (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed));
      final house = SignaturePlateCatalog.all.first;
      expect(find.text(house.name.ar), findsWidgets);
      final TactileFeedbackWell order =
          tester.widget(_wellStarting('اطلب الآن'));
      expect(order.enabled, isTrue);
      expect(find.textContaining('49.00 ₪'), findsWidgets);
    });

    testWidgets('never shows an empty plate or a zero',
        (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed));
      expect(find.text('0'), findsNothing);
      expect(find.textContaining('0 kcal'), findsNothing);
      expect(find.textContaining('أكمل الأقسام'), findsNothing);
    });

    testWidgets('a returning guest sees their usual, ready to repeat',
        (WidgetTester tester) async {
      GuestHabits h = _welcomed;
      for (int i = 0; i < 4; i++) {
        h = h.recordOrder(_kofta, _now.subtract(Duration(days: i)));
      }
      await _pump(tester, _home(h));
      expect(find.text('طلبك المعتاد'), findsOneWidget);
      expect(find.text('طلبته 4 مرات هذا الشهر'), findsOneWidget);
      expect(_wellStarting('اطلبه مجددًا'), findsOneWidget);
      expect(find.textContaining('64.00 ₪'), findsWidgets);
    });

    testWidgets('one past order says nothing about frequency',
        (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed.recordOrder(_kofta, _now)));
      expect(find.textContaining('طلبته'), findsNothing);
    });
  });

  group('choosing', () {
    testWidgets('a rail tap swaps the hero plate', (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed));
      final kofta = SignaturePlateCatalog.all
          .firstWhere((p) => p.id == 'signature.kofta_al_dente');
      await tester.ensureVisible(_well(kofta.name.ar));
      await tester.pump();
      await tester.tap(_well(kofta.name.ar));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.descendant(
          of: find.byType(PremiumHomeScreen),
          matching: find.text(kofta.name.ar),
        ),
        findsNWidgets(2),
        reason: 'the title and the rail label',
      );
    });

    testWidgets('the portion switch changes the price and is remembered',
        (WidgetTester tester) async {
      final MemoryHabitStore store = MemoryHabitStore(_welcomed);
      await _pump(tester, _home(_welcomed, store));
      await tester.tap(_well('رياضي'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('64.00 ₪'), findsWidgets);
      expect(store.habits.portion, PortionScale.athleticLoad);
    });

    testWidgets('house plate sold out: the next chef plate leads',
        (WidgetTester tester) async {
      final house = SignaturePlateCatalog.all.first;
      await _pump(
        tester,
        _home(_welcomed),
        availability: _soldOut(<String>{house.protein.id}),
      );
      expect(find.text('مميز'), findsNothing);
      expect(
        find.text(SignaturePlateCatalog.all[1].name.ar),
        findsWidgets,
      );
      final TactileFeedbackWell rail =
          tester.widget(_wellStarting('${house.name.ar}،'));
      expect(rail.enabled, isFalse, reason: 'sold-out plate is not tappable');
    });

    testWidgets('nothing orderable: says so, no order button',
        (WidgetTester tester) async {
      await _pump(
        tester,
        _home(_welcomed),
        availability: _soldOut(<String>{
          for (final p in MawzoonCatalog.proteins) p.id,
        }),
      );
      expect(find.text('القائمة تتجدّد — جرّب بعد قليل'), findsOneWidget);
      expect(_wellStarting('اطلب'), findsNothing);
    });

    testWidgets('the swap sheet changes one component, live',
        (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed));
      await tester.tap(_well('عدّل المكوّنات'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(_well(MawzoonCatalog.proteins[1].name.ar));
      await tester.pump();
      await tester.tap(_well(MawzoonCatalog.proteins[1].name.ar));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(_wellStarting('تم'));
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text('طبقك'),
        findsOneWidget,
        reason: 'a second protein with potatoes + veggies is no chef plate',
      );
    });
  });

  group('ordering', () {
    testWidgets('order now → checkout → receipt, and it becomes the usual',
        (WidgetTester tester) async {
      final MemoryHabitStore store = MemoryHabitStore(_welcomed);
      await _pump(tester, _home(_welcomed, store), tracker: _Tracker());
      await tester.tap(_wellStarting('اطلب الآن'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(_well('تأكيد الطلب'));
      await tester.pump();
      await tester.tap(_well('تأكيد الطلب'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OrderStatusScreen), findsOneWidget);
      expect(store.habits.recent, hasLength(1));
      expect(
        store.habits.recent.first.sameDish(
          SignaturePlateCatalog.all.first.selectionAt(
            PortionScale.standardBalance,
          ),
        ),
        isTrue,
      );
    });

    testWidgets('an unpaid order open: chip + button lead to the receipt',
        (WidgetTester tester) async {
      final _Tracker tracker = _Tracker()
        ..open = const TrackedOrder(
          id: 'o-9',
          number: 41,
          stage: OrderStage.awaitingPayment,
          total: Money(4900),
        );
      await _pump(tester, _home(_welcomed), tracker: tracker);
      // Cold launch lands on the open order (A5); come back to home.
      expect(find.byType(OrderStatusScreen), findsOneWidget);
      Navigator.of(tester.element(find.byType(OrderStatusScreen))).pop();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('M-41'), findsWidgets);
      expect(_well('طلبك بانتظار الدفع'), findsOneWidget);
      await tester.tap(_well('طلبك بانتظار الدفع'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OrderStatusScreen), findsOneWidget);
    });
  });

  group('first launch', () {
    testWidgets('one question, then home at that portion',
        (WidgetTester tester) async {
      final MemoryHabitStore store = MemoryHabitStore();
      await _pump(tester, PremiumEntry(store: store));
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await tester.tap(_wellStarting('بعد التمرين'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PremiumHomeScreen), findsOneWidget);
      expect(store.habits.welcomed, isTrue);
      expect(store.habits.portion, PortionScale.athleticLoad);
      expect(find.textContaining('64.00 ₪'), findsWidgets);
    });

    testWidgets('a welcomed guest goes straight home',
        (WidgetTester tester) async {
      await _pump(tester, PremiumEntry(store: MemoryHabitStore(_welcomed)));
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.byType(PremiumHomeScreen), findsOneWidget);
    });
  });

  group('fits', () {
    for (final (String name, Size size, AppLanguage lang, double scale)
        in <(String, Size, AppLanguage, double)>[
      ('small phone', const Size(375, 667), AppLanguage.arabic, 1),
      ('English', const Size(390, 844), AppLanguage.english, 1),
      ('large text', const Size(390, 844), AppLanguage.arabic, 1.3),
    ]) {
      testWidgets('home on a $name without overflow',
          (WidgetTester tester) async {
        await _pump(
          tester,
          _home(_welcomed),
          size: size,
          language: lang,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
      });
      testWidgets('welcome on a $name without overflow',
          (WidgetTester tester) async {
        await _pump(
          tester,
          PremiumEntry(store: MemoryHabitStore()),
          size: size,
          language: lang,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('reduce motion: photos appear at once',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(fonts: _fonts),
        locale: const Locale('ar'),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        builder: (BuildContext context, Widget? app) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: app!,
        ),
        home: _home(_welcomed),
      ),
    );
    // Mid-drop: animated photos would be partly transparent here.
    await tester.pump(const Duration(milliseconds: 200));
    final Iterable<Opacity> plate = tester.widgetList<Opacity>(
      find.descendant(
        of: find.byType(RealPlate),
        matching: find.byType(Opacity),
      ),
    );
    expect(plate, isNotEmpty);
    expect(plate.every((Opacity o) => o.opacity == 1), isTrue);
    unawaited(Future<void>.value());
  });

  group('events', () {
    testWidgets('the funnel is recorded with plate and portion only',
        (WidgetTester tester) async {
      final _Events events = _Events();
      await _pump(
        tester,
        PremiumHomeScreen(
          store: MemoryHabitStore(_welcomed),
          habits: _welcomed,
          clock: () => _now,
          events: events,
        ),
        tracker: _Tracker(),
      );
      expect(events.seen.first.$1, AppEvent.appOpen);
      expect(events.seen[1].$1, AppEvent.plateViewed);
      await tester.tap(_wellStarting('اطلب الآن'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(_well('تأكيد الطلب'));
      await tester.pump();
      await tester.tap(_well('تأكيد الطلب'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(
        events.seen.map(((AppEvent, Map<String, String>) e) => e.$1),
        containsAllInOrder(<AppEvent>[
          AppEvent.orderTapped,
          AppEvent.orderPlaced,
        ]),
      );
      for (final (AppEvent _, Map<String, String> props) in events.seen) {
        expect(
          props.keys.toSet().difference(<String>{'plate', 'portion'}),
          isEmpty,
          reason: 'nothing about the guest',
        );
      }
    });
  });

  group('offline pill', () {
    testWidgets('appears only when the server stopped answering',
        (WidgetTester tester) async {
      final ValueNotifier<bool> online = ValueNotifier<bool>(true);
      addTearDown(online.dispose);
      await _pump(
        tester,
        PremiumHomeScreen(
          store: MemoryHabitStore(_welcomed),
          habits: _welcomed,
          clock: () => _now,
          online: online,
        ),
      );
      expect(find.text('بلا اتصال'), findsNothing);
      online.value = false;
      await tester.pump();
      expect(find.text('بلا اتصال'), findsOneWidget);
      expect(_wellStarting('اطلب الآن'), findsOneWidget);
    });
  });

  group('the plate moves', () {
    testWidgets('a swap wobbles it; a portion change does not',
        (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed));
      Matrix4 now() => tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byType(RealPlate),
                  matching: find.byKey(RealPlate.tiltKey),
                ),
          )
          .transform;
      final Matrix4 rest = now();

      await tester.tap(_well('رياضي'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(now(), rest, reason: 'same dish, no wobble');

      await tester.tap(_well(SignaturePlateCatalog.all[1].name.ar));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(now() == rest, isFalse, reason: 'new dish, it wobbles');

      await tester.pump(const Duration(seconds: 2));
      expect(now(), rest, reason: 'and settles level');
    });

    testWidgets('device motion leans it; reduced motion ignores that',
        (WidgetTester tester) async {
      final ValueNotifier<Offset> lean = ValueNotifier<Offset>(Offset.zero);
      addTearDown(lean.dispose);
      Widget plate(bool reduce) => Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduce),
              child: Center(
                child: RealPlate(
                  selection: _kofta,
                  width: 300,
                  lean: lean,
                ),
              ),
            ),
          );
      Matrix4 now() => tester
          .widget<Transform>(
            find
                .descendant(
                  of: find.byType(RealPlate),
                  matching: find.byKey(RealPlate.tiltKey),
                ),
          )
          .transform;
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark(fonts: _fonts), home: plate(false)),
      );
      await tester.pump(const Duration(seconds: 3));
      final Matrix4 rest = now();
      lean.value = const Offset(0.05, 0);
      await tester.pump();
      expect(now() == rest, isFalse, reason: 'sideways');
      lean.value = const Offset(0, 0.05);
      await tester.pump();
      expect(now() == rest, isFalse, reason: 'forward');

      lean.value = Offset.zero;
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark(fonts: _fonts), home: plate(true)),
      );
      await tester.pump();
      final Matrix4 still = now();
      lean.value = const Offset(0.05, 0.05);
      await tester.pump();
      expect(now(), still);
    });
  });

  testWidgets('perspective scales with the plate, so a tablet never clips',
      (WidgetTester tester) async {
    double depthAt(double width) => tester
        .widget<Transform>(
          find
              .descendant(
                of: find.byKey(ValueKey<double>(width)),
                matching: find.byKey(RealPlate.tiltKey),
              ),
        )
        .transform
        .entry(3, 2);
    final List<double> scaled = <double>[];
    for (final double w in <double>[300, 900]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(fonts: _fonts),
          home: OverflowBox(
            maxWidth: 1000,
            maxHeight: 1000,
            child: RealPlate(
              key: ValueKey<double>(w),
              selection: _kofta,
              width: w,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      scaled.add(depthAt(w) * w);
    }
    expect(scaled[0], closeTo(scaled[1], 0.0001));
  });

  group('pill plate direction', () {
    // Where each food's photo is drawn, protein first (paint order).
    Future<List<Offset>> centres(
      WidgetTester tester,
      TextDirection direction,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(fonts: _fonts),
          home: Directionality(
            textDirection: direction,
            child: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Center(child: RealPlate(selection: _kofta, width: 360)),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final Finder photos = find.descendant(
        of: find.byType(RealPlate),
        matching: find.byWidgetPredicate(
          (Widget w) => w is Semantics && (w.properties.image ?? false),
        ),
      );
      expect(photos, findsNWidgets(3));
      return <Offset>[
        for (int i = 0; i < 3; i++) tester.getCenter(photos.at(i)),
      ];
    }

    testWidgets('English: protein on the left, fibre on the right',
        (WidgetTester tester) async {
      final List<Offset> c = await centres(tester, TextDirection.ltr);
      expect(c[0].dx, lessThan(c[1].dx));
      expect(c[1].dx, lessThan(c[2].dx));
    });

    testWidgets('Arabic: protein on the right, fibre on the left',
        (WidgetTester tester) async {
      final List<Offset> c = await centres(tester, TextDirection.rtl);
      expect(c[0].dx, greaterThan(c[1].dx));
      expect(c[1].dx, greaterThan(c[2].dx));
    });
  });

  group('peak moment', () {
    testWidgets('home plate and receipt check mark share a Hero',
        (WidgetTester tester) async {
      await _pump(tester, _home(_welcomed), tracker: _Tracker());
      expect(
        tester
            .widgetList<Hero>(find.byType(Hero))
            .where((Hero h) => h.tag == orderHeroTag),
        hasLength(1),
      );
      await tester.tap(_wellStarting('اطلب الآن'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(_well('تأكيد الطلب'));
      await tester.pump();
      await tester.tap(_well('تأكيد الطلب'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(OrderStatusScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(OrderStatusScreen),
          matching: find.byWidgetPredicate(
            (Widget w) => w is Hero && w.tag == orderHeroTag,
          ),
        ),
        findsOneWidget,
      );
    });
  });

  group('ready offer on the receipt', () {
    const TrackedOrder unpaid = TrackedOrder(
      id: 'o-1',
      number: 12,
      stage: OrderStage.awaitingPayment,
      total: Money(4900),
    );

    Future<_Notifier> show(
      WidgetTester tester, {
      ReadyChoice choice = ReadyChoice.unasked,
      _StreamTracker? tracker,
    }) async {
      final _Notifier n = _Notifier(choice);
      await _pump(
        tester,
        OrderStatusScreen(
          orderId: 'o-1',
          initial: unpaid,
          notifier: n,
          tracker: tracker,
        ),
      );
      return n;
    }

    testWidgets('asks once, honestly; yes saves and closes',
        (WidgetTester tester) async {
      final _Notifier n = await show(tester);
      expect(find.text('نبلغك لما يجهز صحنك؟'), findsOneWidget);
      expect(find.textContaining('مفتوح في الخلفية'), findsOneWidget);
      await tester.ensureVisible(_well('نعم'));
      await tester.pump();
      await tester.tap(_well('نعم'));
      await tester.pump();
      expect(n.calls, <String>['accept']);
      expect(find.text('نبلغك لما يجهز صحنك؟'), findsNothing);
    });

    testWidgets('no is saved too', (WidgetTester tester) async {
      final _Notifier n = await show(tester);
      await tester.ensureVisible(_well('لا شكرًا'));
      await tester.pump();
      await tester.tap(_well('لا شكرًا'));
      await tester.pump();
      expect(n.calls, <String>['decline']);
    });

    testWidgets('never asked again', (WidgetTester tester) async {
      await show(tester, choice: ReadyChoice.off);
      expect(find.text('نبلغك لما يجهز صحنك؟'), findsNothing);
    });

    testWidgets('each stage change updates the shade, once',
        (WidgetTester tester) async {
      final _StreamTracker t = _StreamTracker();
      final _Notifier n =
          await show(tester, choice: ReadyChoice.on, tracker: t);
      t.out.add(unpaid.withStage(OrderStage.making));
      await tester.pump();
      await tester.pump();
      t.out.add(unpaid.withStage(OrderStage.making));
      await tester.pump();
      await tester.pump();
      t.out.add(unpaid.withStage(OrderStage.ready));
      await tester.pump();
      await tester.pump();
      expect(n.calls, <String>['update making', 'update ready']);
    });
  });
}

final class _Events implements EventLog {
  final List<(AppEvent, Map<String, String>)> seen =
      <(AppEvent, Map<String, String>)>[];

  @override
  void add(AppEvent event, [Map<String, String> props = const {}]) =>
      seen.add((event, props));

  @override
  Future<void> flush() async {}

  @override
  void dispose() {}
}

final class _Notifier implements ReadyNotifier {
  _Notifier(this.current);

  final ReadyChoice current;
  final List<String> calls = <String>[];

  @override
  Future<ReadyChoice> choice() async => current;

  @override
  Future<void> accept() async => calls.add('accept');

  @override
  Future<void> decline() async => calls.add('decline');

  @override
  Future<void> update(TrackedOrder order, AppLanguage language) async =>
      calls.add('update ${order.stage.name}');
}

final class _StreamTracker implements OrderTracker {
  final StreamController<TrackedOrder?> out =
      StreamController<TrackedOrder?>.broadcast();

  @override
  Stream<TrackedOrder?> watch(String orderId) => out.stream;

  @override
  Future<TrackedOrder?> openOrder() async => null;

  @override
  Future<CancelResult> cancel(String orderId) async => CancelResult.cancelled;
}
