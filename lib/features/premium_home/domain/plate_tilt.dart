import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Turns raw accelerometer readings into a small plate lean.
///
/// Two low-pass filters (exponential moving averages, O(1) per sample): a fast
/// one removes hand jitter, a slow one tracks how the phone is being held, and
/// the lean is their difference. So any resting grip reads as "level", and the
/// plate drifts back to centre when the hand stops moving.
final class TiltFilter {
  /// The largest lean, in radians (about 3 degrees).
  static const double maxLean = 0.052;

  /// Fast filter weight per sample. Higher = twitchier.
  static const double fast = 0.15;

  /// Slow filter weight per sample. Higher = recentres sooner.
  static const double slow = 0.01;

  /// m/s² of change that reaches [maxLean]. Lower = more sensitive.
  static const double fullScale = 3;

  double? _fastX, _fastY, _slowX, _slowY;

  /// The lean for a new reading ([Offset.dx] rotates around Y, dy around X).
  Offset add(double x, double y) {
    _fastX = _fastX == null ? x : _fastX! + (x - _fastX!) * fast;
    _fastY = _fastY == null ? y : _fastY! + (y - _fastY!) * fast;
    _slowX = _slowX == null ? x : _slowX! + (x - _slowX!) * slow;
    _slowY = _slowY == null ? y : _slowY! + (y - _slowY!) * slow;
    double lean(double d) =>
        math.max(-1.0, math.min(1.0, d / fullScale)) * maxLean;
    return Offset(lean(_fastX! - _slowX!), lean(_fastY! - _slowY!));
  }
}
