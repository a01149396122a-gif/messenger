import 'dart:async';

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';


/// موجة صوتية حقيقية لرسالة صوتية.
///
/// البيانات بتتستخرج من الملف نفسه مرة واحدة (مش رسمة تزيين)، وبتتخزن
/// في الذاكرة للمحادثة، والتقدم بيتحسب من موضع التشغيل الفعلي.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.path,
    required this.position,
    required this.total,
    required this.onSeek,
    this.width = 120,
    this.height = 26,
  });

  /// مسار الملف المحلي (من الكاش).
  final String path;
  final Duration position;
  final Duration total;
  final ValueChanged<Duration> onSeek;
  final double width;
  final double height;

  /// ذاكرة صغيرة للموجات: نفس الملف ما يتستخرجش كل مرة.
  static final Map<String, List<double>> _cache = <String, List<double>>{};

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform> {
  List<double>? _samples;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(VoiceWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    final cached = VoiceWaveform._cache[widget.path];
    if (cached != null) {
      setState(() => _samples = cached);
      return;
    }
    try {
      final controller = WaveformExtractionController();
      final data = await controller.extractWaveformData(
        path: widget.path,
        noOfSamples: 48,
      );
      VoiceWaveform._cache[widget.path] = data;
      if (mounted) setState(() => _samples = data);
    } catch (_) {
      // الملف تلف أو المنصة رفضت: منرسمش موجة كدابة، بنسيب الشريط بس.
      if (mounted) setState(() => _samples = const <double>[]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final samples = _samples;
    final progress = widget.total.inMilliseconds <= 0
        ? 0.0
        : (widget.position.inMilliseconds / widget.total.inMilliseconds)
            .clamp(0.0, 1.0);
    return GestureDetector(
      onTapDown: (details) {
        if (widget.total.inMilliseconds <= 0) return;
        final ratio =
            (details.localPosition.dx / widget.width).clamp(0.0, 1.0);
        widget.onSeek(widget.total * ratio);
      },
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: samples == null
            ? const Center(
                child: SizedBox(
                  height: 12,
                  width: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : samples.isEmpty
                ? Container(
                    height: 2,
                    color: context.colors.border,
                    margin: EdgeInsets.symmetric(vertical: widget.height / Space.u2),
                  )
                : CustomPaint(
                    painter: _WavePainter(
                      samples: samples,
                      progress: progress,
                      played: context.colors.primary,
                      pending: context.colors.textDisabled,
                    ),
                  ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.samples,
    required this.progress,
    required this.played,
    required this.pending,
  });

  final List<double> samples;
  final double progress;
  final Color played;
  final Color pending;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;
    final barWidth = size.width / (samples.length * 1.8);
    final gap = (size.width - barWidth * samples.length) / samples.length;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final cutoff = progress * samples.length;
    for (var i = 0; i < samples.length; i++) {
      final normalized = samples[i].clamp(0.0, 1.0);
      final barHeight = (normalized * size.height).clamp(2.0, size.height);
      final x = i * (barWidth + gap) + barWidth / 2;
      paint.color = i < cutoff ? played : pending;
      canvas.drawLine(
        Offset(x, (size.height - barHeight) / 2),
        Offset(x, (size.height + barHeight) / 2),
        paint..strokeWidth = barWidth,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.samples != samples ||
      oldDelegate.played != played;
}
