import 'package:flutter_test/flutter_test.dart';

import 'package:blind_haptic_nav_demo/main.dart';
import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';

class _TestVibrationDriver implements VibrationDriver {
  int vibrateCount = 0;
  int cancelCount = 0;

  @override
  Future<bool> hasVibrator() async => true;

  @override
  Future<bool> hasAmplitudeControl() async => true;

  @override
  Future<bool> hasCustomVibrationsSupport() async => true;

  @override
  Future<void> vibrate({
    int duration = 500,
    List<int> pattern = const [],
    List<int> intensities = const [],
    int amplitude = -1,
  }) async {
    vibrateCount++;
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
  }
}

void main() {
  testWidgets('switches across all 3 tabs and triggers haptic commands cleanly', (
    WidgetTester tester,
  ) async {
    final driver = _TestVibrationDriver();
    final service = HapticNavService(driver: driver);

    await tester.pumpWidget(
      BlindHapticNavApp(hapticService: service, enableLiveCamera: false),
    );
    await tester.pump(const Duration(milliseconds: 50));

    // Pinned HUD and Tab 1 (Simulation fallback when live camera disabled in test)
    expect(find.text('NGẮT'), findsOneWidget);
    expect(find.text('Camera Vật Cản'), findsOneWidget);
    expect(find.text('0.6m • Nguy hiểm'), findsOneWidget);

    await tester.tap(find.text('0.6m • Nguy hiểm'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(driver.vibrateCount, 1);

    // Switch to Tab 2: Dẫn Đường & SOS
    await tester.tap(find.text('Dẫn Đường & SOS'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Rẽ Trái'), findsOneWidget);

    await tester.tap(find.text('Rẽ Trái'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(driver.vibrateCount, 2);

    // Trigger Emergency Stop button in pinned HUD
    await tester.tap(find.text('NGẮT'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(driver.cancelCount, greaterThanOrEqualTo(1));

    // Switch to Tab 3: La Bàn 360°
    await tester.tap(find.text('La Bàn 360°'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Đặt hướng đích dẫn đường'), findsOneWidget);

    service.dispose();
  });
}
