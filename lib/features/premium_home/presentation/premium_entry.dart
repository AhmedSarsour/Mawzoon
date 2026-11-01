import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/nutrition/portion_scale.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/event_log.dart';
import '../domain/guest_habits.dart';
import 'premium_home_screen.dart';
import 'welcome_screen.dart';

/// Welcome on first launch, home after — decided by what this phone
/// remembers. A blank canvas while habits load (a few ms), never a flash of
/// the wrong screen.
class PremiumEntry extends StatefulWidget {
  /// Creates the entry.
  const PremiumEntry({
    required this.store,
    this.events,
    this.online,
    this.lean,
    super.key,
  });

  /// Where funnel events go.
  final EventLog? events;

  /// Whether the server answered lately.
  final ValueListenable<bool>? online;

  /// The plate's parallax.
  final ValueListenable<Offset>? lean;

  /// Where habits live.
  final HabitStore store;

  @override
  State<PremiumEntry> createState() => _PremiumEntryState();
}

class _PremiumEntryState extends State<PremiumEntry> {
  GuestHabits? _habits;

  @override
  void initState() {
    super.initState();
    unawaited(
      widget.store.load().then((GuestHabits h) {
        if (mounted) setState(() => _habits = h);
      }),
    );
  }

  void _welcome(PortionScale portion) {
    MawzoonHaptics.medium();
    final GuestHabits next = (_habits ?? GuestHabits.fresh).welcome(portion);
    unawaited(widget.store.save(next));
    setState(() => _habits = next);
  }

  @override
  Widget build(BuildContext context) {
    final GuestHabits? habits = _habits;
    final Widget child = habits == null
        ? ColoredBox(color: context.colors.canvas)
        : habits.welcomed
            ? PremiumHomeScreen(
                store: widget.store,
                habits: habits,
                events: widget.events,
                online: widget.online,
                lean: widget.lean,
              )
            : WelcomeScreen(onChoose: _welcome);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      child: KeyedSubtree(
        key: ValueKey<String>(
          habits == null ? 'loading' : (habits.welcomed ? 'home' : 'welcome'),
        ),
        child: child,
      ),
    );
  }
}
