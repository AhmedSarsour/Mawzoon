import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/feedback/haptic_cue.dart';
import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/menu/stock_status.dart';
import '../../../core/nutrition/nutritional_summary.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/menu/menu_scope.dart';
import '../../../ui_primitives/motion/motion.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/mawzoon_brand.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../../ui_primitives/theme/theme_mode_scope.dart';
import '../../cart_checkout/domain/delivery_address.dart';
import '../../cart_checkout/domain/order_draft.dart';
import '../../cart_checkout/presentation/order_gateway_scope.dart';
import '../../curated_menu/data/signature_plate_catalog.dart';
import '../../curated_menu/domain/signature_match.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../../mindful_satiety/application/reflection_controller.dart';
import '../../mindful_satiety/domain/reflection_journal.dart';
import '../../mindful_satiety/presentation/reflection_sheet.dart';
import '../../mindful_satiety/presentation/reflection_surfaces.dart';
import '../../offers/presentation/deals_entry.dart';
import '../../offers/presentation/deals_screen.dart';
import '../../offers/presentation/early_access.dart';
import '../../offers/presentation/offers_home_chips.dart';
import '../../offers/presentation/offers_scope.dart';
import '../../order_home/application/order_flow.dart';
import '../../order_tracking/domain/tracked_order.dart';
import '../../plate_builder/domain/plate_selection.dart';
import '../../order_tracking/domain/ready_notice.dart';
import '../domain/event_log.dart';
import '../domain/guest_habits.dart';
import 'real_plate.dart';
import 'swap_sheet.dart';

/// Home: open → a delicious plate is already chosen → one tap.
///
/// No empty plate, no zeros, no disabled button. The hero is the guest's
/// usual (or the house plate), the rail swaps it, "عدّل المكوّنات" opens the
/// builder as a sheet, and the one button orders it.
class PremiumHomeScreen extends StatefulWidget {
  /// Creates the home.
  const PremiumHomeScreen({
    required this.store,
    required this.habits,
    this.clock = DateTime.now,
    this.events,
    this.online,
    this.lean,
    this.multiPlate = true,
    super.key,
  });

  /// Whether the guest may order several plates at once. The shared kiosk sells
  /// one plate per customer and turns this off.
  final bool multiPlate;

  /// Where funnel events go. Null: nothing is recorded.
  final EventLog? events;

  /// Whether the server answered lately. Null: assumed online.
  final ValueListenable<bool>? online;

  /// The plate's parallax. Null: a level plate.
  final ValueListenable<Offset>? lean;

  /// Where habits are saved.
  final HabitStore store;

  /// Habits as loaded at launch.
  final GuestHabits habits;

  /// Now (injectable for tests).
  final DateTime Function() clock;

  @override
  State<PremiumHomeScreen> createState() => _PremiumHomeScreenState();
}

