import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'package:blind_haptic_nav_demo/models/obstacle_reading.dart';
import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';
import 'package:blind_haptic_nav_demo/services/obstacle_detector_service.dart';

/// Tab 1: Real-time ML Kit + TFLite Camera Obstacle Detection & Manual Distance Simulation.
class CameraObstacleTab extends StatefulWidget {
  const CameraObstacleTab({
    super.key,
    required this.hapticService,
    required this.isActiveTab,
    this.enableLiveCamera = true,
  });

  final HapticNavService hapticService;
  final bool isActiveTab;
  final bool enableLiveCamera;

  @override
  State<CameraObstacleTab> createState() => _CameraObstacleTabState();
}

class _CameraObstacleTabState extends State<CameraObstacleTab> {
  final ObstacleDetectorService _detectorService = ObstacleDetectorService();
  final ObstacleAnalyzer _simAnalyzer = ObstacleAnalyzer();

  bool _useLiveCamera = true;
  bool _initializingCamera = false;
  bool _isPaused = false;
  bool _isBusy = false;
  DateTime _lastInferenceAt = DateTime.fromMillisecondsSinceEpoch(0);

  CameraController? _cameraController;
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  String _cameraError = '';

  List<DetectedObstacle> _detectedObstacles = const [];
  DetectedObstacle? _primaryObstacle;
  bool _lensCovered = false;
  bool _usingCustomModel = false;

  // Manual simulation controls
  double _simDistance = 4.0;
  ObstacleZone _simZone = ObstacleZone.center;
  bool _simLensCovered = false;

  @override
  void initState() {
    super.initState();
    _useLiveCamera = widget.enableLiveCamera && !kIsWeb;
    if (_useLiveCamera && widget.isActiveTab) {
      _initCameraAndDetector();
    }
  }

