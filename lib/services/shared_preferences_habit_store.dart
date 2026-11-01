import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/premium_home/domain/guest_habits.dart';

/// Guest habits on this phone. Storage failures read as a fresh guest and
/// writes are best-effort: losing "your usual" must never block an order.
final class SharedPreferencesHabitStore implements HabitStore {
  /// Creates the store; preferences are resolved lazily.
  SharedPreferencesHabitStore({
    Future<SharedPreferences> Function()? preferences,
  }) : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  /// The storage key.
  static const String key = 'mawzoon.guest_habits.v1';

  @override
  Future<GuestHabits> load() async {
    try {
      return GuestHabits.decode((await _preferences()).getString(key));
    } catch (error) {
      debugPrint('habits load failed: $error');
      return GuestHabits.fresh;
    }
  }

  @override
  Future<void> save(GuestHabits habits) async {
    try {
      await (await _preferences()).setString(key, habits.encode());
    } catch (error) {
      debugPrint('habits save failed: $error');
    }
  }
}
