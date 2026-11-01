import 'dart:convert';

import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../../core/menu/stock_status.dart';
import '../../../core/nutrition/portion_scale.dart';
import '../../curated_menu/domain/signature_match.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../../plate_builder/domain/plate_selection.dart';

/// One plate this guest placed, by component id (ids survive app updates;
/// objects don't).
final class PastOrder {
  /// Creates a record.
  const PastOrder({
    required this.proteinId,
    required this.carbId,
    required this.fiberId,
    required this.scale,
    required this.at,
  });

  /// The plate as ids.
  final String proteinId;

  /// The plate as ids.
  final String carbId;

  /// The plate as ids.
  final String fiberId;

  /// Standard or athletic.
  final PortionScale scale;

  /// When it was placed.
  final DateTime at;

  /// The plate, or null if a component no longer exists in this build.
  PlateSelection? get selection {
    final IngredientOption? p = MawzoonCatalog.optionById(proteinId);
    final IngredientOption? c = MawzoonCatalog.optionById(carbId);
    final IngredientOption? f = MawzoonCatalog.optionById(fiberId);
    if (p is! ProteinOption || c is! CarbOption || f is! FiberOption) {
      return null;
    }
    return PlateSelection(protein: p, carb: c, fiber: f, scale: scale);
  }

  /// Same three components (portion ignored).
  bool sameDish(PlateSelection s) =>
      s.protein?.id == proteinId &&
      s.carb?.id == carbId &&
      s.fiber?.id == fiberId;
}

/// What this phone remembers about its guest. Nothing personal: no phone, no
/// name, no notes — only plates and a portion preference.
final class GuestHabits {
  /// Creates the habits.
  const GuestHabits({
    this.welcomed = false,
    this.portion = PortionScale.standardBalance,
    this.recent = const <PastOrder>[],
  });

  /// A brand-new guest.
  static const GuestHabits fresh = GuestHabits();

  /// How many past plates are kept (enough for "this month" counts).
  static const int keep = 30;

  /// Has answered the first-launch question.
  final bool welcomed;

  /// The portion the guest usually wants.
  final PortionScale portion;

  /// Placed plates, newest first.
  final List<PastOrder> recent;

  /// This guest after answering the first-launch question.
  GuestHabits welcome(PortionScale portion) =>
      GuestHabits(welcomed: true, portion: portion, recent: recent);

  /// With a different usual portion.
  GuestHabits withPortion(PortionScale portion) =>
      GuestHabits(welcomed: welcomed, portion: portion, recent: recent);

  /// With [selection] placed at [at]. Incomplete selections are ignored.
  GuestHabits recordOrder(PlateSelection selection, DateTime at) {
    if (!selection.isComplete) return this;
    final PastOrder order = PastOrder(
      proteinId: selection.protein!.id,
      carbId: selection.carb!.id,
      fiberId: selection.fiber!.id,
      scale: selection.scale,
      at: at,
    );
    return GuestHabits(
      welcomed: welcomed,
      portion: portion,
      recent: <PastOrder>[order, ...recent].take(keep).toList(),
    );
  }

  /// How often the guest placed [selection]'s dish in [now]'s calendar month.
  int timesThisMonth(PlateSelection selection, DateTime now) => recent
      .where(
        (PastOrder o) =>
            o.sameDish(selection) &&
            o.at.year == now.year &&
            o.at.month == now.month,
      )
      .length;

  /// JSON for storage.
  String encode() => jsonEncode(<String, Object>{
        'v': 1,
        'welcomed': welcomed,
        'portion': portion.name,
        'recent': <Map<String, Object>>[
          for (final PastOrder o in recent)
            <String, Object>{
              'p': o.proteinId,
              'c': o.carbId,
              'f': o.fiberId,
              's': o.scale.name,
              'at': o.at.toUtc().toIso8601String(),
            },
        ],
      });

  /// Reads [raw]; anything unreadable is a fresh guest, never a crash.
  static GuestHabits decode(String? raw) {
    if (raw == null) return fresh;
    try {
      final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
      PortionScale scaleOf(Object? name) => PortionScale.values.firstWhere(
            (PortionScale s) => s.name == name,
            orElse: () => PortionScale.standardBalance,
          );
      final List<PastOrder> recent = <PastOrder>[];
      for (final Object? e in (m['recent'] as List<dynamic>? ?? <dynamic>[])) {
        if (e is! Map) continue;
        final DateTime? at = DateTime.tryParse('${e['at']}');
        if (at == null || e['p'] is! String) continue;
        recent.add(
          PastOrder(
            proteinId: e['p'] as String,
            carbId: '${e['c']}',
            fiberId: '${e['f']}',
            scale: scaleOf(e['s']),
            at: at,
          ),
        );
      }
      return GuestHabits(
        welcomed: m['welcomed'] == true,
        portion: scaleOf(m['portion']),
        recent: recent,
      );
    } catch (_) {
      return fresh;
    }
  }
}

/// Where habits live between launches.
abstract interface class HabitStore {
  /// The stored habits (fresh if none).
  Future<GuestHabits> load();

  /// Replaces the stored habits.
  Future<void> save(GuestHabits habits);
}

/// Habits kept in memory: tests and previews.
final class MemoryHabitStore implements HabitStore {
  /// Creates the store.
  MemoryHabitStore([this.habits = GuestHabits.fresh]);

  /// What it holds.
  GuestHabits habits;

  @override
  Future<GuestHabits> load() async => habits;

  @override
  Future<void> save(GuestHabits habits) async => this.habits = habits;
}

/// Whether every component of [selection] can be ordered now.
bool isOrderable(PlateSelection selection, MenuAvailability availability) =>
    selection.isComplete &&
    availability.canOrder(selection.protein!.id) &&
    availability.canOrder(selection.carb!.id) &&
    availability.canOrder(selection.fiber!.id);

/// The plate home opens on.
final class HeroChoice {
  /// Creates the choice.
  const HeroChoice(this.selection, {this.usual = false});

  /// The plate.
  final PlateSelection selection;

  /// It's the guest's own last plate ("طلبك المعتاد").
  final bool usual;

  /// The chef plate it equals, if any.
  SignaturePlate? get signature => signaturePlateFor(selection);
}

/// Home never opens on an empty plate: the guest's last plate if it can be
/// ordered, else the first orderable chef plate (the house plate leads the
/// catalogue) at the usual portion. Null only when nothing can be ordered.
/// O(plates) — six today.
HeroChoice? heroFor({
  required GuestHabits habits,
  required MenuAvailability availability,
  required List<SignaturePlate> plates,
}) {
  final PlateSelection? last =
      habits.recent.isEmpty ? null : habits.recent.first.selection;
  if (last != null && isOrderable(last, availability)) {
    return HeroChoice(last, usual: true);
  }
  for (final SignaturePlate plate in plates) {
    final PlateSelection s = plate.selectionAt(habits.portion);
    if (isOrderable(s, availability)) return HeroChoice(s);
  }
  return null;
}

/// "Good morning" until noon, "good evening" after.
LocalizedText greetingAt(DateTime now) => now.hour >= 4 && now.hour < 12
    ? const LocalizedText(ar: 'صباح الخير', en: 'Good morning')
    : const LocalizedText(ar: 'مساء الخير', en: 'Good evening');
