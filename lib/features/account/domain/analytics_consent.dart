import 'package:flutter/foundation.dart';

/// Where the "Help improve Mawzoon" choice lives on this phone.
abstract interface class ConsentStore {
  /// The saved choice, or null if the guest never made one.
  Future<bool?> read();

  /// Saves the choice.
  Future<void> write(bool enabled);
}

/// The "Help improve Mawzoon" switch. On by default (plan Module 16, decided
/// with the owner); the choice is read once at launch and checked again at the
/// moment events are sent, so turning it off also stops what is already queued.
class AnalyticsConsent extends ChangeNotifier {
  /// Creates the switch, on until [load] finds otherwise.
  AnalyticsConsent({required ConsentStore store}) : _store = store;

  final ConsentStore _store;
  bool _enabled = true;

  /// Whether usage events may be sent right now.
  bool get enabled => _enabled;

  /// Reads the saved choice. Call it before the first event can fire.
  Future<void> load() async {
    try {
      _enabled = await _store.read() ?? true;
    } catch (error) {
      debugPrint('analytics choice not read: $error');
    }
    notifyListeners();
  }

  /// Turns events on or off. Takes effect at once, even if saving fails.
  Future<void> set(bool enabled) async {
    if (_enabled == enabled) return;
    _enabled = enabled;
    notifyListeners();
    try {
      await _store.write(enabled);
    } catch (error) {
      debugPrint('analytics choice not saved: $error');
    }
  }
}
