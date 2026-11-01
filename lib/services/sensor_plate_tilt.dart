import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../features/premium_home/domain/plate_tilt.dart';

/// The plate's lean from the device's motion. Listens only while the app is in
/// front; no sensor (simulator, some tablets) simply means a level plate.
final class SensorPlateTilt extends ValueNotifier<Offset> {
  /// Creates the source. Nothing runs until [start].
  SensorPlateTilt() : super(Offset.zero);

  final TiltFilter _filter = TiltFilter();
  StreamSubscription<AccelerometerEvent>? _sub;
  AppLifecycleListener? _lifecycle;

  /// Starts listening, and pauses with the app.
  void start() {
    _lifecycle ??= AppLifecycleListener(onResume: _listen, onHide: _pause);
    _listen();
  }

  void _listen() {
    _sub ??= accelerometerEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).listen(
      (AccelerometerEvent e) => value = _filter.add(e.x, e.y),
      onError: (Object error) => debugPrint('tilt unavailable: $error'),
      cancelOnError: true,
    );
  }

  void _pause() {
    unawaited(_sub?.cancel());
    _sub = null;
  }

  @override
  void dispose() {
    _pause();
    _lifecycle?.dispose();
    super.dispose();
  }
}
