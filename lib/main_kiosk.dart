import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/localization/localized_text.dart';
import 'core/menu/stock_status.dart';
import 'features/cart_checkout/domain/order_placement.dart';
import 'features/cart_checkout/presentation/order_gateway_scope.dart';
import 'features/kiosk/domain/kiosk_session.dart';
import 'features/kiosk/presentation/kiosk_shell.dart';
import 'features/order_tracking/domain/tracked_order.dart';
import 'services/server_menu_availability.dart';
import 'services/supabase_kiosk_session.dart';
import 'services/supabase_order_gateway.dart';
import 'services/supabase_order_tracker.dart';
import 'services/supabase_service.dart';
import 'ui_primitives/menu/menu_scope.dart';
import 'ui_primitives/theme/theme.dart';

/// Entry point for an in-store ordering tablet:
///
/// ```sh
/// flutter run -t lib/main_kiosk.dart
/// ```
///
/// An app can't lock a tablet by itself. Turn on iPadOS Guided Access (or
/// Android screen pinning) so a customer can't leave it.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[
      DeviceOrientation.portraitUp,
    ]),
  );
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
  await SupabaseService.initialize();
  runApp(
    MawzoonKioskApp(
      session: SupabaseKioskSession(),
      orders: SupabaseOrderGateway(),
      tracker: SupabaseOrderTracker(),
      availability: ServerMenuAvailability(),
    ),
  );
}

/// The kiosk shell. Dark, Arabic, larger text, no theme toggle.
class MawzoonKioskApp extends StatefulWidget {
  /// Creates the app.
  const MawzoonKioskApp({
    required this.session,
    required this.orders,
    required this.tracker,
    required this.availability,
    this.idleAfter = const Duration(seconds: 60),
    super.key,
  });

  /// One identity per customer.
  final KioskSession session;

  /// Where orders go.
  final OrderGateway orders;

  /// Reads and cancels this customer's order.
  final OrderTracker tracker;

  /// What the menu can sell. The app owns and disposes it.
  final ServerMenuAvailability availability;

  /// No touch for this long: back to the attract loop.
  final Duration idleAfter;

  /// Text scale for reading at arm's length. Higher = bigger.
  static const double textScale = 1.2;

  @override
  State<MawzoonKioskApp> createState() => _MawzoonKioskAppState();
}

class _MawzoonKioskAppState extends State<MawzoonKioskApp> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final KioskController _kiosk = KioskController();
  late final ThemeData _theme = AppTheme.dark();

  @override
  void initState() {
    super.initState();
    widget.availability.start();
  }

  @override
  void dispose() {
    widget.availability.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Mawzoon Kiosk',
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigator,
        theme: _theme,
        locale: Locale(AppLanguage.arabic.code),
        supportedLocales: mawzoonSupportedLocales,
        localizationsDelegates: mawzoonLocalizationsDelegates,
        // Above the navigator, so sheets and the receipt see the same scopes
        // and every touch anywhere counts as "someone is still here".
        builder: (BuildContext context, Widget? app) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _kiosk.touched(),
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(MawzoonKioskApp.textScale),
            ),
            child: ValueListenableBuilder<MenuAvailability>(
              valueListenable: widget.availability,
              builder: (BuildContext context, MenuAvailability menu, _) =>
                  MenuScope(
                availability: menu,
                child: OrderGatewayScope(
                  gateway: widget.orders,
                  tracker: widget.tracker,
                  onOrderFinished: _kiosk.finished,
                  onMenuStale: () => unawaited(widget.availability.refresh()),
                  child: app!,
                ),
              ),
            ),
          ),
        ),
        home: KioskShell(
          session: widget.session,
          navigatorKey: _navigator,
          controller: _kiosk,
          idleAfter: widget.idleAfter,
        ),
      );
}