class _PremiumHomeScreenState extends State<PremiumHomeScreen>
    with OrderFlow<PremiumHomeScreen> {
  late GuestHabits _habits = widget.habits;

  /// The plate on show. Null until the menu says what can be ordered.
  PlateSelection? _selection;

  /// The hero is the guest's own last plate, untouched.
  bool _usual = false;

  @override
  bool get allowAddPlate => widget.multiPlate;

  /// The guest's open order, for the chip and the button.
  TrackedOrder? _open;

  bool _reflectionOpen = false;

  /// Back from the background: the order and the greeting may be stale.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      setState(() {});
      unawaited(_refreshOpen());
    },
    onHide: () => unawaited(widget.events?.flush()),
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _precacheMenu();
      widget.events?.add(AppEvent.appOpen);
      _logPlate(AppEvent.plateViewed);
      await resumeOpenOrder();
      await _refreshOpen();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Decodes every chef plate's photos now, so the first swap has no blank
  /// frame. Same decode width as [RealPlate], so these are its cache entries.
  void _precacheMenu() {
    final int width = RealPlate.decodeWidth(context);
    final Set<String> assets = <String>{
      for (final SignaturePlate p in SignaturePlateCatalog.all)
        for (final String? a in <String?>[
          p.protein.imageAsset,
          p.carb.imageAsset,
          p.fiber.imageAsset,
        ])
          if (a != null) a,
    };
    for (final String asset in assets) {
      unawaited(
        precacheImage(
          ResizeImage(AssetImage(asset), width: width),
          context,
          onError: (Object error, StackTrace? _) =>
              debugPrint('precache failed: $error'),
        ),
      );
    }
  }

  /// Only the plate id and portion: never anything about the guest.
  void _logPlate(AppEvent event) {
    final PlateSelection? s = _selection;
    if (s == null) return;
    widget.events?.add(event, <String, String>{
      'plate': signaturePlateFor(s)?.id ?? 'custom',
      'portion': s.scale.name,
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureOrderable(MenuScope.of(context).availability);
  }

  /// Picks the hero on first build, and moves off a plate that just sold
  /// out — never otherwise (the menu loading late must not swap the plate).
  void _ensureOrderable(MenuAvailability availability) {
    final PlateSelection? current = _selection;
    final SignaturePlate? chef =
        current == null ? null : signaturePlateFor(current);
    final bool held = chef != null &&
        (OffersScope.maybeOf(context)?.controller.lockedItems ??
                const <String>{})
            .contains(chef.id);
    if (current != null && !held && isOrderable(current, availability)) return;
    final HeroChoice? hero = heroFor(
      habits: _habits,
      availability: availability,
      plates: _visiblePlates(),
    );
    _selection = hero?.selection;
    _usual = hero?.usual ?? false;
  }

  /// Chef plates not held back by an early-access drop (a plate drop is
  /// matched by its id; a component drop is already closed in [availability]).
  List<SignaturePlate> _visiblePlates() {
    final Set<String> locked =
        OffersScope.maybeOf(context)?.controller.lockedItems ??
            const <String>{};
    return locked.isEmpty
        ? SignaturePlateCatalog.all
        : <SignaturePlate>[
            for (final SignaturePlate p in SignaturePlateCatalog.all)
              if (!locked.contains(p.id)) p,
          ];
  }

  /// The guest chose to order an early-access dish: put it on the hero.
  void _orderDrop(DropDish dish) {
    final SignaturePlate? plate = dish.plate;
    final PlateSelection? current = _selection;
    if (plate == null || current == null) {
      unawaited(_customize());
      return;
    }
    _show(plate.selectionAt(current.scale));
  }

  Future<void> _refreshOpen() async {
    final OrderTracker? tracker = OrderGatewayScope.maybeOf(context)?.tracker;
    if (tracker == null) return;
    final TrackedOrder? open = await tracker.openOrder();
    if (mounted) setState(() => _open = open);
  }

  void _show(PlateSelection next, {bool usual = false}) {
    if (next == _selection) return;
    MawzoonHaptics.light();
    setState(() {
      _selection = next;
      _usual = usual;
    });
  }

  void _setPortion(PortionScale scale) {
    final PlateSelection? s = _selection;
    if (s == null || s.scale == scale) return;
    MawzoonHaptics.selection();
    _habits = _habits.withPortion(scale);
    unawaited(widget.store.save(_habits));
    setState(() => _selection = s.copyWith(scale: scale));
  }

  Future<void> _order() async {
    final TrackedOrder? open = _open;
    if (open != null && open.stage == OrderStage.awaitingPayment) {
      await showOrder(open.id, initial: open);
      await _refreshOpen();
      return;
    }
    final PlateSelection? s = _selection;
    if (s == null) return;
    _logPlate(AppEvent.orderTapped);
    final OrderDraft? placed = await checkout(s);
    if (placed == null || !mounted) return;
    _logPlate(AppEvent.orderPlaced);
    for (final PlateSelection plate in placed.plates) {
      _habits = _habits.recordOrder(plate, widget.clock());
    }
    unawaited(widget.store.save(_habits));
    setState(() => _usual = true);
    // The receipt is on top now; when the guest comes back, the chip is fresh.
    unawaited(Future<void>.delayed(const Duration(seconds: 1), _refreshOpen));
  }

  /// The account sheet; an "order again" that was then placed counts like any
  /// other order for the habits and the open-order chip.
  Future<void> _account() async {
    final OrderDraft? placed = await openAccount();
    if (placed == null || !mounted) return;
    for (final PlateSelection plate in placed.plates) {
      _habits = _habits.recordOrder(plate, widget.clock());
    }
    unawaited(widget.store.save(_habits));
    unawaited(Future<void>.delayed(const Duration(seconds: 1), _refreshOpen));
  }

  /// Why the deals screen closed. Home is already where "order with it" lands;
  /// Duo/Family open the checkout, whose "add a plate" row names the saving.
  void _onDealsExit(DealsExit exit) {
    switch (exit.kind) {
      case DealsExitKind.orderNow:
        break;
      case DealsExitKind.bundle:
        unawaited(_order());
      case DealsExitKind.orderDrop:
        final DropDish? drop = exit.drop;
        if (drop != null) _orderDrop(drop);
    }
  }

  Future<void> _customize() async {
    final PlateSelection? s = _selection;
    if (s == null) return;
    widget.events?.add(AppEvent.customizeOpened);
    await showSwapSheet(
      context,
      selection: s,
      onChanged: (PlateSelection next) => _show(next),
    );
  }

  Future<void> _openReflection(ReflectionController reflections) async {
    final PendingReflection? pending = reflections.askable;
    reflections.consumeSheetRequest();
    if (pending == null || _reflectionOpen) return;
    _reflectionOpen = true;
    await showReflectionSheet(
      context,
      pending: pending,
      onAnswered: reflections.answer,
      onSkipped: reflections.skip,
    );
    _reflectionOpen = false;
  }

  @override
  Widget build(BuildContext context) {
    final MenuAvailability availability = MenuScope.of(context).availability;
    final ReflectionController? reflections = ReflectionScope.maybeOf(context);
    if (reflections != null && reflections.sheetRequested) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openReflection(reflections));
      });
    }
    final PlateSelection? selection = _selection;
    final bool ar = context.appLanguage == AppLanguage.arabic;
    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: Stack(
        children: <Widget>[
          const Positioned.fill(child: _Stage()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _TopBar(
                  greeting: greetingAt(widget.clock()),
                  online: widget.online,
                  deals: DealsAccountActions(
                    onDealsExit: _onDealsExit,
                    onAccount: _account,
                  ),
                ),
                if (_open != null)
                  _OpenOrderChip(
                    order: _open!,
                    onTap: () async {
                      await showOrder(_open!.id, initial: _open);
                      await _refreshOpen();
                    },
                  ),
                OffersHomeChips(onOrderDrop: _orderDrop),
                if (reflections?.askable != null)
                  Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: context.space.screenGutter,
                      vertical: context.space.tight,
                    ),
                    child: ReflectionCard(
                      onOpen: () => _openReflection(reflections!),
                    ),
                  ),
                if (selection == null)
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsetsDirectional.all(
                          context.space.section,
                        ),
                        child: MawzoonText(
                          ar
                              ? 'القائمة تتجدّد — جرّب بعد قليل'
                              : 'The menu is restocking — try again soon',
                          style: context.type.sectionTitle,
                          color: context.colors.inkSoft,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  )
                else ...<Widget>[
                  Expanded(
                    child: _Hero(
                      selection: selection,
                      usual: _usual,
                      lean: widget.lean,
                    ),
                  ),
                  _Details(
                    selection: selection,
                    usual: _usual,
                    times: _habits.timesThisMonth(selection, widget.clock()),
                    onPortion: _setPortion,
                  ),
                  SizedBox(height: context.space.base),
                  _ChefRail(
                    selection: selection,
                    availability: availability,
                    plates: _visiblePlates(),
                    onPick: (SignaturePlate p) {
                      _show(p.selectionAt(selection.scale));
                      _logPlate(AppEvent.plateSwitched);
                    },
                  ),
                  if (heldPlates > 0) _CartLine(plates: heldPlates),
                  _OrderBar(
                    selection: selection,
                    usual: _usual,
                    awaitingPayment: _open?.stage == OrderStage.awaitingPayment,
                    onOrder: _order,
                    onCustomize: _customize,
                  ),
                  WelcomeMicroLine(
                    onTap: () => openDeals(context, onExit: _onDealsExit),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The warm light behind the plate: ember at low alpha over the canvas, so
/// the plate is the only lit thing on screen (figure-ground).
class _Stage extends StatelessWidget {
  const _Stage();

  /// Strength of the light. Lower = calmer; dark theme reads it stronger.
  static const double darkGlow = 0.20;

  /// The same light on linen.
  static const double lightGlow = 0.10;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -0.35),
          radius: 0.95,
          colors: <Color>[
            context.colors.ember.withValues(alpha: dark ? darkGlow : lightGlow),
            context.colors.structureElevated.withValues(alpha: 0.5),
            context.colors.canvas.withValues(alpha: 0),
          ],
          stops: const <double>[0, 0.42, 0.78],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.greeting, required this.deals, this.online});

  /// The deals pill and the account button; empty where there's no server.
  final Widget deals;

  final LocalizedText greeting;
  final ValueListenable<bool>? online;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final ThemeModeScope? theme = ThemeModeScope.maybeOf(context);
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.screenGutter,
        context.space.snug,
        context.space.tight,
        0,
      ),
      child: Row(
        children: <Widget>[
          MawzoonText(ar ? 'موزون' : 'Mawzoon', style: context.type.wordmark),
          SizedBox(width: context.space.snug),
          Expanded(
            child: MawzoonText(
              greeting.resolve(context.appLanguage),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          ),
          if (online != null)
            ValueListenableBuilder<bool>(
              valueListenable: online!,
              builder: (BuildContext context, bool up, _) => up
                  ? const SizedBox.shrink()
                  : Container(
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: context.space.snug,
                        vertical: context.space.micro,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: context.space.pillRadius,
                        border: Border.all(color: context.colors.hairline),
                      ),
                      child: MawzoonText(
                        ar ? 'بلا اتصال' : 'Offline',
                        style: context.type.caption,
                        color: context.colors.inkSoft,
                      ),
                    ),
            ),
          deals,
          if (theme != null)
            IconButton(
              onPressed: () {
                MawzoonHaptics.light();
                theme.onChanged(dark ? ThemeMode.light : ThemeMode.dark);
              },
              tooltip: dark
                  ? (ar ? 'الوضع الفاتح' : 'Light mode')
                  : (ar ? 'الوضع الداكن' : 'Dark mode'),
              icon: Icon(
                dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 22,
                color: context.colors.inkSoft,
              ),
            ),
        ],
      ),
    );
  }
}