  @override
  void didUpdateWidget(covariant CameraObstacleTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isActiveTab && oldWidget.isActiveTab) {
      _isPaused = true;
    } else if (widget.isActiveTab && !oldWidget.isActiveTab) {
      _isPaused = false;
      if (_useLiveCamera && _cameraController == null && !_initializingCamera) {
        _initCameraAndDetector();
      }
    }
  }

  Future<void> _initCameraAndDetector() async {
    if (_initializingCamera) return;
    setState(() {
      _initializingCamera = true;
      _cameraError = '';
    });

    try {
      await _detectorService.initialize();
      _usingCustomModel = _detectorService.usingCustomModel;

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _initializingCamera = false;
          _cameraError =
              'Không tìm thấy camera trên thiết bị. Chuyển sang chế độ Mô phỏng để thử nghiệm.';
        });
        return;
      }

      _cameras = cameras;
      final backIdx = cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      _cameraIndex = backIdx >= 0 ? backIdx : 0;
      await _startCamera(_cameras[_cameraIndex]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializingCamera = false;
        _cameraError = 'Không khởi động được Camera: $e';
      });
    }
  }

  Future<void> _startCamera(CameraDescription desc) async {
    await _disposeCamera();

    final controller = CameraController(
      desc,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    await controller.initialize();
    await controller.startImageStream(_onCameraFrame);

    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _cameraController = controller;
      _initializingCamera = false;
      _cameraError = '';
      _isPaused = false;
    });
  }

  Future<void> _disposeCamera() async {
    final prev = _cameraController;
    _cameraController = null;
    if (prev != null) {
      try {
        if (prev.value.isStreamingImages) {
          await prev.stopImageStream();
        }
      } catch (_) {}
      await prev.dispose();
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _initializingCamera) return;
    setState(() => _initializingCamera = true);
    _detectorService.resetTracking();
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    try {
      await _startCamera(_cameras[_cameraIndex]);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializingCamera = false;
        _cameraError = 'Lỗi đổi Camera: $e';
      });
    }
  }

  Future<void> _onCameraFrame(CameraImage image) async {
    if (!_useLiveCamera || !widget.isActiveTab || _isPaused || _isBusy) return;
    final now = DateTime.now();
    if (now.difference(_lastInferenceAt).inMilliseconds < 140) return;

    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;

    _lastInferenceAt = now;
    _isBusy = true;

    try {
      final result = await _detectorService.processCameraFrame(
        image: image,
        camera: controller.description,
        deviceOrientation: controller.value.deviceOrientation,
      );
      if (!mounted || result == null || !_useLiveCamera || _isPaused) return;

      setState(() {
        _detectedObstacles = result.obstacles;
        _primaryObstacle = result.primaryObstacle;
        _lensCovered = result.lensCovered;
        _usingCustomModel = result.usingCustomModel;
      });

      await widget.hapticService.updateObstacleHazard(
        result.effectiveHazard,
        distanceMeters: result.primaryObstacle?.distanceMeters,
        zone: result.primaryObstacle?.zone,
        obstacleName: result.primaryObstacle?.displayLabel,
      );
    } catch (_) {
      // Ignore transient frame processing hiccups.
    } finally {
      _isBusy = false;
    }
  }

  Future<void> _switchMode(bool liveCamera) async {
    if (_useLiveCamera == liveCamera) return;
    setState(() {
      _useLiveCamera = liveCamera;
      _detectedObstacles = const [];
      _primaryObstacle = null;
      _lensCovered = false;
    });
    await widget.hapticService.stopAll();

    if (liveCamera) {
      if (widget.enableLiveCamera && !kIsWeb) {
        await _initCameraAndDetector();
      } else {
        setState(() {
          _cameraError = 'Camera trực tiếp chỉ khả dụng trên Android/iOS.';
        });
      }
    } else {
      await _disposeCamera();
    }
  }

  Future<void> _applySimulation({
    double? distance,
    ObstacleZone? zone,
    bool? lensCovered,
  }) async {
    setState(() {
      if (distance != null) _simDistance = distance;
      if (zone != null) _simZone = zone;
      if (lensCovered != null) _simLensCovered = lensCovered;
    });

    if (_simLensCovered) {
      await widget.hapticService.updateObstacleHazard(HazardLevel.lensCovered);
      return;
    }

    final level = _simAnalyzer.classifyHazard(_simDistance);
    await widget.hapticService.updateObstacleHazard(
      level,
      distanceMeters: _simDistance,
      zone: _simZone,
      obstacleName: 'Vật cản mô phỏng',
    );
  }

  @override
  void dispose() {
    _disposeCamera();
    _detectorService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment<bool>(
                value: true,
                icon: Icon(Icons.videocam_outlined, size: 18),
                label: Text('Camera AI'),
              ),
              ButtonSegment<bool>(
                value: false,
                icon: Icon(Icons.tune, size: 18),
                label: Text('Mô Phỏng'),
              ),
            ],
            selected: {_useLiveCamera},
            onSelectionChanged: (selection) => _switchMode(selection.first),
          ),
        ),
        Expanded(
          child: _useLiveCamera ? _buildLiveCameraView() : _buildSimulationView(),
        ),
      ],
    );
  }

  Widget _buildLiveCameraView() {
    final controller = _cameraController;
    final activeHazard = _lensCovered
        ? HazardLevel.lensCovered
        : (_primaryObstacle?.hazardLevel ?? HazardLevel.clear);

    return Column(
      children: [
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: activeHazard == HazardLevel.clear
                    ? const Color(0xFF334155)
                    : activeHazard.color,
                width: 2.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: _initializingCamera
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: Color(0xFF2DD4BF)),
                        SizedBox(height: 12),
                        Text(
                          'Đang nạp ML Kit + TFLite & Camera...',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  )
                : _cameraError.isNotEmpty ||
                      controller == null ||
                      !controller.value.isInitialized
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.videocam_off_outlined,
                            color: Colors.white54,
                            size: 44,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _cameraError.isEmpty
                                ? 'Chưa khởi tạo Camera'
                                : _cameraError,
                            style: const TextStyle(color: Colors.white70),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            children: [
                              FilledButton.icon(
                                onPressed: _initCameraAndDetector,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Thử lại'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _switchMode(false),
                                icon: const Icon(Icons.tune),
                                label: const Text('Dùng Mô phỏng'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: AspectRatio(
                          aspectRatio:
                              (controller.description.sensorOrientation == 90 ||
                                  controller.description.sensorOrientation ==
                                      270)
                              ? (1 / controller.value.aspectRatio)
                              : controller.value.aspectRatio,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CameraPreview(controller),
                              CustomPaint(
                                painter: ObstacleOverlayPainter(
                                  obstacles: _detectedObstacles,
                                  lensCovered: _lensCovered,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Top-left engine badge
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _usingCustomModel
                                ? 'ML Kit + TFLite (631 lớp) • ${_detectedObstacles.length} vật'
                                : 'ML Kit Object Stream • ${_detectedObstacles.length} vật',
                            style: const TextStyle(
                              color: Color(0xFF5EEAD4),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      // Top-right camera controls
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Row(
                          children: [
                            if (_cameras.length > 1)
                              _CameraCircleButton(
                                icon: Icons.cameraswitch,
                                tooltip: 'Đổi Camera Trước / Sau',
                                onPressed: _switchCamera,
                              ),
                            const SizedBox(width: 6),
                            _CameraCircleButton(
                              icon: _isPaused ? Icons.play_arrow : Icons.pause,
                              tooltip: _isPaused ? 'Quét tiếp' : 'Tạm dừng',
                              onPressed: () {
                                setState(() => _isPaused = !_isPaused);
                                if (_isPaused) {
                                  widget.hapticService.stopAll();
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        // Bottom live obstacle summary bar
        _ObstacleStatusCard(
          hazard: activeHazard,
          obstacle: _primaryObstacle,
          isPaused: _isPaused,
        ),
      ],
    );
  }

  Widget _buildSimulationView() {
    final hazard = _simLensCovered
        ? HazardLevel.lensCovered
        : _simAnalyzer.classifyHazard(_simDistance);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: hazard.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: hazard.color, width: 2),
            ),
            child: Column(
              children: [
                Text(
                  _simLensCovered
                      ? 'ỐNG KÍNH BỊ CHE'
                      : '${_simDistance.toStringAsFixed(1)} m',
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w900,
                    color: hazard.color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _simLensCovered
                      ? 'Phát xung gõ kép nhắc người dùng bỏ tay khỏi camera'
                      : '${hazard.label} • ${_simZone.label} • ${_simZone.avoidanceHint}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Slider(
                  value: _simDistance,
                  min: 0.3,
                  max: 4.5,
                  divisions: 42,
                  activeColor: hazard.color,
                  label: '${_simDistance.toStringAsFixed(1)} m',
                  onChanged: _simLensCovered
                      ? null
                      : (v) => _applySimulation(distance: v),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('0.3 m (Rất gần)', style: TextStyle(fontSize: 11.5)),
                    Text('1.0 m', style: TextStyle(fontSize: 11.5)),
                    Text('2.5 m', style: TextStyle(fontSize: 11.5)),
                    Text('4.5 m (Thoáng)', style: TextStyle(fontSize: 11.5)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Chọn nhanh kịch bản khoảng cách',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _PresetDistanceButton(
                label: '0.6m • Nguy hiểm',
                color: HazardLevel.critical.color,
                onTap: () =>
                    _applySimulation(distance: 0.6, lensCovered: false),
              ),
              _PresetDistanceButton(
                label: '1.6m • Cảnh báo',
                color: HazardLevel.medium.color,
                onTap: () =>
                    _applySimulation(distance: 1.6, lensCovered: false),
              ),
              _PresetDistanceButton(
                label: '3.0m • Từ xa',
                color: HazardLevel.far.color,
                onTap: () =>
                    _applySimulation(distance: 3.0, lensCovered: false),
              ),
              _PresetDistanceButton(
                label: '4.2m • Thoáng (Ngắt)',
                color: HazardLevel.clear.color,
                onTap: () =>
                    _applySimulation(distance: 4.2, lensCovered: false),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Vị trí vật cản theo 3 làn lối đi',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          const SizedBox(height: 8),
          SegmentedButton<ObstacleZone>(
            segments: const [
              ButtonSegment(value: ObstacleZone.left, label: Text('Bên trái')),
              ButtonSegment(
                value: ObstacleZone.center,
                label: Text('Chính diện'),
              ),
              ButtonSegment(value: ObstacleZone.right, label: Text('Bên phải')),
            ],
            selected: {_simZone},
            onSelectionChanged: (s) => _applySimulation(zone: s.first),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _simLensCovered,
            onChanged: (v) => _applySimulation(lensCovered: v),
            title: const Text(
              'Giả lập ngón tay che ống kính Camera',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            subtitle: const Text(
              'Kích hoạt nhịp gõ kép cảnh báo che khuất tầm nhìn AI',
              style: TextStyle(fontSize: 12),
            ),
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

class _CameraCircleButton extends StatelessWidget {
  const _CameraCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.65),
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, color: Colors.white, size: 20),
        onPressed: onPressed,
      ),
    );
  }
}

class _PresetDistanceButton extends StatelessWidget {
  const _PresetDistanceButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

class _ObstacleStatusCard extends StatelessWidget {
  const _ObstacleStatusCard({
    required this.hazard,
    required this.obstacle,
    required this.isPaused,
  });

  final HazardLevel hazard;
  final DetectedObstacle? obstacle;
  final bool isPaused;

  @override
  Widget build(BuildContext context) {
    final String headline;
    final String detail;

    if (isPaused) {
      headline = 'Đã tạm dừng quét Camera';
      detail = 'Bấm nút Play góc trên phải để tiếp tục nhận diện vật cản';
    } else if (hazard == HazardLevel.lensCovered) {
      headline = '⚠️ ỐNG KÍNH BỊ CHE KHUẤT!';
      detail = 'Bỏ ngón tay hoặc vật cản sát mắt camera để tiếp tục dẫn đường';
    } else if (obstacle == null) {
      headline = '✅ Đường phía trước thông thoáng';
      detail = 'Không có vật cản trong vùng < 3.5m • Motor đã ngắt rung';
    } else {
      headline =
          '${obstacle!.displayLabel} • ${obstacle!.distanceMeters.toStringAsFixed(1)} m (${obstacle!.zone.label})';
      detail = '${hazard.label} — ${obstacle!.zone.avoidanceHint}';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: hazard.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hazard.color, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            hazard == HazardLevel.clear
                ? Icons.check_circle
                : Icons.warning_amber_rounded,
            color: hazard.color,
            size: 30,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: hazard == HazardLevel.clear
                        ? const Color(0xFF065F46)
                        : hazard.color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws 3-lane walking corridor guides, colored obstacle bounding boxes, and covered-lens banner.
class ObstacleOverlayPainter extends CustomPainter {
  const ObstacleOverlayPainter({
    required this.obstacles,
    required this.lensCovered,
  });

  final List<DetectedObstacle> obstacles;
  final bool lensCovered;

  @override
  void paint(Canvas canvas, Size size) {
    // 3-corridor subtle guides at x = 0.35 and x = 0.65
    final lanePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(size.width * 0.35, 0),
      Offset(size.width * 0.35, size.height),
      lanePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.65, 0),
      Offset(size.width * 0.65, size.height),
      lanePaint,
    );

    if (lensCovered) {
      final coverPaint = Paint()..color = const Color(0xCC991B1B);
      canvas.drawRect(Offset.zero & size, coverPaint);
      final tp = TextPainter(
        text: const TextSpan(
          text: '⚠️ ỐNG KÍNH CAMERA BỊ CHE!\nVui lòng bỏ tay khỏi camera',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width - 32);
      tp.paint(
        canvas,
        Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2),
      );
      return;
    }

    for (final obs in obstacles) {
      final rect = Rect.fromLTRB(
        obs.normalizedBox.left * size.width,
        obs.normalizedBox.top * size.height,
        obs.normalizedBox.right * size.width,
        obs.normalizedBox.bottom * size.height,
      );

      final boxPaint = Paint()
        ..color = obs.hazardLevel.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = obs.hazardLevel == HazardLevel.critical ? 3.5 : 2.5;

      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        boxPaint,
      );

      final tagText =
          '${obs.displayLabel} • ${obs.distanceMeters.toStringAsFixed(1)}m';
      final tp = TextPainter(
        text: TextSpan(
          text: tagText,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width - 16);

      final tagY = (rect.top - tp.height - 6).clamp(4.0, size.height - 24.0);
      final tagX = rect.left.clamp(4.0, size.width - tp.width - 14.0);
      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(tagX, tagY, tp.width + 10, tp.height + 4),
        const Radius.circular(6),
      );
      canvas.drawRRect(bgRect, Paint()..color = obs.hazardLevel.color);
      tp.paint(canvas, Offset(tagX + 5, tagY + 2));
    }
  }

  @override
  bool shouldRepaint(covariant ObstacleOverlayPainter oldDelegate) =>
      oldDelegate.obstacles != obstacles ||
      oldDelegate.lensCovered != lensCovered;
}
