import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../../ui_primitives/menu/menu_scope.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../curated_menu/data/signature_plate_catalog.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../../premium_home/domain/guest_habits.dart';
import '../../premium_home/presentation/premium_home_screen.dart';
import '../../premium_home/presentation/real_plate.dart';
import '../domain/kiosk_session.dart';

/// The in-store kiosk: an attract loop, then the normal home for one customer.
///
/// Any idle stretch, or "done" on the receipt, starts clean for the next
/// person: routes popped, new anonymous session, nothing kept. An unpaid order
/// stays with the cashier and expires on the server as usual.
class KioskShell extends StatefulWidget {
  /// Creates the shell.
  const KioskShell({
    required this.session,
    required this.navigatorKey,
    required this.controller,
    this.idleAfter = const Duration(seconds: 60),
    this.cycleEvery = const Duration(seconds: 5),
    this.clock = DateTime.now,
    super.key,
  });

  /// Gives each customer their own identity.
  final KioskSession session;

  /// The app's navigator, to clear whatever the last customer left open.
  final GlobalKey<NavigatorState> navigatorKey;

  /// Lets the app shell report touches and "done".
  final KioskController controller;

  /// No touch for this long: back to the attract loop.
  final Duration idleAfter;

  /// How long each plate stays on the attract loop.
  final Duration cycleEvery;

  /// Now (injectable for tests).
  final DateTime Function() clock;

  @override
  State<KioskShell> createState() => _KioskShellState();
}

/// How the app shell talks to the running [KioskShell].
final class KioskController {
  VoidCallback? _touched;
  VoidCallback? _finished;

  /// Someone touched the screen.
  void touched() => _touched?.call();

  /// The customer pressed "done".
  void finished() => _finished?.call();
}

class _KioskShellState extends State<KioskShell> {
  bool _attracting = true;
  bool _resetting = false;
  int _customer = 0;
  Timer? _idle;

  @override
  void initState() {
    super.initState();
    widget.controller
      .._touched = _touch
      .._finished = () => unawaited(_reset());
    unawaited(widget.session.reset());
  }

  @override
  void dispose() {
    _idle?.cancel();
    widget.controller
      .._touched = null
      .._finished = null;
    super.dispose();
  }

  void _touch() {
    if (_attracting) return;
    _idle?.cancel();
    _idle = Timer(widget.idleAfter, () => unawaited(_reset()));
  }

  void _start() {
    setState(() {
      _attracting = false;
      _customer++;
    });
    _touch();
  }

  Future<void> _reset() async {
    if (_resetting) return;
    _resetting = true;
    _idle?.cancel();
    widget.navigatorKey.currentState?.popUntil((Route<void> r) => r.isFirst);
    if (mounted) setState(() => _attracting = true);
    await widget.session.reset();
    _resetting = false;
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: _attracting
            ? _Attract(onStart: _start, every: widget.cycleEvery)
            : PremiumHomeScreen(
                // A new key per customer: nothing carries over.
                key: ValueKey<int>(_customer),
                store: MemoryHabitStore(
                  GuestHabits.fresh.welcome(PortionScale.standardBalance),
                ),
                habits: GuestHabits.fresh.welcome(PortionScale.standardBalance),
                clock: widget.clock,
                // A shared device: one plate per customer.
                multiPlate: false,
              ),
      );
}

/// Plates turning over on the stage, and one instruction.
class _Attract extends StatefulWidget {
  const _Attract({required this.onStart, required this.every});

  final VoidCallback onStart;
  final Duration every;

  @override
  State<_Attract> createState() => _AttractState();
}

class _AttractState extends State<_Attract> {
  int _index = 0;
  Timer? _cycle;

  @override
  void initState() {
    super.initState();
    _cycle = Timer.periodic(widget.every, (_) {
      if (mounted) setState(() => _index++);
    });
  }

  @override
  void dispose() {
    _cycle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final List<SignaturePlate> orderable = <SignaturePlate>[
      for (final SignaturePlate p in SignaturePlateCatalog.all)
        if (isOrderable(
          p.selectionAt(PortionScale.standardBalance),
          MenuScope.of(context).availability,
        ))
          p,
    ];
    // Only plates with all three photos advertise themselves, while any do.
    final List<SignaturePlate> photographed = <SignaturePlate>[
      for (final SignaturePlate p in orderable)
        if (p.protein.imageAsset != null &&
            p.carb.imageAsset != null &&
            p.fiber.imageAsset != null)
          p,
    ];
    final List<SignaturePlate> plates =
        photographed.isNotEmpty ? photographed : orderable;
    final SignaturePlate? plate =
        plates.isEmpty ? null : plates[_index % plates.length];
    return Semantics(
      button: true,
      label: ar ? 'المس للطلب' : 'Touch to order',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onStart,
        child: Scaffold(
          backgroundColor: context.colors.canvas,
          body: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.2),
                radius: 0.9,
                colors: <Color>[
                  context.colors.ember.withValues(alpha: 0.22),
                  context.colors.canvas.withValues(alpha: 0),
                ],
              ),
            ),
            child: SafeArea(
              child: Padding(
                padding: EdgeInsetsDirectional.all(context.space.section),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    MawzoonText(
                      ar ? 'موزون' : 'Mawzoon',
                      style: context.type.wordmark,
                      textAlign: TextAlign.center,
                    ),
                    Expanded(
                      child: plate == null
                          ? const SizedBox.shrink()
                          : LayoutBuilder(
                              builder: (
                                BuildContext context,
                                BoxConstraints c,
                              ) =>
                                  Center(
                                child: RealPlate(
                                  selection: plate.selectionAt(
                                    PortionScale.standardBalance,
                                  ),
                                  width: (c.maxHeight / RealPlate.aspect)
                                      .clamp(0, c.maxWidth)
                                      .toDouble(),
                                ),
                              ),
                            ),
                    ),
                    if (plate != null)
                      MawzoonText(
                        plate.name.resolve(language),
                        style: context.type.display,
                        textAlign: TextAlign.center,
                      ),
                    SizedBox(height: context.space.base),
                    MawzoonText(
                      plate == null
                          ? (ar
                              ? 'القائمة تتجدّد — جرّب بعد قليل'
                              : 'The menu is restocking — try again soon')
                          : (ar ? 'المس للطلب' : 'Touch to order'),
                      style: context.type.sectionTitle,
                      color: context.colors.inkSoft,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