class _OpenOrderChip extends StatelessWidget {
  const _OpenOrderChip({required this.order, required this.onTap});

  final TrackedOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String state = switch (order.stage) {
      OrderStage.awaitingPayment =>
        ar ? 'بانتظار الدفع' : 'waiting for payment',
      OrderStage.paid => ar ? 'وصل المطبخ' : 'with the kitchen',
      OrderStage.making => ar ? 'نحضّره الآن' : 'being made',
      OrderStage.ready => ar ? 'جاهز للاستلام' : 'ready for pickup',
      _ => '',
    };
    final String label = ar
        ? 'طلبك ${order.code} · $state'
        : 'Your order ${order.code} · $state';
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.screenGutter,
        context.space.tight,
        context.space.screenGutter,
        0,
      ),
      child: TactileFeedbackWell(
        onPressed: onTap,
        semanticLabel: label,
        child: Container(
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.base,
          ),
          decoration: BoxDecoration(
            color: context.colors.structure.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(context.space.radiusSurface),
            border: Border.all(color: context.colors.hairline),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: order.stage == OrderStage.awaitingPayment
                      ? context.colors.ember
                      : context.colors.olive,
                ),
              ),
              SizedBox(width: context.space.snug),
              Expanded(
                child: MawzoonText(
                  label,
                  style: context.type.capsuleLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(
                Icons.chevron_left_rounded,
                color: context.colors.inkSoft,
                textDirection: Directionality.of(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.selection, required this.usual, this.lean});

  final PlateSelection selection;
  final bool usual;
  final ValueListenable<Offset>? lean;

  /// The plate shrinking and fading into the receipt's check mark.
  Widget _flight(
    double width,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext to,
  ) =>
      FadeTransition(
        opacity: ReverseAnimation(
          CurvedAnimation(
            parent: direction == HeroFlightDirection.push
                ? animation
                : ReverseAnimation(animation),
            curve: const Interval(0.5, 1),
          ),
        ),
        child: FittedBox(
          child: RealPlate(selection: selection, width: width, animate: false),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final SignaturePlate? signature = signaturePlateFor(selection);
    final LocalizedText? badge = usual
        ? const LocalizedText(ar: 'طلبك المعتاد', en: 'Your usual')
        : signature?.badge;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double width = (c.maxHeight / RealPlate.aspect)
            .clamp(0, c.maxWidth - context.space.screenGutter)
            .toDouble();
        return Stack(
          alignment: Alignment.center,
          children: <Widget>[
            Semantics(
              label: [
                (signature?.name.resolve(context.appLanguage) ??
                    (ar ? 'طبقك' : 'Your plate')),
                componentsLine(selection, context.appLanguage),
              ].join('، '),
              child: Hero(
                tag: orderHeroTag,
                flightShuttleBuilder: (
                  BuildContext flight,
                  Animation<double> animation,
                  HeroFlightDirection direction,
                  BuildContext from,
                  BuildContext to,
                ) =>
                    _flight(width, animation, direction, to),
                child: RealPlate(
                  selection: selection,
                  width: width,
                  lean: lean,
                ),
              ),
            ),
            if (badge != null)
              PositionedDirectional(
                top: context.space.tight,
                start: context.space.screenGutter,
                child: Container(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: context.space.snug,
                    vertical: context.space.micro,
                  ),
                  decoration: BoxDecoration(
                    color: usual ? null : MawzoonBrand.warmMaize,
                    borderRadius: context.space.pillRadius,
                    border: usual
                        ? Border.all(
                            color: context.colors.ink.withValues(alpha: 0.4),
                          )
                        : null,
                  ),
                  child: MawzoonText(
                    badge.resolve(context.appLanguage),
                    style: context.type.tagLabel,
                    color: usual
                        ? context.colors.ink
                        : MawzoonBrand.smokedObsidian,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({
    required this.selection,
    required this.usual,
    required this.times,
    required this.onPortion,
  });

  final PlateSelection selection;
  final bool usual;
  final int times;
  final ValueChanged<PortionScale> onPortion;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final SignaturePlate? signature = signaturePlateFor(selection);
    final NutritionalSummary summary = selection.summary;
    final int kcal = summary.displayKilocalories;
    final int protein = summary.displayProteinGrams;
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: context.space.screenGutter,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MawzoonText(
            signature?.name.resolve(language) ?? (ar ? 'طبقك' : 'Your plate'),
            style: context.type.display,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          MawzoonText(
            componentsLine(selection, language),
            style: context.type.body,
            color: context.colors.inkSoft,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (usual && times >= 2)
            MawzoonText(
              ar
                  ? 'طلبته ${arabicTimes(times)} هذا الشهر'
                  : 'You ordered it $times times this month',
              style: context.type.caption,
              color: context.colors.ink,
            ),
          SizedBox(height: context.space.snug),
          Row(
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: context.space.tight,
                  runSpacing: context.space.tight,
                  children: <Widget>[
                    _FactChip(
                      figure: '$kcal',
                      unit: ar ? 'سعرة' : 'kcal',
                      onTap: () => showNutritionSheet(context, summary),
                    ),
                    _FactChip(
                      figure: '$protein',
                      unit: ar ? 'غ بروتين' : 'g protein',
                      onTap: () => showNutritionSheet(context, summary),
                    ),
                  ],
                ),
              ),
              SizedBox(width: context.space.tight),
              _PortionSwitch(scale: selection.scale, onChanged: onPortion),
            ],
          ),
        ],
      ),
    );
  }
}

class _FactChip extends StatelessWidget {
  const _FactChip({
    required this.figure,
    required this.unit,
    required this.onTap,
  });

  final String figure;
  final String unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onTap,
        semanticLabel: '$figure $unit',
        child: Container(
          height: context.space.thumbTarget - 4,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.snug,
          ),
          decoration: BoxDecoration(
            borderRadius: context.space.pillRadius,
            border: Border.all(color: context.colors.hairline),
          ),
          child: Center(
            widthFactor: 1,
            child: Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(
                    text: figure,
                    style: context.type.macroFigure.copyWith(fontSize: 15),
                  ),
                  TextSpan(text: ' $unit', style: context.type.caption),
                ],
              ),
              style: TextStyle(color: context.colors.ink),
            ),
          ),
        ),
      );
}

