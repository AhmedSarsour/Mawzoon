import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mawzoon/core/localization/localized_text.dart';
import 'package:mawzoon/core/menu/mawzoon_catalog.dart';
import 'package:mawzoon/core/menu/stock_status.dart';
import 'package:mawzoon/features/cart_checkout/domain/delivery_address.dart';
import 'package:mawzoon/features/cart_checkout/domain/order_draft.dart';
import 'package:mawzoon/features/kitchen_display/application/kitchen_board_controller.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_station.dart';
import 'package:mawzoon/features/kitchen_display/domain/prep_forecast.dart';
import 'package:mawzoon/features/kitchen_display/domain/kitchen_ticket.dart';
import 'package:mawzoon/features/kitchen_display/presentation/kitchen_board_screen.dart';
import 'package:mawzoon/features/plate_builder/domain/plate_selection.dart';
import 'package:mawzoon/ui_primitives/theme/theme.dart';

final PlateSelection _plate = PlateSelection.empty
    .select(MawzoonCatalog.herbGrilledBreast)
    .select(MawzoonCatalog.wholeBulgur)
    .select(MawzoonCatalog.charredGardenVeggies);

final DateTime _t0 = DateTime(2026, 11, 10, 12);

KitchenTicket _ticket(String code, int minutesAgo, {int plates = 1}) =>
    KitchenTicket.fromOrder(
      OrderDraft(
        plates: <PlateSelection>[for (int i = 0; i < plates; i++) _plate],
        mode: FulfilmentMode.pickup,
        payment: PaymentMethod.counter,
      ),
      code: code,
      placedAt: _t0.subtract(Duration(minutes: minutesAgo)),
    );

void main() {
  Future<KitchenBoardController> pump(
    WidgetTester tester, {
    required Size size,
    required List<KitchenTicket> tickets,
    ValueNotifier<MenuAvailability>? stock,
    PrepSource? prep,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final KitchenBoardController board = KitchenBoardController(
      chime: const SilentChime(),
      now: () => _t0,
    );
    for (final KitchenTicket t in tickets) {
      board.receive(t);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.of(
          Brightness.dark,
          language: AppLanguage.arabic,
          fonts: const BundledMawzoonFonts(),
        ),
        locale: const Locale('ar'),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        home: _Host(
          board: board,
          child: KitchenBoardScreen(
            controller: board,
            availability: stock,
            prep: prep,
          ),
        ),
      ),
    );
    await tester.pump();
    return board;
  }

  testWidgets(
      'the pull panel totals the open tickets and shrinks as stations '
      'are ticked', (WidgetTester tester) async {
    final KitchenBoardController board = await pump(
      tester,
      size: const Size(1280, 800),
      tickets: <KitchenTicket>[_ticket('A', 5, plates: 4)],
    );
    final Finder protein = find.byKey(
      ValueKey<String>('kds.pull.${MawzoonCatalog.herbGrilledBreast.id}'),
    );
    expect(
        find.byKey(const ValueKey<String>('kds.pull.panel')), findsOneWidget);
    expect(
      find.descendant(of: protein, matching: find.textContaining('4')),
      findsWidgets,
    );
    for (int plate = 0; plate < 4; plate++) {
      board.toggleStation('A', KitchenStation.grill, plate: plate);
    }
    await tester.pump();
    expect(protein, findsNothing);
  });

  testWidgets('only the oldest ticket wears "Next"',
      (WidgetTester tester) async {
    await pump(
      tester,
      size: const Size(1280, 800),
      tickets: <KitchenTicket>[_ticket('NEW', 1), _ticket('OLD', 14)],
    );
    expect(find.byKey(const ValueKey<String>('kds.next')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('OLD')),
        matching: find.byKey(const ValueKey<String>('kds.next')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a narrow board gets a collapsible strip, not a side panel',
      (WidgetTester tester) async {
    await pump(
      tester,
      size: const Size(800, 1100),
      tickets: <KitchenTicket>[_ticket('A', 5)],
    );
    expect(find.byKey(const ValueKey<String>('kds.pull.panel')), findsNothing);
    expect(
        find.byKey(const ValueKey<String>('kds.pull.strip')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('kds.pull.empty')), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('kds.pull.strip')));
    await tester.pump();
    expect(
      find.byKey(
        ValueKey<String>('kds.pull.${MawzoonCatalog.herbGrilledBreast.id}'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('low stock shows from the availability feed; none, no strip',
      (WidgetTester tester) async {
    final ValueNotifier<MenuAvailability> stock =
        ValueNotifier<MenuAvailability>(MenuAvailability.everything);
    addTearDown(stock.dispose);
    await pump(
      tester,
      size: const Size(1280, 800),
      tickets: <KitchenTicket>[_ticket('A', 5)],
      stock: stock,
    );
    expect(find.byKey(const ValueKey<String>('kds.lowstock')), findsNothing);
    stock.value = MenuAvailability(<String, StockStatus>{
      MawzoonCatalog.grilledSalmon.id: const RunningLow(portionsRemaining: 6),
    });
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('kds.lowstock')), findsOneWidget);
    expect(find.textContaining('6 أطباق'), findsOneWidget);
  });

  testWidgets('K4: thin history says so instead of numbers',
      (WidgetTester tester) async {
    await pump(
      tester,
      size: const Size(1280, 800),
      tickets: const <KitchenTicket>[],
      prep: _Prep(const PrepThin(2)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('kds.prep')));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('kds.prep.thin')), findsOneWidget);
    expect(find.text('لا يوجد سجل كافٍ بعد'), findsOneWidget);
  });

  testWidgets('K4: a forecast lists average against stock',
      (WidgetTester tester) async {
    await pump(
      tester,
      size: const Size(1280, 800),
      tickets: const <KitchenTicket>[],
      prep: _Prep(
        const PrepReady(<PrepItem>[
          PrepItem(
            nameAr: 'سلمون',
            nameEn: 'Salmon',
            unit: 'gram',
            average: 4200,
            stock: 3000,
          ),
        ]),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('kds.prep')));
    await tester.pump();
    expect(find.text('سلمون'), findsOneWidget);
    expect(find.text('~4200g  /  3000g'), findsOneWidget);
  });

  testWidgets('K4: no answer from the server, no card',
      (WidgetTester tester) async {
    await pump(
      tester,
      size: const Size(1280, 800),
      tickets: const <KitchenTicket>[],
      prep: _Prep(null),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('kds.prep')), findsNothing);
  });
}

final class _Prep implements PrepSource {
  _Prep(this.answer);
  final PrepForecast? answer;

  @override
  Future<PrepForecast?> forecast() async => answer;
}

/// Disposes the board with the screen, which stops its clock timer.
class _Host extends StatefulWidget {
  const _Host({required this.board, required this.child});

  final KitchenBoardController board;
  final Widget child;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  void dispose() {
    widget.board.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
