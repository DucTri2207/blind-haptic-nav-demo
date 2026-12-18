import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:blind_haptic_nav_demo/models/obstacle_reading.dart';
import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';

class _FakeVibrationDriver implements VibrationDriver {
  _FakeVibrationDriver({this.amplitude = true});

  final bool amplitude;

  final List<({int duration, List<int> pattern, List<int> intensities, int amplitude})>
  vibrateCalls = [];
  int cancelCount = 0;

  @override
  Future<bool> hasVibrator() async => true;

  @override
  Future<bool> hasAmplitudeControl() async => amplitude;

  @override
  Future<bool> hasCustomVibrationsSupport() async => true;

  @override
  Future<void> vibrate({
    int duration = 500,
    List<int> pattern = const [],
    List<int> intensities = const [],
    int amplitude = -1,
  }) async {
    vibrateCalls.add((
      duration: duration,
      pattern: List<int>.from(pattern),
      intensities: List<int>.from(intensities),
      amplitude: amplitude,
    ));
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
  }
}

void main() {
  group('ObstacleAnalyzer', () {
    test('maps normalized box sizes to expected distance tiers and zones', () {
      final analyzer = ObstacleAnalyzer();

      final closeDist = analyzer.estimateDistanceMeters(
        const Rect.fromLTRB(0.2, 0.1, 0.8, 0.85), // height 0.75 -> ~0.73m
      );
      expect(closeDist, lessThan(1.0));
      expect(analyzer.classifyHazard(closeDist), HazardLevel.critical);

      final medDist = analyzer.estimateDistanceMeters(
        const Rect.fromLTRB(0.35, 0.3, 0.65, 0.65), // height 0.35 -> ~1.57m
      );
      expect(medDist, inInclusiveRange(1.0, 2.5));
      expect(analyzer.classifyHazard(medDist), HazardLevel.medium);

      final farDist = analyzer.estimateDistanceMeters(
        const Rect.fromLTRB(0.4, 0.4, 0.58, 0.58), // height 0.18 -> ~3.05m
      );
      expect(farDist, inInclusiveRange(2.5, 3.5));
      expect(analyzer.classifyHazard(farDist), HazardLevel.far);

      final tinyDist = analyzer.estimateDistanceMeters(
        const Rect.fromLTRB(0.45, 0.45, 0.50, 0.50), // height 0.05 -> clear
      );
      expect(tinyDist, greaterThan(3.5));
      expect(analyzer.classifyHazard(tinyDist), HazardLevel.clear);

      expect(
        analyzer.classifyZone(const Rect.fromLTRB(0.05, 0.2, 0.25, 0.7)),
        ObstacleZone.left,
      );
      expect(
        analyzer.classifyZone(const Rect.fromLTRB(0.35, 0.2, 0.65, 0.7)),
        ObstacleZone.center,
      );
      expect(
        analyzer.classifyZone(const Rect.fromLTRB(0.75, 0.2, 0.95, 0.7)),
        ObstacleZone.right,
      );
    });

    test('prioritizes center corridor obstacle over slightly closer peripheral box', () {
      final analyzer = ObstacleAnalyzer();
      final obstacles = analyzer.analyzeDetections(const [
        (
          trackingId: 1,
          normalizedBox: Rect.fromLTRB(0.0, 0.2, 0.18, 0.62), // left edge, ~1.31m
          label: 'chair',
          confidence: 0.9,
        ),
        (
          trackingId: 2,
          normalizedBox: Rect.fromLTRB(0.35, 0.25, 0.65, 0.63), // center, ~1.45m
          label: 'person',
          confidence: 0.92,
        ),
      ]);

      final primary = analyzer.selectPrimaryHazard(obstacles);
      expect(primary, isNotNull);
      expect(primary!.trackingId, 2);
      expect(primary.displayLabel, 'Người');
    });

    test('detects uniformly dark Y-plane as covered lens vs textured bright frame', () {
      final analyzer = ObstacleAnalyzer();
      final darkBytes = Uint8List.fromList(List<int>.filled(400, 8));
      final brightBytes = Uint8List.fromList(
        List<int>.generate(400, (i) => (i * 17) % 220 + 20),
      );

      expect(analyzer.isFrameCovered(darkBytes), isTrue);
      expect(analyzer.isFrameCovered(brightBytes), isFalse);
      expect(analyzer.isFrameClearlyUncovered(brightBytes), isTrue);
    });
  });

  group('HapticNavService', () {
    test('fires critical 255 pattern, deduplicates within cooldown, and cancels on clear', () async {
      var now = DateTime(2026, 12, 9, 14, 0, 0);
      final driver = _FakeVibrationDriver();
      final service = HapticNavService(driver: driver, clock: () => now);
      await service.init();

      await service.updateObstacleHazard(
        HazardLevel.critical,
        distanceMeters: 0.7,
        zone: ObstacleZone.center,
      );
      expect(driver.vibrateCalls.length, 1);
      expect(driver.vibrateCalls.first.intensities, contains(255));
      expect(service.currentInstantAmplitude, 255);

      // Same critical hazard 100ms later should be debounced (no spam)
      now = now.add(const Duration(milliseconds: 100));
      await service.updateObstacleHazard(
        HazardLevel.critical,
        distanceMeters: 0.7,
        zone: ObstacleZone.center,
      );
      expect(driver.vibrateCalls.length, 1);

      // Clear path immediately calls cancel once and zeroes waveform
      now = now.add(const Duration(milliseconds: 100));
      await service.updateObstacleHazard(HazardLevel.clear);
      expect(driver.cancelCount, 1);
      expect(service.currentInstantAmplitude, 0);

      // Repeated clear does not spam cancel()
      await service.updateObstacleHazard(HazardLevel.clear);
      expect(driver.cancelCount, 1);
      service.dispose();
    });

    test('ERM fallback enforces >= 90ms active pulses and empty intensities', () async {
      final driver = _FakeVibrationDriver(amplitude: true);
      final service = HapticNavService(driver: driver);
      await service.init();
      service.setForceErmFallback(true);

      await service.updateObstacleHazard(HazardLevel.critical, distanceMeters: 0.6);
      expect(driver.vibrateCalls.length, 1);
      final call = driver.vibrateCalls.first;
      expect(call.intensities, isEmpty);
      for (var i = 1; i < call.pattern.length; i += 2) {
        expect(call.pattern[i], greaterThanOrEqualTo(90));
      }
      service.dispose();
    });

    test('triggers distinct Left (2 pulses), Right (3 pulses), and SOS Morse (9 pulses)', () async {
      final driver = _FakeVibrationDriver();
      final service = HapticNavService(driver: driver);
      await service.init();

      await service.triggerTurnLeft();
      final leftPulses = [
        for (var i = 1; i < driver.vibrateCalls.last.pattern.length; i += 2)
          driver.vibrateCalls.last.pattern[i],
      ];
      expect(leftPulses.length, 2);

      await service.triggerTurnRight();
      final rightPulses = [
        for (var i = 1; i < driver.vibrateCalls.last.pattern.length; i += 2)
          driver.vibrateCalls.last.pattern[i],
      ];
      expect(rightPulses.length, 3);

      await service.triggerSosMorse();
      final sosPulses = [
        for (var i = 1; i < driver.vibrateCalls.last.pattern.length; i += 2)
          driver.vibrateCalls.last.pattern[i],
      ];
      expect(sosPulses, [100, 100, 100, 300, 300, 300, 100, 100, 100]);
      service.dispose();
    });

    test('compass confirms once inside +/-10 deg and sends directional waves past 30 deg', () async {
      var now = DateTime(2026, 12, 9, 14, 0, 0);
      final driver = _FakeVibrationDriver();
      final service = HapticNavService(driver: driver, clock: () => now);
      await service.init();

      // Enter aligned cone (+/-10 deg): fires 1 gentle pulse once
      await service.updateCompassDeviation(4.0);
      expect(driver.vibrateCalls.length, 1);
      expect(driver.vibrateCalls.last.duration, 100);

      // Staying aligned does not repeat
      await service.updateCompassDeviation(-6.0);
      expect(driver.vibrateCalls.length, 1);

      // Deviation -45 deg (need turn left): 2-pulse wave
      await service.updateCompassDeviation(-45.0);
      expect(driver.vibrateCalls.length, 2);
      expect(service.activeTitle, contains('Quay Trái'));

      // Deviation +45 deg after cooldown (need turn right): 3-pulse wave
      now = now.add(const Duration(milliseconds: 1700));
      await service.updateCompassDeviation(45.0);
      expect(driver.vibrateCalls.length, 3);
      expect(service.activeTitle, contains('Quay Phải'));
      service.dispose();
    });
  });
}
