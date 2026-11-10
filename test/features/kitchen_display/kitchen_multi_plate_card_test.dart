import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/features/cart_checkout/domain/delivery_address.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_station.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_ticket.dart';
import 'package:mawzoon/features/kitchen_display/presentation/kitchen_ticket_card.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

final PlateSelection _breast = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);
final PlateSelection _salmon = PlateSelection.empty
    .select(MawzoonCatalog.grilledSalmon)
    .select(MawzoonCatalog.steamedBasmati)
    .select(MawzoonCatalog.charredGardenVeggies);

KitchenTicket _ticket(List<PlateSelection> plates) => KitchenTicket.fromOrder(
      OrderDraft(
        plates: plates,
        mode: FulfilmentMode.pickup,
        payment: PaymentMethod.counter,
      ),
      code: 'M-142',
      placedAt: DateTime.utc(2026, 11, 2, 12),
    );

Future<List<(KitchenStation, int)>> _pump(
  WidgetTester tester,
  KitchenTicket ticket,
) async {
  final List<(KitchenStation, int)> taps = <(KitchenStation, int)>[];
  await tester.binding.setSurfaceSize(const Size(900, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.of(
        Brightness.dark,
        language: AppLanguage.arabic,
        fonts: const BundledMawzoonFonts(),
      ),
      locale: const Locale('ar'),
      supportedLocales: mawzoonSupportedLocales,
      localizationsDelegates: mawzoonLocalizationsDelegates,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            width: KdsMetrics.ticketWidth,
            child: KitchenTicketCard(
              ticket: ticket,
              now: DateTime.utc(2026, 11, 2, 12, 4),
              onStationTapped: (KitchenStation s, int plate) =>
                  taps.add((s, plate)),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return taps;
}

void main() {
  testWidgets('three plates: each is headed and has its own three stations',
      (WidgetTester tester) async {
    await _pump(tester, _ticket(<PlateSelection>[_breast, _salmon, _breast]));
    expect(find.text('الطبق 1'), findsOneWidget);
    expect(find.text('الطبق 2'), findsOneWidget);
    expect(find.text('الطبق 3'), findsOneWidget);
    expect(find.text('3 أطباق'), findsOneWidget);
    expect(find.text('جاهز: 0 من 3'), findsOneWidget);
    // Three plates x three stations.
    expect(find.text(KitchenStation.grill.label.ar), findsNWidgets(3));
    expect(find.text(KitchenStation.starch.label.ar), findsNWidgets(3));
    expect(find.text(KitchenStation.prep.label.ar), findsNWidgets(3));
  });

  testWidgets('a station tap says which plate it was on',
      (WidgetTester tester) async {
    final List<(KitchenStation, int)> taps =
        await _pump(tester, _ticket(<PlateSelection>[_breast, _salmon]));
    await tester.tap(find.text(KitchenStation.starch.label.ar).at(1));
    await tester.pump();
    expect(taps, <(KitchenStation, int)>[(KitchenStation.starch, 1)]);
  });

  testWidgets('a finished plate says so, and the count moves',
      (WidgetTester tester) async {
    KitchenTicket t = _ticket(<PlateSelection>[_breast, _salmon]);
    for (final KitchenStation s in KitchenStation.values) {
      t = t.toggle(s);
    }
    await _pump(tester, t);
    expect(find.text('الطبق 1 · جاهز'), findsOneWidget);
    expect(find.text('الطبق 2'), findsOneWidget);
    expect(find.text('جاهز: 1 من 2'), findsOneWidget);
  });

  testWidgets('one plate looks like it always did: no plate headers',
      (WidgetTester tester) async {
    await _pump(tester, _ticket(<PlateSelection>[_breast]));
    expect(find.text('الطبق 1'), findsNothing);
    expect(find.textContaining('جاهز:'), findsNothing);
    expect(find.text(KitchenStation.grill.label.ar), findsOneWidget);
  });
}
