import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vibration/vibration.dart';

import 'package:blind_haptic_nav_demo/models/obstacle_reading.dart';

/// Injectable hardware interface wrapping `package:vibration` for real devices and unit tests.
abstract class VibrationDriver {
  Future<bool> hasVibrator();
  Future<bool> hasAmplitudeControl();
  Future<bool> hasCustomVibrationsSupport();

  Future<void> vibrate({
    int duration = 500,
    List<int> pattern = const [],
    List<int> intensities = const [],
    int amplitude = -1,
  });

  Future<void> cancel();
}

/// Production driver delegating directly to `vibration ^3.2.1` (`3.3.0`).
class RealVibrationDriver implements VibrationDriver {
  @override
  Future<bool> hasVibrator() async {
    try {
      return await Vibration.hasVibrator();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasAmplitudeControl() async {
    try {
      return await Vibration.hasAmplitudeControl();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasCustomVibrationsSupport() async {
    try {
      return await Vibration.hasCustomVibrationsSupport();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> vibrate({
    int duration = 500,
    List<int> pattern = const [],
    List<int> intensities = const [],
    int amplitude = -1,
  }) async {
    try {
      await Vibration.vibrate(
        duration: duration,
        pattern: pattern,
        intensities: intensities,
        amplitude: amplitude,
      );
    } catch (_) {
      // Ignore on unsupported platforms (e.g., desktop/web without motor).
    }
  }

  @override
  Future<void> cancel() async {
    try {
      await Vibration.cancel();
    } catch (_) {}
  }
}

/// Core pure-Dart haptic engine for blind obstacle radar, navigation turns, compass, and SOS Morse.
class HapticNavService extends ChangeNotifier {
  HapticNavService({
    VibrationDriver? driver,
    DateTime Function()? clock,
  }) : _driver = driver ?? RealVibrationDriver(),
       _clock = clock ?? DateTime.now;

  static const List<int> sosMorsePattern = [
    0,
    // S: dot dot dot
    100, 100, 100, 100, 100,
    // letter gap
    260,
    // O: dash dash dash
    300, 100, 300, 100, 300,
    // letter gap
    260,
    // S: dot dot dot
    100, 100, 100, 100, 100,
  ];

  final VibrationDriver _driver;
  final DateTime Function() _clock;
  final List<Timer> _audioTimers = [];

  bool _initialized = false;
  bool _hasVibrator = false;
  bool _hasAmplitude = false;
  bool _hasCustomSupport = false;
  bool _forceErmFallback = false;
  bool _audioCueEnabled = false;

  String _activeTitle = 'Sẵn sàng • Đường thoáng';
  String _lastApiCall = 'Chưa phát lệnh rung';
  List<int> _activePattern = const [];
  List<int> _visualIntensities = const [];
  DateTime? _patternStartedAt;
  double _currentDutyCycle = 0.0;
  bool _isSosActive = false;

  // Obstacle stream debounce / state-diff state
  HazardLevel _lastHazardLevel = HazardLevel.clear;
  DateTime? _lastHazardFiredAt;

  // Compass alignment hysteresis state
  bool _wasCompassAligned = false;
  DateTime? _lastCompassPromptAt;

  bool get initialized => _initialized;
  bool get hasVibrator => _hasVibrator;
  bool get hasAmplitude => _hasAmplitude;
  bool get hasCustomSupport => _hasCustomSupport;
  bool get forceErmFallback => _forceErmFallback;
  bool get audioCueEnabled => _audioCueEnabled;
  bool get useAmplitudeMode => _hasAmplitude && !_forceErmFallback;

  String get activeTitle => _activeTitle;
  String get lastApiCall => _lastApiCall;
  List<int> get activePattern => List.unmodifiable(_activePattern);
  List<int> get visualIntensities => List.unmodifiable(_visualIntensities);
  double get currentDutyCycle => _currentDutyCycle;

  String get hardwareStatusLabel {
    if (!_initialized) return 'Đang kiểm tra motor...';
    if (!_hasVibrator) return 'Máy ảo • Mô phỏng sóng';
    if (_forceErmFallback) return 'ERM Fallback (≥90ms)';
    if (_hasAmplitude) return 'Motor thật • Lực 1–255';
    return 'Motor ERM • Fallback ≥90ms';
  }

  Future<void> init() async {
    _hasVibrator = await _driver.hasVibrator();
    _hasAmplitude = await _driver.hasAmplitudeControl();
    _hasCustomSupport = await _driver.hasCustomVibrationsSupport();
    _initialized = true;
    notifyListeners();
  }

  void setForceErmFallback(bool value) {
    if (_forceErmFallback == value) return;
    _forceErmFallback = value;
    notifyListeners();
  }

  void setAudioCueEnabled(bool value) {
    if (_audioCueEnabled == value) return;
    _audioCueEnabled = value;
    if (!value) _clearAudioTimers();
    notifyListeners();
  }

  /// Instantaneous motor amplitude (`0..255`) at the current timestamp for the 60 FPS oscilloscope.
  int get currentInstantAmplitude {
    final started = _patternStartedAt;
    if (started == null || _activePattern.isEmpty) return 0;

    final elapsedMs = _clock().difference(started).inMilliseconds;
    if (elapsedMs < 0) return 0;

    var cursor = 0;
    for (var i = 0; i < _activePattern.length; i++) {
      final segLen = _activePattern[i];
      if (elapsedMs < cursor + segLen) {
        if (i.isOdd) {
          return i < _visualIntensities.length ? _visualIntensities[i] : 200;
        }
        return 0;
      }
      cursor += segLen;
    }
    return 0;
  }

  /// Returns `0..8` for the currently active SOS Morse pulse (`· · ·  — — —  · · ·`), or `-1`.
  int get activeSosSymbolIndex {
    if (!_isSosActive || _patternStartedAt == null) return -1;
    final elapsedMs = _clock().difference(_patternStartedAt!).inMilliseconds;
    if (elapsedMs < 0) return -1;

    var cursor = 0;
    var pulseIndex = 0;
    for (var i = 0; i < _activePattern.length; i++) {
      final segLen = _activePattern[i];
      if (elapsedMs < cursor + segLen) {
        return i.isOdd ? pulseIndex : -1;
      }
      if (i.isOdd) pulseIndex++;
      cursor += segLen;
    }
    return -1;
  }

  /// Processes live camera obstacle hazards with State-Diff priority escalation and cooldown gating.
  Future<void> updateObstacleHazard(
    HazardLevel level, {
    double? distanceMeters,
    ObstacleZone? zone,
    String? obstacleName,
  }) async {
    if (level == HazardLevel.clear) {
      final wasActive = _lastHazardLevel != HazardLevel.clear;
      _lastHazardLevel = HazardLevel.clear;
      _lastHazardFiredAt = null;
      if (wasActive) {
        await _cancelInternal(title: 'Đường thoáng • Đã ngắt rung');
      }
      return;
    }

    final now = _clock();
    final cooldownMs = _cooldownForHazard(level);
    final escalated = level.urgency > _lastHazardLevel.urgency;
    final cooledDown =
        _lastHazardFiredAt == null ||
        now.difference(_lastHazardFiredAt!).inMilliseconds >= cooldownMs;

    if (!escalated && !cooledDown) {
      return;
    }

    _lastHazardLevel = level;
    _lastHazardFiredAt = now;

    final distText = distanceMeters != null
        ? ' ${distanceMeters.toStringAsFixed(1)}m'
        : '';
    final zoneText = zone != null ? ' (${zone.label})' : '';
    final namePrefix = (obstacleName != null && obstacleName.isNotEmpty)
        ? obstacleName
        : level.label;

    switch (level) {
      case HazardLevel.critical:
        await _dispatchPattern(
          title: 'NGUY HIỂM:$distText $namePrefix$zoneText',
          pattern: const [0, 110, 70, 110, 70, 160],
          intensities: const [0, 255, 0, 255, 0, 255],
          ermFallbackPattern: const [0, 95, 70, 95, 70, 140],
          windowMs: cooldownMs,
        );
      case HazardLevel.medium:
        await _dispatchPattern(
          title: 'Cảnh báo:$distText $namePrefix$zoneText',
          pattern: const [0, 120, 180, 120],
          intensities: const [0, 155, 0, 155],
          ermFallbackPattern: const [0, 110, 160, 110],
          windowMs: cooldownMs,
        );
      case HazardLevel.far:
        await _dispatchPattern(
          title: 'Nhắc sớm:$distText $namePrefix$zoneText',
          pattern: const [0, 100],
          intensities: const [0, 75],
          ermFallbackPattern: const [0, 95],
          windowMs: cooldownMs,
        );
      case HazardLevel.lensCovered:
        await triggerLensCoveredAlert();
      case HazardLevel.clear:
        break;
    }
  }

  Future<void> triggerTurnLeft() async {
    _lastHazardLevel = HazardLevel.clear;
    await _dispatchPattern(
      title: 'Rẽ Trái • 2 nhịp ngắn',
      pattern: const [0, 115, 95, 115],
      intensities: const [0, 210, 0, 210],
      ermFallbackPattern: const [0, 115, 95, 115],
      windowMs: 700,
    );
  }

  Future<void> triggerTurnRight() async {
    _lastHazardLevel = HazardLevel.clear;
    await _dispatchPattern(
      title: 'Rẽ Phải • 3 nhịp ngắn',
      pattern: const [0, 115, 80, 115, 80, 115],
      intensities: const [0, 210, 0, 210, 0, 210],
      ermFallbackPattern: const [0, 115, 80, 115, 80, 115],
      windowMs: 900,
    );
  }

  Future<void> triggerStraightConfirm() async {
    _lastHazardLevel = HazardLevel.clear;
    await _dispatchPattern(
      title: 'Đi thẳng • Đúng hướng',
      pattern: const [0, 100],
      intensities: const [0, 120],
      ermFallbackPattern: const [0, 100],
      windowMs: 500,
    );
  }

  Future<void> triggerArrived() async {
    _lastHazardLevel = HazardLevel.clear;
    await _dispatchPattern(
      title: 'Đã tới đích • Xung hoàn tất',
      pattern: const [0, 95, 75, 210],
      intensities: const [0, 130, 0, 240],
      ermFallbackPattern: const [0, 95, 75, 210],
      windowMs: 900,
    );
  }

  Future<void> triggerLensCoveredAlert() async {
    await _dispatchPattern(
      title: 'Cảnh báo • Ống kính Camera bị che!',
      pattern: const [0, 95, 65, 95, 220, 95, 65, 95],
      intensities: const [0, 165, 0, 165, 0, 165, 0, 165],
      ermFallbackPattern: const [0, 95, 65, 95, 220, 95, 65, 95],
      windowMs: 2200,
    );
  }

  Future<void> triggerSosMorse() async {
    _lastHazardLevel = HazardLevel.clear;
    final intensities = List<int>.generate(
      sosMorsePattern.length,
      (i) => i.isOdd ? 255 : 0,
    );
    await _dispatchPattern(
      title: 'SOS KHẨN CẤP • Morse (... --- ...)',
      pattern: sosMorsePattern,
      intensities: intensities,
      ermFallbackPattern: sosMorsePattern,
      windowMs: 3600,
      isSos: true,
    );
  }

  /// Processes signed compass deviation (`-180°..+180°`, negative = turn left, positive = turn right).
  Future<void> updateCompassDeviation(double signedDeltaDeg) async {
    final absDelta = signedDeltaDeg.abs();

    if (absDelta <= 10.0) {
      if (!_wasCompassAligned) {
        _wasCompassAligned = true;
        await _dispatchPattern(
          title: 'La bàn • Đúng hướng (±10°)',
          pattern: const [0, 100],
          intensities: const [0, 115],
          ermFallbackPattern: const [0, 100],
          windowMs: 600,
        );
      }
      return;
    }

    _wasCompassAligned = false;
    if (absDelta <= 30.0) {
      return; // Hysteresis buffer to avoid micro-hand-shake buzzes.
    }

    final now = _clock();
    if (_lastCompassPromptAt != null &&
        now.difference(_lastCompassPromptAt!).inMilliseconds < 1600) {
      return;
    }
    _lastCompassPromptAt = now;

    if (signedDeltaDeg < 0) {
      await _dispatchPattern(
        title: 'Lệch ${absDelta.round()}° • Quay Trái',
        pattern: const [0, 95, 75, 150],
        intensities: const [0, 130, 0, 210],
        ermFallbackPattern: const [0, 95, 75, 150],
        windowMs: 1600,
      );
    } else {
      await _dispatchPattern(
        title: 'Lệch ${absDelta.round()}° • Quay Phải',
        pattern: const [0, 95, 70, 95, 70, 150],
        intensities: const [0, 130, 0, 150, 0, 210],
        ermFallbackPattern: const [0, 95, 70, 95, 70, 150],
        windowMs: 1600,
      );
    }
  }

  /// Resets compass alignment latch when the user switches target bearing.
  void resetCompassState() {
    _wasCompassAligned = false;
    _lastCompassPromptAt = null;
  }

  /// Immediately stops all vibration and resets the visual waveform to zero.
  Future<void> stopAll() async {
    _lastHazardLevel = HazardLevel.clear;
    _lastHazardFiredAt = null;
    await _cancelInternal(title: 'Đã ngắt rung khẩn cấp');
  }

  Future<void> _cancelInternal({required String title}) async {
    _clearAudioTimers();
    _isSosActive = false;
    _activePattern = const [];
    _visualIntensities = const [];
    _patternStartedAt = null;
    _currentDutyCycle = 0.0;
    _activeTitle = title;
    _lastApiCall = 'Vibration.cancel()';
    notifyListeners();
    await _driver.cancel();
  }

  Future<void> _dispatchPattern({
    required String title,
    required List<int> pattern,
    required List<int> intensities,
    required List<int> ermFallbackPattern,
    required int windowMs,
    bool isSos = false,
  }) async {
    _clearAudioTimers();
    final useAmp = useAmplitudeMode;
    final effectivePattern = useAmp
        ? pattern
        : _enforceMinPulseMs(ermFallbackPattern, minMs: 90);
    final hardwareIntensities = useAmp ? intensities : const <int>[];
    final fallbackVisualAmp = intensities.isEmpty
        ? 210
        : intensities.reduce(math.max);
    final visualAmp = useAmp
        ? intensities
        : List<int>.generate(
            effectivePattern.length,
            (i) => i.isOdd ? fallbackVisualAmp : 0,
          );

    var vibSum = 0;
    var totalLen = 0;
    for (var i = 0; i < effectivePattern.length; i++) {
      totalLen += effectivePattern[i];
      if (i.isOdd) vibSum += effectivePattern[i];
    }

    _activeTitle = title;
    _activePattern = effectivePattern;
    _visualIntensities = visualAmp;
    _patternStartedAt = _clock();
    _currentDutyCycle = (vibSum / math.max(windowMs, math.max(totalLen, 1)))
        .clamp(0.0, 1.0);
    _isSosActive = isSos;

    if (useAmp) {
      _lastApiCall =
          'Vibration.vibrate(pattern: $effectivePattern, intensities: $hardwareIntensities)';
    } else {
      _lastApiCall =
          'Vibration.vibrate(pattern: $effectivePattern) // ERM ≥90ms';
    }

    if (_audioCueEnabled) {
      _scheduleAudioCues(effectivePattern);
    }

    notifyListeners();

    if (effectivePattern.length == 2 && effectivePattern[0] == 0) {
      await _driver.vibrate(
        duration: effectivePattern[1],
        amplitude: useAmp ? hardwareIntensities[1] : -1,
      );
    } else {
      await _driver.vibrate(
        pattern: effectivePattern,
        intensities: hardwareIntensities,
      );
    }
  }

  List<int> _enforceMinPulseMs(List<int> raw, {required int minMs}) {
    return List<int>.generate(
      raw.length,
      (i) => i.isOdd ? math.max(raw[i], minMs) : raw[i],
    );
  }

  int _cooldownForHazard(HazardLevel level) => switch (level) {
    HazardLevel.critical => 950,
    HazardLevel.medium => 1400,
    HazardLevel.far => 2000,
    HazardLevel.lensCovered => 2200,
    HazardLevel.clear => 0,
  };

  void _scheduleAudioCues(List<int> pattern) {
    var delayMs = 0;
    for (var i = 0; i < pattern.length; i++) {
      if (i.isOdd) {
        final t = Timer(Duration(milliseconds: delayMs), () {
          SystemSound.play(SystemSoundType.click);
        });
        _audioTimers.add(t);
      }
      delayMs += pattern[i];
    }
  }

  void _clearAudioTimers() {
    for (final t in _audioTimers) {
      t.cancel();
    }
    _audioTimers.clear();
  }

  @override
  void dispose() {
    _clearAudioTimers();
    super.dispose();
  }
}
