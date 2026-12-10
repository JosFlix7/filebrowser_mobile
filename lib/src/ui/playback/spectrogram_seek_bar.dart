import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../playback/playback_rules.dart';
import '../../playback/spectrum_capture.dart';

/// Width of one spectrogram column. Newer columns sit on the right.
const spectrumColumnWidth = 6.0;

/// Left edge of column [index] when the newest column is flush with the right.
double spectrumColumnLeft({
  required int index,
  required int count,
  required double viewWidth,
  double columnWidth = spectrumColumnWidth,
}) {
  final start = viewWidth - count * columnWidth;
  return start + index * columnWidth;
}

/// Seek control drawn as frequency columns that scroll right to left.
///
/// Without spectrum data this is an ordinary slider so playback still works.
class SpectrogramSeekBar extends StatefulWidget {
  const SpectrogramSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.sessionId,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final int? sessionId;

  @override
  State<SpectrogramSeekBar> createState() => _SpectrogramSeekBarState();
}

class _SpectrogramSeekBarState extends State<SpectrogramSeekBar> {
  final SpectrumCapture _capture = SpectrumCapture();
  StreamSubscription<List<double>>? _frames;
  Timer? _giveUp;
  final List<List<double>> _columns = [];
  var _fallback = false;
  int? _attached;

  @override
  void initState() {
    super.initState();
    unawaited(_attach(widget.sessionId));
  }

  @override
  void didUpdateWidget(covariant SpectrogramSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) {
      unawaited(_attach(widget.sessionId));
    }
  }

  Future<void> _attach(int? sessionId) async {
    await _frames?.cancel();
    _frames = null;
    _giveUp?.cancel();
    if (sessionId == null) {
      if (mounted) {
        setState(() {
          _fallback = true;
          _attached = null;
        });
      }
      return;
    }
    if (_attached == sessionId && !_fallback) return;
    final ok = await _capture.start(sessionId);
    if (!mounted) return;
    if (!ok) {
      setState(() => _fallback = true);
      return;
    }
    setState(() {
      _fallback = false;
      _attached = sessionId;
      _columns.clear();
    });
    _frames = _capture.frames().listen(
      (bands) {
        if (!mounted || bands.isEmpty) return;
        _giveUp?.cancel();
        setState(() {
          _columns.add(bands);
          if (_columns.length > 80) _columns.removeAt(0);
        });
      },
      onError: (_) {
        if (mounted) setState(() => _fallback = true);
      },
    );
    _giveUp = Timer(const Duration(seconds: 2), () {
      if (!mounted || _columns.isNotEmpty) return;
      setState(() => _fallback = true);
    });
  }

  @override
  void dispose() {
    _giveUp?.cancel();
    unawaited(_frames?.cancel());
    unawaited(_capture.stop());
    super.dispose();
  }

  double get _fraction {
    final total = widget.duration.inMicroseconds;
    if (total <= 0) return 0;
    return (widget.position.inMicroseconds / total).clamp(0.0, 1.0);
  }

  void _seekAt(double dx, double width) {
    final total = widget.duration.inMicroseconds;
    if (total <= 0 || width <= 0) return;
    final fraction = (dx / width).clamp(0.0, 1.0);
    widget.onSeek(Duration(microseconds: (total * fraction).round()));
  }

  @override
  Widget build(BuildContext context) {
    if (_fallback || widget.sessionId == null) {
      return Slider(
        value: _fraction,
        onChanged: (value) {
          final total = widget.duration.inMicroseconds;
          if (total <= 0) return;
          widget.onSeek(Duration(microseconds: (total * value).round()));
        },
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _seekAt(details.localPosition.dx, constraints.maxWidth),
          onHorizontalDragUpdate: (details) =>
              _seekAt(details.localPosition.dx, constraints.maxWidth),
          child: CustomPaint(
            painter: _SpectrumPainter(
              columns: _columns,
              fraction: _fraction,
              color: Theme.of(context).colorScheme.primary,
              playhead: Theme.of(context).colorScheme.onSurface,
            ),
            size: Size(constraints.maxWidth, 56),
          ),
        );
      },
    );
  }
}

class _SpectrumPainter extends CustomPainter {
  _SpectrumPainter({
    required this.columns,
    required this.fraction,
    required this.color,
    required this.playhead,
  });

  final List<List<double>> columns;
  final double fraction;
  final Color color;
  final Color playhead;

  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = color.withValues(alpha: 0.12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4)),
      background,
    );
    if (columns.isNotEmpty) {
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      final paint = Paint()..color = color;
      for (var i = 0; i < columns.length; i++) {
        final bands = columns[i];
        if (bands.isEmpty) continue;
        var peak = 1.0;
        for (final band in bands) {
          peak = math.max(peak, band);
        }
        final left = spectrumColumnLeft(
          index: i,
          count: columns.length,
          viewWidth: size.width,
        );
        final bandHeight = size.height / bands.length;
        for (var b = 0; b < bands.length; b++) {
          final magnitude = (bands[b] / peak).clamp(0.0, 1.0);
          final height = math.max(1.0, magnitude * bandHeight);
          final top = size.height - (b + 1) * bandHeight + (bandHeight - height);
          canvas.drawRect(
            Rect.fromLTWH(
              left + 1,
              top,
              math.max(1, spectrumColumnWidth - 2),
              height,
            ),
            paint,
          );
        }
      }
      canvas.restore();
    }
    final head = Paint()
      ..color = playhead
      ..strokeWidth = 2;
    final x = fraction * size.width;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), head);
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter oldDelegate) {
    return oldDelegate.columns != columns ||
        oldDelegate.fraction != fraction ||
        oldDelegate.color != color;
  }
}

class PlaybackTimeRow extends StatelessWidget {
  const PlaybackTimeRow({
    super.key,
    required this.position,
    required this.duration,
    required this.quality,
  });

  final Duration position;
  final Duration duration;
  final String quality;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Text(formatPlaybackClock(position), style: style),
          Expanded(
            child: Text(
              quality,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          Text(formatPlaybackClock(duration), style: style),
        ],
      ),
    );
  }
}
