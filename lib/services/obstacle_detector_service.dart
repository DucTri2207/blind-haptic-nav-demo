import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:path_provider/path_provider.dart';

import 'package:blind_haptic_nav_demo/models/obstacle_reading.dart';

/// On-device ML Kit + TFLite multi-object obstacle detector for live camera streams.
class ObstacleDetectorService {
  ObstacleDetectorService({ObstacleAnalyzer? analyzer})
    : _analyzer = analyzer ?? ObstacleAnalyzer();

  static const String _bundledModelAsset = 'assets/ml/object_labeler.tflite';
  static const Map<DeviceOrientation, int> _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  final ObstacleAnalyzer _analyzer;
  ObjectDetector? _detector;
  bool _usingCustomModel = false;
  bool _initialized = false;
  int _consecutiveDarkFrames = 0;
  bool _lensCovered = false;

  bool get usingCustomModel => _usingCustomModel;
  bool get initialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;

    try {
      final localPath = await _prepareBundledTfliteModel();
      _detector = ObjectDetector(
        options: LocalObjectDetectorOptions(
          mode: DetectionMode.stream,
          modelPath: localPath,
          classifyObjects: true,
          multipleObjects: true,
          confidenceThreshold: 0.45,
          maximumLabelsPerObject: 3,
        ),
      );
      _usingCustomModel = true;
    } catch (_) {
      // Fallback to ML Kit's built-in on-device detector if custom asset fails.
      _detector = ObjectDetector(
        options: ObjectDetectorOptions(
          mode: DetectionMode.stream,
          classifyObjects: true,
          multipleObjects: true,
        ),
      );
      _usingCustomModel = false;
    }
    _initialized = true;
  }

  Future<String> _prepareBundledTfliteModel() async {
    final dir = await getApplicationSupportDirectory();
    final targetFile = File('${dir.path}/ml/object_labeler.tflite');
    if (await targetFile.exists() && await targetFile.length() > 100000) {
      return targetFile.path;
    }
    await targetFile.parent.create(recursive: true);
    final data = await rootBundle.load(_bundledModelAsset);
    await targetFile.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    return targetFile.path;
  }

  /// Processes a single [CameraImage] frame, checking lens obstruction and detecting obstacles.
  Future<ObstacleFrameResult?> processCameraFrame({
    required CameraImage image,
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  }) async {
    if (!_initialized || _detector == null || image.planes.isEmpty) {
      return null;
    }

    // 1. Real-time lens obstruction check on NV21 Y-plane luminance.
    final yBytes = image.planes.first.bytes;
    final lumStats = _analyzer.computeLuminanceStats(yBytes);
    if (_analyzer.isFrameCovered(yBytes)) {
      _consecutiveDarkFrames++;
      if (_consecutiveDarkFrames >= 3) {
        _lensCovered = true;
      }
    } else if (_analyzer.isFrameClearlyUncovered(yBytes)) {
      _consecutiveDarkFrames = 0;
      _lensCovered = false;
    }

    if (_lensCovered) {
      return ObstacleFrameResult(
        obstacles: const [],
        primaryObstacle: null,
        lensCovered: true,
        meanLuminance: lumStats.mean,
        usingCustomModel: _usingCustomModel,
      );
    }

    // 2. Build InputImage with accurate sensor + device orientation compensation.
    final built = _buildInputImage(image, camera, deviceOrientation);
    if (built == null) return null;

    final objects = await _detector!.processImage(built.inputImage);

    // 3. Map bounding boxes into upright normalized [0..1] preview coordinates.
    final rotated =
        built.rotation == InputImageRotation.rotation90deg ||
        built.rotation == InputImageRotation.rotation270deg;
    final uprightW = (rotated ? image.height : image.width).toDouble();
    final uprightH = (rotated ? image.width : image.height).toDouble();
    final mirrorX = camera.lensDirection == CameraLensDirection.front;

    final rawDetections =
        <({int? trackingId, Rect normalizedBox, String label, double confidence})>[];

    for (final obj in objects) {
      final box = obj.boundingBox;
      var normLeft = (box.left / uprightW).clamp(0.0, 1.0);
      var normRight = (box.right / uprightW).clamp(0.0, 1.0);
      final normTop = (box.top / uprightH).clamp(0.0, 1.0);
      final normBottom = (box.bottom / uprightH).clamp(0.0, 1.0);

      if (mirrorX) {
        final mirroredLeft = 1.0 - normRight;
        final mirroredRight = 1.0 - normLeft;
        normLeft = mirroredLeft;
        normRight = mirroredRight;
      }

      if (normRight <= normLeft || normBottom <= normTop) continue;

      final bestLabel = obj.labels.isNotEmpty
          ? (obj.labels.toList()
              ..sort((a, b) => b.confidence.compareTo(a.confidence)))
            .first
          : null;

      rawDetections.add((
        trackingId: obj.trackingId,
        normalizedBox: Rect.fromLTRB(normLeft, normTop, normRight, normBottom),
        label: bestLabel?.text ?? '',
        confidence: bestLabel?.confidence ?? 0.0,
      ));
    }

    final obstacles = _analyzer.analyzeDetections(rawDetections);
    final primary = _analyzer.selectPrimaryHazard(obstacles);

    return ObstacleFrameResult(
      obstacles: obstacles,
      primaryObstacle: primary,
      lensCovered: false,
      meanLuminance: lumStats.mean,
      usingCustomModel: _usingCustomModel,
    );
  }

  ({InputImage inputImage, InputImageRotation rotation})? _buildInputImage(
    CameraImage image,
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) {
    final sensorOrientation = camera.sensorOrientation;
    InputImageRotation? rotation;

    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (Platform.isAndroid) {
      var comp = _orientations[deviceOrientation];
      if (comp == null) return null;
      if (camera.lensDirection == CameraLensDirection.front) {
        comp = (sensorOrientation + comp) % 360;
      } else {
        comp = (sensorOrientation - comp + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(comp);
    }
    if (rotation == null) return null;

    final format =
        InputImageFormatValue.fromRawValue(image.format.raw) ??
        (Platform.isAndroid
            ? InputImageFormat.nv21
            : InputImageFormat.bgra8888);

    final Uint8List bytes;
    if (image.planes.length == 1) {
      bytes = image.planes.first.bytes;
    } else {
      final allBytes = WriteBuffer();
      for (final plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      bytes = allBytes.done().buffer.asUint8List();
    }

    final inputImage = InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
    return (inputImage: inputImage, rotation: rotation);
  }

  void resetTracking() {
    _consecutiveDarkFrames = 0;
    _lensCovered = false;
    _analyzer.resetTracking();
  }

  Future<void> dispose() async {
    final detector = _detector;
    _detector = null;
    _initialized = false;
    if (detector != null) {
      await detector.close();
    }
  }
}
