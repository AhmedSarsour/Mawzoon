import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/localization/localized_text.dart';
import 'core/menu/recipe_book.dart';
import 'features/account/domain/account_deletion.dart';
import 'features/account/domain/analytics_consent.dart';
import 'features/account/presentation/account_scope.dart';
import 'features/cart_checkout/domain/order_placement.dart';
import 'features/cart_checkout/presentation/order_gateway_scope.dart';
import 'ui_primitives/menu/menu_scope.dart';
import 'features/manager_suite/application/manager_suite_controller.dart';
import 'features/offers/application/offers_controller.dart';
import 'features/offers/domain/offers.dart';
import 'features/offers/presentation/offers_scope.dart';
import 'features/manager_suite/domain/inventory_ledger.dart';
import 'features/mindful_satiety/application/reflection_controller.dart';
import 'features/mindful_satiety/data/reflection_notifier.dart';
import 'features/mindful_satiety/data/reflection_store.dart';
import 'features/mindful_satiety/presentation/reflection_surfaces.dart';
import 'core/config/launch_switches.dart';
import 'features/order_home/presentation/order_home_screen.dart';
import 'features/premium_home/domain/event_log.dart';
import 'features/premium_home/domain/guest_habits.dart';
import 'features/premium_home/presentation/premium_entry.dart';
import 'services/local_ready_notifier.dart';
import 'services/sensor_plate_tilt.dart';
import 'services/server_menu_availability.dart';
import 'services/shared_preferences_consent_store.dart';
import 'services/shared_preferences_habit_store.dart';
import 'services/shared_preferences_phone_memory.dart';
import 'services/supabase_account.dart';
import 'services/supabase_event_sink.dart';
import 'services/supabase_offers.dart';
import 'services/supabase_order_gateway.dart';
import 'services/supabase_order_history.dart';
import 'services/supabase_order_tracker.dart';
import 'services/supabase_service.dart';
import 'ui_primitives/theme/theme.dart';
import 'ui_primitives/theme/theme_mode_scope.dart';

/// Entry point.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseService.initialize();
  // Read before the first event can fire, so a guest who turned analytics off
  // never leaks an app_open on the next launch.
  final AnalyticsConsent analytics = AnalyticsConsent(
    store: SharedPreferencesConsentStore(),
  );
  await analytics.load();
  // Real orders and real stock, even if Supabase failed to start: the gateway
  // then answers "couldn't connect", never a pretend confirmation.
  runApp(
    MawzoonApp(
      orders: SupabaseOrderGateway(),
      availability: ServerMenuAvailability(),
      offers: SupabaseOffers(),
      phoneVerifier: SupabasePhoneVerifier(),
      verifiedPhone: () => SupabaseService.client.auth.currentUser?.phone,
      accountDeleter: SupabaseAccountDeleter(
        // The remembered delivery phone is this account's data too.
        wipeDevice: () async => (await SharedPreferences.getInstance())
            .remove(SharedPreferencesPhoneMemory.key),
      ),
      analytics: analytics,
    ),
  );
}

/// The Mawzoon application shell.
///
/// Themes are built once per language rather than per build: a fresh
/// [ThemeData] compares unequal to the last one, and `AnimatedTheme` would
/// then lerp every colour in the tree on every rebuild.
class MawzoonApp extends StatefulWidget {
  /// Creates the app. With no [orders] and [availability] — tests and
  /// previews — it runs on a local demo store and confirms orders locally.
  const MawzoonApp({
    super.key,
    this.orders,
    this.availability,
    this.habits,
    this.offers,
    this.phoneVerifier,
    this.verifiedPhone,
    this.accountDeleter,
    this.analytics,
  });

  /// Deletes the guest's account. Null (tests, previews): no delete row.
  final AccountDeleter? accountDeleter;

  /// The "Help improve Mawzoon" switch. Null: events always send.
  final AnalyticsConsent? analytics;

  /// Plans, coupons and early access. Null (tests, previews): no offers show
  /// and every order is at full price.
  final OffersGateway? offers;

  /// Proves a guest's phone for coupons and plans.
  final PhoneVerifier? phoneVerifier;

  /// The account's proven phone, read when the guest needs to show it.
  final String? Function()? verifiedPhone;

  /// Where orders go.
  final OrderGateway? orders;

  /// What this phone remembers about its guest. Null: the device store.
  final HabitStore? habits;

  /// What the menu can sell, from the server. The app owns and disposes it.
  final ServerMenuAvailability? availability;

  @override
  State<MawzoonApp> createState() => _MawzoonAppState();
}

class _MawzoonAppState extends State<MawzoonApp> {
  AppLanguage _language = AppLanguage.arabic;

  /// Follows the phone until the guest picks one with the header toggle.
  ThemeMode _themeMode = ThemeMode.system;
  late ThemeData _light = AppTheme.light(language: _language);
  late ThemeData _dark = AppTheme.dark(language: _language);

  /// Demo only: a local back office, for tests and previews with no server.
  ManagerSuiteController? _demoMenu;

  final SharedPreferencesPhoneMemory _phones = SharedPreferencesPhoneMemory();

