import 'dart:math' as math;
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';

/// Horizontal spatial corridor relative to the blind user's walking path.
enum ObstacleZone {
  left,
  center,
  right;

  String get label => switch (this) {
    ObstacleZone.left => 'Bên trái',
    ObstacleZone.center => 'Chính diện',
    ObstacleZone.right => 'Bên phải',
  };

  String get avoidanceHint => switch (this) {
    ObstacleZone.left => 'Né sang phải ➡️',
    ObstacleZone.center => 'Dừng / Lùi lại ⚠️',
    ObstacleZone.right => 'Né sang trái ⬅️',
  };
}

/// Proximity / safety hazard tiers driving haptic feedback patterns.
enum HazardLevel {
  clear,
  far,
  medium,
  lensCovered,
  critical;

  int get urgency => switch (this) {
    HazardLevel.clear => 0,
    HazardLevel.far => 1,
    HazardLevel.medium => 2,
    HazardLevel.lensCovered => 3,
    HazardLevel.critical => 4,
  };

  String get label => switch (this) {
    HazardLevel.clear => 'Đường thoáng',
    HazardLevel.far => 'Vật cản ở xa',
    HazardLevel.medium => 'Cảnh báo gần',
    HazardLevel.lensCovered => 'Ống kính bị che!',
    HazardLevel.critical => 'NGUY HIỂM SÁT GẦN!',
  };

  String get rangeHint => switch (this) {
    HazardLevel.clear => '> 3.5 m • An toàn',
    HazardLevel.far => '2.5 – 3.5 m • Rung nhắc nhẹ',
    HazardLevel.medium => '1.0 – 2.5 m • Rung cảnh báo',
    HazardLevel.lensCovered => 'Bỏ tay khỏi camera',
    HazardLevel.critical => '< 1.0 m • Rung tối đa 255',
  };

  Color get color => switch (this) {
    HazardLevel.clear => const Color(0xFF10B981),
    HazardLevel.far => const Color(0xFF06B6D4),
    HazardLevel.medium => const Color(0xFFF59E0B),
    HazardLevel.lensCovered => const Color(0xFFEF4444),
    HazardLevel.critical => const Color(0xFFDC2626),
  };
}

/// A single obstacle detected by on-device ML Kit + TFLite in normalized `[0, 1]` preview space.
class DetectedObstacle {
  const DetectedObstacle({
    required this.trackingId,
    required this.normalizedBox,
    required this.rawLabel,
    required this.displayLabel,
    required this.confidence,
    required this.distanceMeters,
    required this.zone,
    required this.hazardLevel,
  });

  final int? trackingId;
  final Rect normalizedBox;
  final String rawLabel;
  final String displayLabel;
  final double confidence;
  final double distanceMeters;
  final ObstacleZone zone;
  final HazardLevel hazardLevel;
}

/// Result returned for each analyzed camera frame.
class ObstacleFrameResult {
  const ObstacleFrameResult({
    required this.obstacles,
    required this.primaryObstacle,
    required this.lensCovered,
    required this.meanLuminance,
    required this.usingCustomModel,
  });

  final List<DetectedObstacle> obstacles;
  final DetectedObstacle? primaryObstacle;
  final bool lensCovered;
  final double meanLuminance;
  final bool usingCustomModel;

  HazardLevel get effectiveHazard {
    if (lensCovered) return HazardLevel.lensCovered;
    return primaryObstacle?.hazardLevel ?? HazardLevel.clear;
  }
}

/// Pure-Dart obstacle distance, corridor zone, and covered-lens analyzer.
class ObstacleAnalyzer {
  static const double _smoothingAlpha = 0.45;
  final Map<int, double> _smoothedDistances = {};

  /// Translates common ML Kit / TFLite English labels to natural Vietnamese.
  static String translateLabel(String rawLabel) {
    final normalized = rawLabel.trim().toLowerCase();
    if (normalized.isEmpty) return 'Vật cản';

    for (final entry in _labelDictionary.entries) {
      if (normalized == entry.key || normalized.contains(entry.key)) {
        return entry.value;
      }
    }
    return rawLabel.trim();
  }

  static const Map<String, String> _labelDictionary = {
    'person': 'Người',
    'human': 'Người',
    'face': 'Người',
    'man': 'Người',
    'woman': 'Người',
    'chair': 'Ghế',
    'stool': 'Ghế đẩu',
    'bench': 'Ghế dài',
    'couch': 'Ghế sofa',
    'sofa': 'Ghế sofa',
    'table': 'Bàn',
    'desk': 'Bàn làm việc',
    'car': 'Ô tô',
    'automobile': 'Ô tô',
    'vehicle': 'Phương tiện',
    'truck': 'Xe tải',
    'bus': 'Xe buýt',
    'motorcycle': 'Xe máy',
    'motorbike': 'Xe máy',
    'scooter': 'Xe tay ga',
    'bicycle': 'Xe đạp',
    'bike': 'Xe đạp',
    'door': 'Cửa',
    'stair': 'Cầu thang',
    'wall': 'Tường',
    'pillar': 'Cột / Trụ',
    'pole': 'Cột / Trụ',
    'tree': 'Cây cối',
    'plant': 'Chậu cây',
    'bottle': 'Chai / Lọ',
    'cup': 'Cốc / Ly',
    'mug': 'Cốc / Ly',
    'laptop': 'Laptop',
    'computer': 'Máy tính',
    'monitor': 'Màn hình',
    'television': 'TV / Màn hình',
    'keyboard': 'Bàn phím',
    'mouse': 'Chuột máy tính',
    'phone': 'Điện thoại',
    'telephone': 'Điện thoại',
    'backpack': 'Ba lô',
    'bag': 'Túi xách',
    'suitcase': 'Vali',
    'box': 'Thùng / Hộp',
    'cabinet': 'Tủ',
    'shelf': 'Kệ / Giá',
    'bed': 'Giường',
    'fan': 'Quạt',
    'dog': 'Chó',
    'cat': 'Mèo',
    'book': 'Sách',
    'home good': 'Đồ gia dụng',
    'fashion good': 'Đồ cá nhân',
    'food': 'Đồ ăn / Thức uống',
    'place': 'Vật thể cố định',
  };

