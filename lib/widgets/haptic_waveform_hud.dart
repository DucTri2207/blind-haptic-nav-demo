import 'dart:collection';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';

/// Compact pinned oscilloscope HUD displaying real-time vibration amplitude (0-255),
/// duty cycle, hardware status, and an instant emergency `Vibration.cancel()` button.
class HapticWaveformHud extends StatefulWidget {
  const HapticWaveformHud({super.key, required this.service});

  final HapticNavService service;

  @override
  State<HapticWaveformHud> createState() => _HapticWaveformHudState();
}

class _HapticWaveformHudState extends State<HapticWaveformHud>
    with SingleTickerProviderStateMixin {
  static const int _maxSamples = 120; // ~2.5-3.5s scrolling history

  late final AnimationController _tickerController;
  final ListQueue<int> _samples = ListQueue<int>(_maxSamples);
  int _latestAmp = 0;

  @override
  void initState() {
    super.initState();
    for (var i = 0; i < _maxSamples; i++) {
      _samples.add(0);
    }
    _tickerController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..addListener(_onTick);
    _tickerController.repeat();
  }

  void _onTick() {
    final amp = widget.service.currentInstantAmplitude;
    if (_samples.length >= _maxSamples) {
      _samples.removeFirst();
    }
    _samples.addLast(amp);
    _latestAmp = amp;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tickerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.service,
      builder: (context, _) {
        final s = widget.service;
        final dutyPct = (s.currentDutyCycle * 100).round();
        final peakAmp = s.visualIntensities.isEmpty
            ? _latestAmp
            : s.visualIntensities.reduce(math.max);
        final waveColor = peakAmp >= 220
            ? const Color(0xFFFB7185)
            : peakAmp >= 140
            ? const Color(0xFFFBBF24)
            : const Color(0xFF2DD4BF);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            border: Border(
              bottom: BorderSide(color: Color(0xFF1E293B), width: 1.5),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Row 1: Hardware chip, ERM & Audio toggles, Emergency Stop button
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _StatusBadge(
                                icon: s.hasVibrator
                                    ? Icons.vibration
                                    : Icons.waves,
                                label: s.hardwareStatusLabel,
                                color: s.hasVibrator
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF38BDF8),
                              ),
                              const SizedBox(width: 6),
                              _CompactToggleChip(
                                label: 'ERM ≥90ms',
                                selected: s.forceErmFallback,
                                onTap: () =>
                                    s.setForceErmFallback(!s.forceErmFallback),
                              ),
                              const SizedBox(width: 6),
                              _CompactToggleChip(
                                label: 'Âm bíp',
                                selected: s.audioCueEnabled,
                                onTap: () =>
                                    s.setAudioCueEnabled(!s.audioCueEnabled),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          s.stopAll();
                          _samples.clear();
                          for (var i = 0; i < _maxSamples; i++) {
                            _samples.add(0);
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.stop_circle_outlined, size: 16),
                        label: const Text(
                          'NGẮT',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Row 2: Live 60 FPS Oscilloscope Waveform
                  SizedBox(
                    height: 62,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF020617),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF1E293B)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: CustomPaint(
                          painter: _WaveformOscilloscopePainter(
                            samples: _samples.toList(growable: false),
                            waveColor: waveColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Row 3: Telemetry & active API call summary
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.activeTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Lực: $_latestAmp/255 • Chu kỳ: $dutyPct%',
                        style: TextStyle(
                          color: dutyPct > 40
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFF5EEAD4),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.lastApiCall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        );
      },
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactToggleChip extends StatelessWidget {
  const _CompactToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = const Color(0xFFF97316);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.24)
              : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? activeColor : const Color(0xFF334155),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? const Color(0xFFFDBA74) : const Color(0xFFCBD5E1),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _WaveformOscilloscopePainter extends CustomPainter {
  const _WaveformOscilloscopePainter({
    required this.samples,
    required this.waveColor,
  });

  final List<int> samples;
  final Color waveColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1E293B)
      ..strokeWidth = 1;

    // Horizontal reference lines (255, 128, 0)
    for (final ratio in [0.15, 0.52, 0.88]) {
      final y = size.height * ratio;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (samples.length < 2) return;

    final topPad = 7.0;
    final bottomPad = 7.0;
    final usableH = size.height - topPad - bottomPad;
    final dx = size.width / (samples.length - 1);

    final strokePath = Path();
    final fillPath = Path();

    for (var i = 0; i < samples.length; i++) {
      final x = i * dx;
      final normalized = (samples[i].clamp(0, 255)) / 255.0;
      final y = topPad + usableH * (1.0 - normalized);

      if (i == 0) {
        strokePath.moveTo(x, y);
        fillPath.moveTo(x, size.height - bottomPad);
        fillPath.lineTo(x, y);
      } else {
        // Step-edge square wave style matching PWM pulses
        final prevY =
            topPad + usableH * (1.0 - (samples[i - 1].clamp(0, 255) / 255.0));
        strokePath.lineTo(x, prevY);
        strokePath.lineTo(x, y);
        fillPath.lineTo(x, prevY);
        fillPath.lineTo(x, y);
      }
    }

    fillPath.lineTo(size.width, size.height - bottomPad);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          waveColor.withValues(alpha: 0.35),
          waveColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final linePaint = Paint()
      ..color = waveColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(strokePath, linePaint);

    // Axis max label
    final tp = TextPainter(
      text: const TextSpan(
        text: '255',
        style: TextStyle(color: Color(0xFF64748B), fontSize: 9.5),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, const Offset(4, 2));
  }

  @override
  bool shouldRepaint(covariant _WaveformOscilloscopePainter oldDelegate) =>
      true;
}