class _PortionSwitch extends StatelessWidget {
  const _PortionSwitch({required this.scale, required this.onChanged});

  final PortionScale scale;
  final ValueChanged<PortionScale> onChanged;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    Widget cell(PortionScale value, String label) {
      final bool on = value == scale;
      return TactileFeedbackWell(
        onPressed: () => onChanged(value),
        semanticLabel: label,
        selected: on,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: BoxConstraints(minHeight: context.space.thumbTarget - 8),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.snug,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? context.colors.ink : null,
            borderRadius: context.space.pillRadius,
          ),
          child: MawzoonText(
            label,
            style: context.type.capsuleLabel,
            color: on ? context.colors.canvas : context.colors.inkSoft,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.track,
        borderRadius: context.space.pillRadius,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          cell(PortionScale.standardBalance, ar ? 'عادي' : 'Regular'),
          cell(PortionScale.athleticLoad, ar ? 'رياضي' : 'Athletic'),
        ],
      ),
    );
  }
}

class _ChefRail extends StatefulWidget {
  const _ChefRail({
    required this.selection,
    required this.availability,
    required this.plates,
    required this.onPick,
  });

  final PlateSelection selection;
  final MenuAvailability availability;
  final List<SignaturePlate> plates;
  final ValueChanged<SignaturePlate> onPick;

