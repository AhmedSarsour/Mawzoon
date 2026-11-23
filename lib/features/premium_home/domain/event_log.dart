import 'dart:async';

/// The only events the app records. Mirrors the check on `public.app_events`.
enum AppEvent {
  /// The app came to the home screen.
  appOpen('app_open'),

  /// A plate was shown as the hero.
  plateViewed('plate_viewed'),

  /// The guest picked another chef plate.
  plateSwitched('plate_switched'),

  /// The guest opened the swap sheet.
  customizeOpened('customize_opened'),

  /// The guest tapped the order button.
  orderTapped('order_tapped'),

  /// The order went through.
  orderPlaced('order_placed');

  const AppEvent(this.wire);

  /// The name on the server.
  final String wire;
}

/// Records what guests do, to see where lazy guests drop off. Never personal:
/// callers pass only a plate id and a portion, never a phone, name or note.
abstract interface class EventLog {
  /// Records [event]. Never throws, never blocks an order.
  void add(AppEvent event, [Map<String, String> props = const {}]);

  /// Sends what's waiting (the app is going to the background).
  Future<void> flush();

  /// Stops any pending send.
  void dispose();
}

/// Sends a batch; true when the server took it.
typedef EventSink = Future<bool> Function(List<Map<String, Object>> rows);

/// Batches events: sends at [batch] events or [wait] after the first. A failed
/// send keeps them for the next try; past [cap] the oldest are dropped, because
/// offline analytics must not grow forever.
///
/// [allowed] is the guest's "Help improve Mawzoon" switch. It is asked when an
/// event is added AND when a batch is about to go, so turning it off also drops
/// what was already waiting. Null: always on (tests, previews).
final class BufferedEventLog implements EventLog {
  /// Creates the log.
  BufferedEventLog({
    required EventSink sink,
    this.batch = 20,
    this.cap = 100,
    this.wait = const Duration(seconds: 30),
    bool Function()? allowed,
  })  : _sink = sink,
        _allowed = allowed ?? _always;

  static bool _always() => true;

  final EventSink _sink;
  final bool Function() _allowed;

  /// Events that trigger an immediate send.
  final int batch;

  /// Most events held while offline.
  final int cap;

  /// Longest an event waits.
  final Duration wait;

  final List<Map<String, Object>> _queue = <Map<String, Object>>[];
  Timer? _timer;
  bool _sending = false;

  /// Events waiting to be sent.
  int get pending => _queue.length;

  @override
  void add(AppEvent event, [Map<String, String> props = const {}]) {
    if (!_allowed()) return;
    _queue.add(<String, Object>{'event': event.wire, 'props': props});
    if (_queue.length > cap) _queue.removeRange(0, _queue.length - cap);
    if (_queue.length >= batch) {
      unawaited(flush());
    } else {
      _timer ??= Timer(wait, () => unawaited(flush()));
    }
  }

  @override
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (!_allowed()) {
      // Switched off while events waited: they are dropped, never sent.
      _queue.clear();
      return;
    }
    if (_sending || _queue.isEmpty) return;
    _sending = true;
    final List<Map<String, Object>> rows = List<Map<String, Object>>.of(_queue);
    bool sent = false;
    try {
      sent = await _sink(rows);
    } catch (_) {
      sent = false;
    }
    _sending = false;
    // Events added during the send stay queued. Only what went out is removed.
    if (sent) _queue.removeRange(0, rows.length.clamp(0, _queue.length));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