  /// Reads and cancels this guest's own orders. Built with the gateway only.
  late final SupabaseOrderTracker _tracker = SupabaseOrderTracker();

  /// The guest's last orders, for the account sheet.
  late final SupabaseOrderHistory _history = SupabaseOrderHistory();

  /// "Your plate is ready", once the guest says yes on the receipt.
  late final LocalReadyNotifier _ready = LocalReadyNotifier();

  /// Server offers, when there is a server. The app owns and disposes it.
  OffersController? _offers;

  /// Live builds only (with a server): funnel events and plate parallax.
  EventLog? _events;
  SensorPlateTilt? _lean;

  /// Refreshes the menu when the guest comes back to the app, so a dish that
  /// sold out while the phone was in a pocket isn't offered.
  AppLifecycleListener? _lifecycle;

  /// The post-meal loop. Everything it keeps stays on this phone.
  late final ReflectionController _reflections = ReflectionController(
    store: SharedPreferencesReflectionStore(),
    notifier: LocalReflectionNotifier(),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_reflections.start());
    final ServerMenuAvailability? availability = widget.availability;
    if (availability == null) {
      _demoMenu = ManagerSuiteController(
        ledger: InventoryLedger.stockedFor(60),
      );
    } else {
      availability.start();
      final AnalyticsConsent? consent = widget.analytics;
      _events = BufferedEventLog(
        sink: supabaseEventSink(allowed: consent == null ? null : () => consent.enabled),
        allowed: consent == null ? null : () => consent.enabled,
      );
      _lean = SensorPlateTilt()..start();
      _lifecycle = AppLifecycleListener(
        onResume: () {
          unawaited(availability.refresh());
          unawaited(_offers?.load());
        },
      );
    }
    final OffersGateway? offers = widget.offers;
    if (offers != null) {
      _offers = OffersController(gateway: offers);
      unawaited(_offers!.load());
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _offers?.dispose();
    _events?.dispose();
    _lean?.dispose();
    widget.availability?.dispose();
    _demoMenu?.dispose();
    _reflections.dispose();
    super.dispose();
  }

  /// Switches the app language and rebuilds both themes for the new script.
  void setLanguage(AppLanguage language) {
    if (_language == language) return;
    setState(() {
      _language = language;
      _light = AppTheme.light(language: language);
      _dark = AppTheme.dark(language: language);
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Mawzoon',
        debugShowCheckedModeBanner: false,
        theme: _light,
        darkTheme: _dark,
        themeMode: _themeMode,
        // The scopes wrap the navigator, not the home screen, so routes pushed
        // above home (the checkout sheet) see the same menu and order gateway.
        builder: (BuildContext context, Widget? app) => ThemeModeScope(
          mode: _themeMode,
          onChanged: (ThemeMode m) => setState(() => _themeMode = m),
          child: ListenableBuilder(
            listenable: Listenable.merge(<Listenable?>[
              widget.availability ?? _demoMenu!,
              _offers,
            ]),
            // One scope above the whole app rather than a lookup per screen.
            // Every screen showing a menu figure reads the same snapshot in
            // the same frame, so two parts of one screen can never disagree
            // about what a dish weighs or whether it can be ordered.
            builder: (BuildContext context, Widget? child) => MenuScope(
              book: _demoMenu?.book ?? RecipeBook.published,
              // Dishes still held back for this guest read as "opens soon".
              availability: (widget.availability?.value ??
                      _demoMenu!.availability)
                  .withUnreleased(_offers?.lockedItems ?? const <String>{}),
              child: ReflectionScope(
                controller: _reflections,
                child: _withAccount(_withOffers(_withOrders(child!))),
              ),
            ),
            child: app,
          ),
        ),
        locale: Locale(_language.code),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        home: LaunchSwitches.premiumHome
            ? PremiumEntry(
                store: widget.habits ?? SharedPreferencesHabitStore(),
                events: _events,
                online: widget.availability?.reachable,
                lean: _lean,
              )
            : const OrderHomeScreen(),
      );

  /// The delete row and analytics switch. Only this entrypoint builds one: the
  /// kiosk and counter share the account sheet's code but have no account.
  Widget _withAccount(Widget child) {
    if (widget.accountDeleter == null && widget.analytics == null) return child;
    return AccountScope(
      deleter: widget.accountDeleter,
      analytics: widget.analytics,
      child: child,
    );
  }

  Widget _withOffers(Widget child) {
    final OffersController? offers = _offers;
    if (offers == null) return child;
    return OffersScope(
      controller: offers,
      verifier: widget.phoneVerifier,
      verifiedPhone: widget.verifiedPhone,
      online: widget.availability?.reachable,
      child: child,
    );
  }

  Widget _withOrders(Widget child) {
    final OrderGateway? orders = widget.orders;
    if (orders == null) return child;
    return OrderGatewayScope(
      gateway: orders,
      onMenuStale: () => unawaited(widget.availability?.refresh()),
      phoneMemory: _phones,
      tracker: _tracker,
      history: _history,
      readyNotifier: _ready,
      child: child,
    );
  }
}
