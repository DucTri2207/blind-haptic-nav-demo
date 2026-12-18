import 'package:material_ui/material_ui.dart';

import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';

/// Tab 2: High-contrast tactile navigation commands (Left/Right/Straight/Arrived/Lens/SOS Morse).
class NavigationSosTab extends StatefulWidget {
  const NavigationSosTab({super.key, required this.hapticService});

  final HapticNavService hapticService;

  @override
  State<NavigationSosTab> createState() => _NavigationSosTabState();
}

class _NavigationSosTabState extends State<NavigationSosTab>
    with SingleTickerProviderStateMixin {
  static const List<String> _sosSymbols = [
    '·',
    '·',
    '·',
    '—',
    '—',
    '—',
    '·',
    '·',
    '·',
  ];

  late final AnimationController _sosAnimController;

  @override
  void initState() {
    super.initState();
    _sosAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sosAnimController.dispose();
    super.dispose();
  }

  void _triggerSos() {
    widget.hapticService.triggerSosMorse();
    _sosAnimController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final activeSosIdx = widget.hapticService.activeSosSymbolIndex;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Điều hướng rẽ (Mã nhịp xúc giác)',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TactileActionCard(
                  icon: Icons.turn_left_rounded,
                  title: 'Rẽ Trái',
                  subtitle: '2 nhịp ngắn • Lực 210',
                  accentColor: const Color(0xFF0D9488),
                  onTap: widget.hapticService.triggerTurnLeft,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TactileActionCard(
                  icon: Icons.turn_right_rounded,
                  title: 'Rẽ Phải',
                  subtitle: '3 nhịp ngắn • Lực 210',
                  accentColor: const Color(0xFF2563EB),
                  onTap: widget.hapticService.triggerTurnRight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TactileActionCard(
                  icon: Icons.straight_rounded,
                  title: 'Đi Thẳng',
                  subtitle: '1 nhịp êm • Lực 120',
                  accentColor: const Color(0xFF059669),
                  onTap: widget.hapticService.triggerStraightConfirm,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _TactileActionCard(
                  icon: Icons.flag_rounded,
                  title: 'Đã Tới Đích',
                  subtitle: 'Xung tăng dần • 130→240',
                  accentColor: const Color(0xFF7C3AED),
                  onTap: widget.hapticService.triggerArrived,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TactileActionCard(
            icon: Icons.no_photography_outlined,
            title: 'Cảnh báo Tay che Ống kính Camera',
            subtitle: 'Nhịp gõ kép đứt quãng phân biệt với vật cản',
            accentColor: const Color(0xFFD97706),
            onTap: widget.hapticService.triggerLensCoveredAlert,
          ),
          const SizedBox(height: 16),
          // Emergency SOS Morse Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFDC2626), width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.sos_rounded, color: Color(0xFFDC2626), size: 30),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tín Hiệu Khẩn Cấp SOS Morse',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                          Text(
                            '3 ngắn (100ms) – 3 dài (300ms) – 3 ngắn (100ms) • Lực 255',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF7F1D1D),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // 9-symbol live Morse lamp bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < _sosSymbols.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 80),
                        width: _sosSymbols[i] == '—' ? 36 : 26,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: activeSosIdx == i
                              ? const Color(0xFFDC2626)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: activeSosIdx == i
                                ? const Color(0xFF991B1B)
                                : const Color(0xFFFCA5A5),
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          _sosSymbols[i],
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: activeSosIdx == i
                                ? Colors.white
                                : const Color(0xFFDC2626),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _triggerSos,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.campaign_rounded),
                  label: const Text(
                    'PHÁT RUNG SOS MORSE (... --- ...)',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TactileActionCard extends StatelessWidget {
  const _TactileActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accentColor.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accentColor.withValues(alpha: 0.45)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: accentColor, size: 32),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: Colors.black87),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
