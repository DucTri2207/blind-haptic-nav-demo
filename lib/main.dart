import 'package:material_ui/material_ui.dart';

import 'package:blind_haptic_nav_demo/screens/camera_obstacle_tab.dart';
import 'package:blind_haptic_nav_demo/screens/haptic_compass_tab.dart';
import 'package:blind_haptic_nav_demo/screens/navigation_sos_tab.dart';
import 'package:blind_haptic_nav_demo/services/haptic_nav_service.dart';
import 'package:blind_haptic_nav_demo/widgets/haptic_waveform_hud.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BlindHapticNavApp());
}

class BlindHapticNavApp extends StatelessWidget {
  const BlindHapticNavApp({
    super.key,
    this.hapticService,
    this.enableLiveCamera = true,
  });

  final HapticNavService? hapticService;
  final bool enableLiveCamera;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Haptic Blind Nav Demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          primary: const Color(0xFF0F766E),
          secondary: const Color(0xFFF97316),
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      ),
      home: DemoShellScreen(
        hapticService: hapticService,
        enableLiveCamera: enableLiveCamera,
      ),
    );
  }
}

class DemoShellScreen extends StatefulWidget {
  const DemoShellScreen({
    super.key,
    this.hapticService,
    this.enableLiveCamera = true,
  });

  final HapticNavService? hapticService;
  final bool enableLiveCamera;

  @override
  State<DemoShellScreen> createState() => _DemoShellScreenState();
}

class _DemoShellScreenState extends State<DemoShellScreen> {
  late final HapticNavService _hapticService;
  late final bool _ownsService;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.hapticService == null;
    _hapticService = widget.hapticService ?? HapticNavService();
    _hapticService.init();
  }

  @override
  void dispose() {
    if (_ownsService) {
      _hapticService.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          HapticWaveformHud(service: _hapticService),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: [
                CameraObstacleTab(
                  hapticService: _hapticService,
                  isActiveTab: _selectedIndex == 0,
                  enableLiveCamera: widget.enableLiveCamera,
                ),
                NavigationSosTab(hapticService: _hapticService),
                HapticCompassTab(
                  hapticService: _hapticService,
                  isActiveTab: _selectedIndex == 2,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          if (index != _selectedIndex) {
            setState(() => _selectedIndex = index);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.radar_outlined),
            selectedIcon: Icon(Icons.radar),
            label: 'Camera Vật Cản',
          ),
          NavigationDestination(
            icon: Icon(Icons.navigation_outlined),
            selectedIcon: Icon(Icons.navigation),
            label: 'Dẫn Đường & SOS',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'La Bàn 360°',
          ),
        ],
      ),
    );
  }
}