  /// Thumbnail diameter.
  static const double thumb = 64;

  @override
  State<_ChefRail> createState() => _ChefRailState();
}

class _ChefRailState extends State<_ChefRail> {
  /// Marks the selected thumbnail so the rail can bring it into view.
  final GlobalKey _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(jump: true));
  }

  @override
  void didUpdateWidget(_ChefRail old) {
    super.didUpdateWidget(old);
    if (old.selection != widget.selection) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(jump: false));
    }
  }

  /// A selected plate off the end of the rail (a returning guest's usual) is
  /// scrolled into view: the ring must be seen to mean anything.
  void _reveal({required bool jump}) {
    final BuildContext? item = _selectedKey.currentContext;
    if (item == null || !mounted) return;
    Scrollable.ensureVisible(
      item,
      alignment: 0.5,
      duration: jump || MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final SignaturePlate? current = signaturePlateFor(widget.selection);
    final List<SignaturePlate> plates = widget.plates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.screenGutter,
          ),
          child: MawzoonText(
            ar ? 'أطباق الشيف' : "Chef's plates",
            style: context.type.eyebrow,
            color: context.colors.inkSoft,
          ),
        ),
        SizedBox(height: context.space.tight),
        SizedBox(
          height: _ChefRail.thumb + 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: context.space.screenGutter,
            ),
            itemCount: plates.length,
            separatorBuilder: (_, __) => SizedBox(width: context.space.snug),
            itemBuilder: (BuildContext context, int i) {
              final SignaturePlate plate = plates[i];
              final bool on = plate == current;
              final bool orderable = isOrderable(
                plate.selectionAt(widget.selection.scale),
                widget.availability,
              );
              final String name = plate.name.resolve(language);
              // The protein leads; a plate whose protein has no photo yet
              // shows its first component that does.
              final String? asset = plate.protein.imageAsset ??
                  plate.carb.imageAsset ??
                  plate.fiber.imageAsset;
              return TactileFeedbackWell(
                onPressed: orderable ? () => widget.onPick(plate) : null,
                enabled: orderable,
                selected: on,
                semanticLabel: orderable
                    ? name
                    : '$name، ${ar ? 'نفد اليوم' : 'sold out today'}',
                child: SizedBox(
                  key: on ? _selectedKey : null,
                  width: _ChefRail.thumb + 12,
                  child: Column(
                    children: <Widget>[
                      Opacity(
                        opacity: orderable ? 1 : 0.4,
                        child: Container(
                          width: _ChefRail.thumb,
                          height: _ChefRail.thumb,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const RadialGradient(
                              center: Alignment(-0.2, -0.3),
                              colors: <Color>[
                                Colors.white,
                                MawzoonBrand.softSteamedStone,
                              ],
                            ),
                            border: on
                                ? Border.all(
                                    color: MawzoonBrand.warmMaize,
                                    width: 3,
                                  )
                                : null,
                            boxShadow: const <BoxShadow>[
                              BoxShadow(
                                color: Color(0x40000000),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: asset == null
                              ? null
                              : Image(
                                  image: ResizeImage(
                                    AssetImage(asset),
                                    width: (_ChefRail.thumb *
                                            MediaQuery.devicePixelRatioOf(
                                              context,
                                            ))
                                        .round(),
                                  ),
                                  errorBuilder: (_, __, ___) =>
                                      const SizedBox.shrink(),
                                ),
                        ),
                      ),
                      SizedBox(height: context.space.micro),
                      MawzoonText(
                        orderable ? name : (ar ? 'نفد اليوم' : 'Sold out'),
                        style: context.type.caption,
                        color: on ? context.colors.ink : context.colors.inkSoft,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// "In your order: 2 plates · pick the next": the cue that the next tap on the
/// button adds the plate on show to what was already chosen.
class _CartLine extends StatelessWidget {
  const _CartLine({required this.plates});

  final int plates;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: context.space.screenGutter,
        end: context.space.screenGutter,
      ),
      child: MawzoonText(
        key: const ValueKey<String>('home.cart'),
        ar
            ? 'في طلبك ${arabicPlates(plates)} · اختر الطبق التالي'
            : 'In your order: ${plates == 1 ? '1 plate' : '$plates plates'} · pick the next one',
        style: context.type.caption,
        color: context.colors.inkSoft,
      ),
    );
  }
}

class _OrderBar extends StatelessWidget {
  const _OrderBar({
    required this.selection,
    required this.usual,
    required this.awaitingPayment,
    required this.onOrder,
    required this.onCustomize,
  });

  final PlateSelection selection;
  final bool usual;
  final bool awaitingPayment;
  final VoidCallback onOrder;
  final VoidCallback onCustomize;

  /// The order button's height.
  static const double height = 60;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final String price = PriceBreakdown.forPlate(
      selection: selection,
      mode: defaultFulfilment,
    ).total.format(language);
    final String label = awaitingPayment
        ? (ar ? 'طلبك بانتظار الدفع' : 'Your order is waiting for payment')
        : usual
            ? (ar ? 'اطلبه مجددًا' : 'Order it again')
            : (ar ? 'اطلب الآن' : 'Order now');
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.screenGutter,
        context.space.snug,
        context.space.screenGutter,
        context.space.tight,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TactileFeedbackWell(
            onPressed: onOrder,
            semanticLabel: awaitingPayment ? label : '$label، $price',
            pressCue: HapticCue.none,
            child: Container(
              height: height,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.olive,
                borderRadius: context.space.pillRadius,
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: context.colors.olive.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.base,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    MawzoonText(
                      label,
                      style: context.type.buttonLabel.copyWith(fontSize: 18),
                      color: context.colors.onOlive,
                    ),
                    if (!awaitingPayment) ...<Widget>[
                      MawzoonText(
                        '  ·  ',
                        style: context.type.buttonLabel,
                        color: context.colors.onOlive,
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: MawzoonText(
                          price,
                          style:
                              context.type.macroFigure.copyWith(fontSize: 18),
                          color: context.colors.onOlive,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Center(
            child: TactileFeedbackWell(
              onPressed: onCustomize,
              semanticLabel: ar ? 'عدّل المكوّنات' : 'Change ingredients',
              child: Container(
                constraints: BoxConstraints(
                  minHeight: context.space.thumbTarget,
                ),
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: context.space.base,
                ),
                alignment: Alignment.center,
                child: MawzoonText(
                  ar ? 'عدّل المكوّنات' : 'Change ingredients',
                  style: context.type.buttonLabel,
                  color: context.colors.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The plate's full numbers, one tap behind the chips.
Future<void> showNutritionSheet(
  BuildContext context,
  NutritionalSummary summary,
) {
  final bool ar = context.appLanguage == AppLanguage.arabic;
  String grams(double g) => g.round().toString();
  final List<(String, String)> rows = <(String, String)>[
    (ar ? 'السعرات' : 'Calories', '${summary.displayKilocalories}'),
    (
      ar ? 'البروتين' : 'Protein',
      '${grams(summary.totalMacros.proteinGrams)} ${ar ? 'غ' : 'g'}'
    ),
    (
      ar ? 'الكربوهيدرات' : 'Carbs',
      '${grams(summary.totalMacros.carbohydrateGrams)} ${ar ? 'غ' : 'g'}'
    ),
    (
      ar ? 'الدهون' : 'Fat',
      '${grams(summary.totalMacros.fatGrams)} ${ar ? 'غ' : 'g'}'
    ),
  ];
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.colors.structure,
    showDragHandle: true,
    builder: (BuildContext context) => SafeArea(
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          context.space.section,
          0,
          context.space.section,
          context.space.section,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final (String label, String value) in rows)
              Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  vertical: context.space.tight,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: MawzoonText(label, style: context.type.body),
                    ),
                    MawzoonText(
                      value,
                      style: context.type.macroFigure.copyWith(fontSize: 18),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
