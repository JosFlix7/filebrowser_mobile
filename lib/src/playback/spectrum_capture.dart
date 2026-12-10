import 'package:flutter/services.dart';

/// Android [Visualizer] frames for the player session.
///
/// A failure here must not block playback. Callers fall back to a seek bar.
class SpectrumCapture {
  static const _method = MethodChannel('filebrowser_mobile/spectrum');
  static const _events = EventChannel('filebrowser_mobile/spectrum_events');

  Future<bool> start(int sessionId) async {
    try {
      final ok = await _method.invokeMethod<bool>('start', {
        'sessionId': sessionId,
      });
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  Stream<List<double>> frames() {
    return _events.receiveBroadcastStream().map(_bands);
  }

  Future<void> stop() async {
    try {
      await _method.invokeMethod<void>('stop');
    } catch (_) {}
  }
}

List<double> _bands(Object? event) {
  if (event is! List) return const [];
  final bands = <double>[];
  for (final Object? value in event) {
    if (value is num) bands.add(value.toDouble());
  }
  return bands;
}