  /// Estimates monocular obstacle distance (meters) from normalized upright box size.
  double estimateDistanceMeters(Rect normalizedBox) {
    final normW = normalizedBox.width.clamp(0.0, 1.0);
    final normH = normalizedBox.height.clamp(0.0, 1.0);
    final effectiveSize = math.max(normH, 0.85 * math.sqrt(normW * normH));
    if (effectiveSize < 0.11) {
      return 4.5;
    }
    return (0.55 / effectiveSize).clamp(0.35, 4.50);
  }

  /// Classifies horizontal zone from normalized box center X in `[0, 1]`.
  ObstacleZone classifyZone(Rect normalizedBox) {
    final centerX = normalizedBox.center.dx;
    if (centerX < 0.35) return ObstacleZone.left;
    if (centerX > 0.65) return ObstacleZone.right;
    return ObstacleZone.center;
  }

  /// Maps distance in meters to discrete safety hazard level.
  HazardLevel classifyHazard(double distanceMeters) {
    if (distanceMeters < 1.0) return HazardLevel.critical;
    if (distanceMeters < 2.5) return HazardLevel.medium;
    if (distanceMeters <= 3.5) return HazardLevel.far;
    return HazardLevel.clear;
  }

  /// Evaluates raw normalized detections, applies per-track smoothing, and builds [DetectedObstacle]s.
  List<DetectedObstacle> analyzeDetections(
    List<({int? trackingId, Rect normalizedBox, String label, double confidence})>
    rawDetections,
  ) {
    final activeIds = <int>{};
    final result = <DetectedObstacle>[];

    for (final raw in rawDetections) {
      var dist = estimateDistanceMeters(raw.normalizedBox);
      final trackId = raw.trackingId;
      if (trackId != null) {
        activeIds.add(trackId);
        final prev = _smoothedDistances[trackId];
        if (prev != null) {
          dist = _smoothingAlpha * dist + (1.0 - _smoothingAlpha) * prev;
        }
        _smoothedDistances[trackId] = dist;
      }

      final zone = classifyZone(raw.normalizedBox);
      final hazard = classifyHazard(dist);
      result.add(
        DetectedObstacle(
          trackingId: trackId,
          normalizedBox: raw.normalizedBox,
          rawLabel: raw.label,
          displayLabel: translateLabel(raw.label),
          confidence: raw.confidence,
          distanceMeters: dist,
          zone: zone,
          hazardLevel: hazard,
        ),
      );
    }

    _smoothedDistances.removeWhere((id, _) => !activeIds.contains(id));
    return result;
  }

  /// Selects the most urgent obstacle, prioritizing obstacles directly in the center corridor.
  DetectedObstacle? selectPrimaryHazard(List<DetectedObstacle> obstacles) {
    DetectedObstacle? best;
    double bestRank = double.infinity;

    for (final obs in obstacles) {
      if (obs.hazardLevel == HazardLevel.clear) continue;
      final cx = obs.normalizedBox.center.dx;
      final inCorridor = cx >= 0.22 && cx <= 0.78;
      final rankDist = inCorridor ? obs.distanceMeters : obs.distanceMeters * 1.25;
      if (rankDist < bestRank) {
        bestRank = rankDist;
        best = obs;
      }
    }
    return best;
  }

  /// Samples luminance bytes (NV21 Y-plane) to return `(mean, stdDev)`.
  ({double mean, double stdDev}) computeLuminanceStats(Uint8List yPlaneBytes) {
    if (yPlaneBytes.isEmpty) {
      return (mean: 128.0, stdDev: 50.0);
    }
    final step = math.max(1, yPlaneBytes.length ~/ 200);
    var count = 0;
    var sum = 0.0;
    var sumSq = 0.0;
    for (var i = 0; i < yPlaneBytes.length; i += step) {
      final v = yPlaneBytes[i].toDouble();
      sum += v;
      sumSq += v * v;
      count++;
    }
    if (count == 0) return (mean: 128.0, stdDev: 50.0);
    final mean = sum / count;
    final variance = math.max(0.0, (sumSq / count) - (mean * mean));
    return (mean: mean, stdDev: math.sqrt(variance));
  }

  /// Returns `true` when the camera frame is uniformly pitch-dark (lens blocked by hand/pocket).
  bool isFrameCovered(Uint8List yPlaneBytes) {
    final stats = computeLuminanceStats(yPlaneBytes);
    return stats.mean < 20.0 && stats.stdDev < 9.0;
  }

  /// Hysteresis check to exit lens-covered state cleanly.
  bool isFrameClearlyUncovered(Uint8List yPlaneBytes) {
    final stats = computeLuminanceStats(yPlaneBytes);
    return stats.mean >= 26.0 || stats.stdDev >= 12.0;
  }

  void resetTracking() => _smoothedDistances.clear();
}
