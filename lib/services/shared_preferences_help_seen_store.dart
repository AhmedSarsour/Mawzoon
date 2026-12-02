import 'package:shared_preferences/shared_preferences.dart';

import '../features/manager_suite/domain/help_seen_store.dart';
import '../features/manager_suite/domain/office_help.dart';

/// The back office's "help seen" flags, one bool per page on this device.
final class SharedPreferencesHelpSeenStore implements HelpSeenStore {
  /// Creates the store.
  SharedPreferencesHelpSeenStore({
    Future<SharedPreferences> Function()? preferences,
  }) : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  /// The storage key for [page].
  static String keyFor(OfficeHelpPage page) => 'office.help.seen.${page.name}';

  @override
  Future<bool> seen(OfficeHelpPage page) async {
    try {
      return (await _preferences()).getBool(keyFor(page)) ?? false;
    } on Object {
      // Can't read: stay quiet rather than pulse on every visit.
      return true;
    }
  }

  @override
  Future<void> markSeen(OfficeHelpPage page) async {
    try {
      await (await _preferences()).setBool(keyFor(page), true);
    } on Object {
      // Best effort: worst case it pulses once more next visit.
    }
  }
}
