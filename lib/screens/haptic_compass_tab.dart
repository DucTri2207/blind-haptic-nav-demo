import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';

/// Tab 3: Interactive 360° Haptic Compass supporting real magnetometer (`sensors_plus`)
/// and direct touch-dial rotation for demos on emulators and physical devices.
class HapticCompassTab extends StatefulWidget {
  const HapticCompassTab({
    super.key,
    required this.hapticService,
    required this.isActiveTab,
  });

  final HapticNavService hapticService;
  final bool isActiveTab;

  @override
  State<HapticCompassTab> createState() => _HapticCompassTabState();
}

class _HapticCompassTabState extends State<HapticCompassTab> {
  double _currentHeading = 0.0;
  double _targetBearing = 0.0;
  bool _useRealSensor = false;
  String _sensorNote = 'Đang xoay bằng cảm ứng trên màn hình';
  StreamSubscription<MagnetometerEvent>? _magSub;

  /// Shortest signed angular deviation in `[-180, +180]`:
  /// negative = user should turn left, positive = user should turn right.
  double get _signedDelta {
    var diff = (_targetBearing - _currentHeading) % 360.0;
    if (diff > 180.0) diff -= 360.0;
    if (diff < -180.0) diff += 360.0;
    return diff;
  }

  @override
  void didUpdateWidget(covariant HapticCompassTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isActiveTab && oldWidget.isActiveTab) {
      _stopSensor();
    } else if (widget.isActiveTab && !oldWidget.isActiveTab && _useRealSensor) {
      _startSensor();
    }
  }

  void _toggleRealSensor(bool enabled) {
    setState(() {
      _useRealSensor = enabled;
      _sensorNote = enabled
          ? 'Đang đọc cảm biến Từ kế (Magnetometer)...'
          : 'Đang xoay bằng cảm ứng trên màn hình';
    });
    if (enabled) {
      _startSensor();
    } else {
      _stopSensor();
    }
  }

  void _startSensor() {
    _stopSensor();
    try {
      _magSub = magnetometerEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).listen(
        (event) {
          if (!mounted || !widget.isActiveTab || !_useRealSensor) return;
          if (event.x == 0 && event.y == 0) return;
          final radians = math.atan2(event.y, event.x);
          var degrees = (90.0 - radians * 180.0 / math.pi) % 360.0;
          if (degrees < 0) degrees += 360.0;
          _updateHeading(degrees, fromSensor: true);
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _useRealSensor = false;
            _sensorNote =
                'Thiết bị không có từ kế — tự chuyển về xoay cảm ứng.';
          });
          _stopSensor();
        },
      );
    } catch (_) {
      setState(() {
        _useRealSensor = false;
        _sensorNote = 'Không mở được cảm biến từ kế — dùng xoay cảm ứng.';
      });
    }
  }

  void _stopSensor() {
    _magSub?.cancel();
    _magSub = null;
  }

  void _updateHeading(double degrees, {bool fromSensor = false}) {
    final normalized = (degrees % 360.0 + 360.0) % 360.0;
    setState(() {
      _currentHeading = normalized;
      if (fromSensor) {
        _sensorNote = 'Từ kế thật hoạt động (${normalized.round()}°)';
      }
    });
    widget.hapticService.updateCompassDeviation(_signedDelta);
  }

  void _setTarget(double bearing) {
    widget.hapticService.resetCompassState();
    setState(() => _targetBearing = bearing);
    widget.hapticService.updateCompassDeviation(_signedDelta);
  }

  void _handleDialTouch(Offset localPosition, Size dialSize) {
    if (_useRealSensor) {
      _toggleRealSensor(false);
    }
    final center = Offset(dialSize.width / 2, dialSize.height / 2);
    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;
    final angleRad = math.atan2(dx, -dy);
    final deg = (angleRad * 180.0 / math.pi + 360.0) % 360.0;
    _updateHeading(deg);
  }

  @override
  void dispose() {
    _stopSensor();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final delta = _signedDelta;
    final absDelta = delta.abs();
    final isAligned = absDelta <= 10.0;
    final isOffCourse = absDelta > 30.0;

    final statusColor = isAligned
        ? const Color(0xFF10B981)
        : isOffCourse
        ? const Color(0xFFEF4444)
        : const Color(0xFFF59E0B);

    final statusLabel = isAligned
        ? '${absDelta.round()}° • ĐÚNG HƯỚNG'
        : isOffCourse
        ? 'LỆCH ${absDelta.round()}° • QUAY ${delta < 0 ? 'TRÁI ⬅️' : 'PHẢI ➡️'}'
        : 'HƠI LỆCH ${absDelta.round()}° (Vùng đệm)';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Alignment status pill
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: statusColor, width: 1.8),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 360° Interactive Navy & Coral Compass Dial
          Center(
            child: SizedBox(
              width: 240,
              height: 240,
              child: GestureDetector(
                onPanStart: (d) =>
                    _handleDialTouch(d.localPosition, const Size(240, 240)),
                onPanUpdate: (d) =>
                    _handleDialTouch(d.localPosition, const Size(240, 240)),
                child: CustomPaint(
                  painter: _CompassDialPainter(
                    currentHeading: _currentHeading,
                    targetBearing: _targetBearing,
                    isAligned: isAligned,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Hướng hiện tại: ${_currentHeading.round()}°  •  Hướng đích: ${_targetBearing.round()}°',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
          ),
          Slider(
            value: _currentHeading,
            min: 0,
            max: 359,
            activeColor: const Color(0xFFF97316),
            onChanged: (v) {
              if (_useRealSensor) _toggleRealSensor(false);
              _updateHeading(v);
            },
          ),
          // Target direction quick chips
          const Text(
            'Đặt hướng đích dẫn đường',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in const [
                ('Bắc (0°)', 0.0),
                ('Đông (90°)', 90.0),
                ('Nam (180°)', 180.0),
                ('Tây (270°)', 270.0),
              ])
                ChoiceChip(
                  label: Text(entry.$1),
                  selected: _targetBearing == entry.$2,
                  onSelected: (_) => _setTarget(entry.$2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _useRealSensor,
            onChanged: _toggleRealSensor,
            title: const Text(
              'Dùng cảm biến Từ kế thật (sensors_plus)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            subtitle: Text(_sensorNote, style: const TextStyle(fontSize: 12)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.grey.shade300),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassDialPainter extends CustomPainter {
  const _CompassDialPainter({
    required this.currentHeading,
    required this.targetBearing,
    required this.isAligned,
  });

  final double currentHeading;
  final double targetBearing;
  final bool isAligned;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;

    // Deep navy face
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF0F172A));
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = isAligned
            ? const Color(0xFF10B981)
            : const Color(0xFF475569)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Target safe cone (±10°)
    final targetRad = (targetBearing - 90.0) * math.pi / 180.0;
    const sweepRad = 20.0 * math.pi / 180.0;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 14),
      targetRad - sweepRad / 2,
      sweepRad,
      true,
      Paint()
        ..color = (isAligned
                ? const Color(0xFF10B981)
                : const Color(0xFF38BDF8))
            .withValues(alpha: 0.28),
    );

    // Degree ticks
    final tickPaint = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 1.4;
    for (var deg = 0; deg < 360; deg += 15) {
      final rad = (deg - 90.0) * math.pi / 180.0;
      final inner = deg % 90 == 0 ? radius - 16 : radius - 10;
      canvas.drawLine(
        Offset(
          center.dx + inner * math.cos(rad),
          center.dy + inner * math.sin(rad),
        ),
        Offset(
          center.dx + (radius - 4) * math.cos(rad),
          center.dy + (radius - 4) * math.sin(rad),
        ),
        tickPaint,
      );
    }

    // N / E / S / W cardinal labels
    const labels = [('N', 0.0), ('E', 90.0), ('S', 180.0), ('W', 270.0)];
    for (final (text, deg) in labels) {
      final rad = (deg - 90.0) * math.pi / 180.0;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: text == 'N' ? const Color(0xFFF97316) : Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dist = radius - 30;
      tp.paint(
        canvas,
        Offset(
          center.dx + dist * math.cos(rad) - tp.width / 2,
          center.dy + dist * math.sin(rad) - tp.height / 2,
        ),
      );
    }

    // Rotating user heading needle
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(currentHeading * math.pi / 180.0);

    final northNeedle = Path()
      ..moveTo(0, -(radius - 44))
      ..lineTo(-10, 0)
      ..lineTo(10, 0)
      ..close();
    canvas.drawPath(northNeedle, Paint()..color = const Color(0xFFF97316));

    final southNeedle = Path()
      ..moveTo(0, radius - 52)
      ..lineTo(-8, 0)
      ..lineTo(8, 0)
      ..close();
    canvas.drawPath(southNeedle, Paint()..color = const Color(0xFF475569));

    canvas.drawCircle(Offset.zero, 8, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset.zero,
      4,
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CompassDialPainter oldDelegate) =>
      oldDelegate.currentHeading != currentHeading ||
      oldDelegate.targetBearing != targetBearing ||
      oldDelegate.isAligned != isAligned;
}
