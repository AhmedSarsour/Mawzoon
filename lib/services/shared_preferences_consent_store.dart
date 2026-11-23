import 'package:shared_preferences/shared_preferences.dart';

import '../features/account/domain/analytics_consent.dart';

/// The analytics choice, kept on this device under one key.
final class SharedPreferencesConsentStore implements ConsentStore {
  /// Creates the store; preferences are resolved lazily.
  SharedPreferencesConsentStore({
    Future<SharedPreferences> Function()? preferences,
  }) : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  /// The storage key.
  static const String key = 'mawzoon.analytics_enabled.v1';

  @override
  Future<bool?> read() async => (await _preferences()).getBool(key);

  @override
  Future<void> write(bool enabled) async =>
      (await _preferences()).setBool(key, enabled);
}
