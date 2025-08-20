import 'dart:async';
import 'dart:math' as math;
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:proximity_sensor/proximity_sensor.dart';
import 'package:device_info_plus/device_info_plus.dart';
// import 'package:ambient_light/ambient_light.dart'; // Uncomment if you have this package configured
import 'package:web_socket_channel/web_socket_channel.dart';

void main() {
  runApp(const FireflyApp());
}

// THEME: "Minimalist Instrument Panel"
const Color kAccentColor = Color(0xFF39FF14); // Neon Green
const Color kCardBackgroundColor = Color(0xFF121212);
const Color kTextColor = Colors.white;
const Color kSubtleTextColor = Colors.white70;

class FireflyApp extends StatelessWidget {
  const FireflyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Firefly',
      theme: ThemeData(
        primaryColor: kAccentColor,
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.black, // Pure black background
        fontFamily: 'RobotoMono', // A good monospace font for a tech feel
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: kTextColor),
          bodyMedium: TextStyle(color: kSubtleTextColor),
          headlineSmall: TextStyle(color: kAccentColor, fontWeight: FontWeight.bold),
          titleMedium: TextStyle(color: kTextColor, fontWeight: FontWeight.bold),
        ),
      ),
      home: const SensorHomePage(),
    );
  }
}

class SensorHomePage extends StatefulWidget {
  const SensorHomePage({super.key});

  @override
  State<SensorHomePage> createState() => _SensorHomePageState();
}

class _SensorHomePageState extends State<SensorHomePage>
    with TickerProviderStateMixin {
  // State Variables
  String brand = '', model = '', processor = '', storage = '';
  double accelX = 0, accelY = 0, accelZ = 0;
  double gyroX = 0, gyroY = 0, gyroZ = 0;
  double magX = 0, magY = 0, magZ = 0;
  double proximity = 0;
  double compass = 0;
  double _previousCompass = 0;
  int light = 0;
  double _accelMagnitude = 0;
  double _gyroMagnitude = 0;
  double _magMagnitude = 0;

  // Calibration Offsets
  double _gyroOffsetX = 0, _gyroOffsetY = 0, _gyroOffsetZ = 0;

  // WebSocket
  WebSocketChannel? _channel;
  bool _isConnected = false;
  Timer? _transmissionTimer;

  // --- UPDATED: Predictions & Interpretations ---
  String _motionPrediction = "Stationary";
  String _compassPrediction = "N/A";
  String _deviceOrientation = "Unknown";
  bool _isLightSensorAvailable = false;

  // Animations
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  
  // Stream Subscriptions
  StreamSubscription<AccelerometerEvent>? _accelSub;
  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<MagnetometerEvent>? _magSub;
  StreamSubscription<int>? _proximitySub;
  StreamSubscription<CompassEvent>? _compassSub;
  StreamSubscription<int>? _lightSub;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(duration: const Duration(seconds: 1), vsync: this);
    _fadeAnimation = CurvedAnimation(parent: _fadeController, curve: Curves.easeInOut);
    _fadeController.forward();

    _initDeviceInfo();
    _startSensors();
    _connectWebSocket();
  }

  // --- Core Methods (WebSocket, DeviceInfo, Sensors) ---

  void _connectWebSocket() async {
    try {
      _channel = WebSocketChannel.connect(Uri.parse('ws://192.168.1.100:8080/sensors'));
      if (!mounted) return;
      setState(() => _isConnected = true);
      _channel!.stream.listen(
        (data) {},
        onError: (error) => _reconnectWebSocket(),
        onDone: () => _reconnectWebSocket(),
      );
      _startDataTransmission();
    } catch (e) {
      _reconnectWebSocket();
    }
  }

  void _reconnectWebSocket() async {
    if (mounted) setState(() => _isConnected = false);
    await Future.delayed(const Duration(seconds: 3));
    if (mounted) _connectWebSocket();
  }

  void _startDataTransmission() {
    _transmissionTimer?.cancel();
    _transmissionTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) => _sendSensorData());
  }

  void _sendSensorData() { /* ... unchanged ... */ }

  Future<void> _initDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    if (mounted) {
      final androidInfo = await deviceInfo.androidInfo;
      setState(() { 
        brand = androidInfo.brand.toUpperCase(); 
        model = androidInfo.model; 
        processor = androidInfo.hardware; 
        storage = 'N/A'; 
      });
    }
  }

  void _startSensors() {
    _accelSub = accelerometerEvents.listen((event) {
      if (mounted) setState(() {
        accelX = event.x; accelY = event.y; accelZ = event.z;
        _accelMagnitude = math.sqrt(accelX * accelX + accelY * accelY + accelZ * accelZ);
        // Update interpretations that depend on accelerometer
        _updateInterpretations();
      });
    });

    _gyroSub = gyroscopeEvents.listen((event) {
      if (mounted) setState(() {
        gyroX = event.x - _gyroOffsetX; 
        gyroY = event.y - _gyroOffsetY; 
        gyroZ = event.z - _gyroOffsetZ;
        _gyroMagnitude = math.sqrt(gyroX * gyroX + gyroY * gyroY + gyroZ * gyroZ);
        // Update interpretations that depend on gyroscope
        _updateInterpretations();
      });
    });

    _magSub = magnetometerEvents.listen((event) { 
      if (mounted) setState(() {
        magX = event.x; magY = event.y; magZ = event.z;
        _magMagnitude = math.sqrt(magX * magX + magY * magY + magZ * magZ);
      }); 
    });

    _compassSub = FlutterCompass.events?.listen((event) {
      if (mounted) setState(() { 
        _previousCompass = compass; 
        compass = event.heading ?? 0;
        _compassPrediction = _getCompassDirection(compass);
      }); 
    });
    
    _proximitySub = ProximitySensor.events.listen((event) { 
      if (mounted) setState(() => proximity = event.toDouble());
    });
  }
  
  void _calibrateGyroscope() { /* ... unchanged ... */ }

  // --- NEW: Central Interpretation Logic ---
  void _updateInterpretations() {
    // Motion Prediction
    if (_accelMagnitude > 18) _motionPrediction = "Vigorous Shake";
    else if (_gyroMagnitude > 0.5) _motionPrediction = "In Motion";
    else if (_accelMagnitude > 9.7 && _accelMagnitude < 9.9) _motionPrediction = "Stationary";
    else if (_accelMagnitude < 1.5) _motionPrediction = "Freefall";
    else _motionPrediction = "Gentle Movement";
    
    // Orientation Prediction (only when relatively still)
    if (_motionPrediction == "Stationary") {
      if (accelZ.abs() > 9.5) {
        _deviceOrientation = accelZ > 0 ? "Laying Flat (Face Up)" : "Laying Flat (Face Down)";
      } else if (accelY.abs() > 9.5) {
        _deviceOrientation = accelY > 0 ? "Upright" : "Upright (Upside Down)";
      } else if (accelX.abs() > 9.5) {
        _deviceOrientation = accelX > 0 ? "On Left Side" : "On Right Side";
      }
    } else {
      _deviceOrientation = "In Motion";
    }
  }

  String _getCompassDirection(double h) { /* ... unchanged, returns "North", "Northeast" etc ... */
    if (h >= 337.5 || h < 22.5) return "North";
    if (h >= 22.5 && h < 67.5) return "Northeast";
    if (h >= 67.5 && h < 112.5) return "East";
    if (h >= 112.5 && h < 157.5) return "Southeast";
    if (h >= 157.5 && h < 202.5) return "South";
    if (h >= 202.5 && h < 247.5) return "Southwest";
    if (h >= 247.5 && h < 292.5) return "West";
    if (h >= 292.5 && h < 337.5) return "Northwest";
    return "N/A";
  }

  @override
  void dispose() { /* ... unchanged ... */ }

  // --- UI Build Methods ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              title: const Text('FIREFLY :: SENSOR HUB'),
              centerTitle: true,
              backgroundColor: Colors.black,
              pinned: true,
              titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(letterSpacing: 4),
            ),
            SliverToBoxAdapter(child: _buildDeviceInfoCard()),
            // NEW: Interpretation Card
            SliverToBoxAdapter(child: _buildInterpretationCard()),
            SliverPadding(
              padding: const EdgeInsets.all(8.0),
              sliver: SliverGrid.count(
                crossAxisCount: 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 0.9,
                children: [
                  _buildSensorCard(title: 'Accelerometer', icon: Icons.speed_rounded, content: _buildXYZContent(labels: ['X', 'Y', 'Z'], values: [accelX, accelY, accelZ], maxVal: 20)),
                  _buildSensorCard(title: 'Gyroscope', icon: Icons.replay_rounded, content: _buildGyroscopeVisualizer(), actions: [TextButton(onPressed: _calibrateGyroscope, child: const Text('Calibrate'))]),
                  // UPDATED: Using new magnetometer visualizer
                  _buildSensorCard(title: 'Magnetometer', icon: Icons.explore_outlined, content: _buildMagnetometerVisualizer()),
                  _buildSensorCard(title: 'Compass', icon: Icons.navigation_rounded, content: _buildCompassVisualizer()),
                  _buildSensorCard(title: 'Proximity', icon: Icons.sensors_rounded, content: _buildProximityVisualizer()),
                  _buildSensorCard(title: 'Light', icon: Icons.lightbulb_outline_rounded, content: const Center(child: Text("N/A", style: TextStyle(color: kSubtleTextColor)))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardBase({required Widget child}) { /* ... unchanged ... */ 
    return Container(
      decoration: BoxDecoration(
        color: kCardBackgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: kAccentColor.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(color: kAccentColor.withOpacity(0.2), blurRadius: 8, spreadRadius: 1),
        ],
      ),
      child: child,
    );
  }

  Widget _buildSensorCard({required String title, required IconData icon, required Widget content, List<Widget>? actions}) {
    return _buildCardBase(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: kAccentColor, size: 16),
                const SizedBox(width: 8),
                // UPDATED: Reduced font size
                Text(title.toUpperCase(), style: const TextStyle(color: kAccentColor, fontWeight: FontWeight.bold, letterSpacing: 1, fontSize: 12)),
              ],
            ),
            const Divider(color: kSubtleTextColor, height: 16),
            Expanded(child: content),
            if (actions != null) ...[
              Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceInfoCard() { /* ... unchanged ... */ 
      return Padding(
      padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 0), // No bottom padding
      child: _buildCardBase(
        child: IntrinsicHeight(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildInfoColumn('Brand', brand),
              const VerticalDivider(color: kSubtleTextColor, indent: 8, endIndent: 8),
              _buildInfoColumn('Model', model),
              const VerticalDivider(color: kSubtleTextColor, indent: 8, endIndent: 8),
              _buildInfoColumn('Processor', processor),
            ],
          ),
        ),
      ),
    );
  }
  
  // --- NEW: Interpretation Card Widget ---
  Widget _buildInterpretationCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8.0, 8.0, 8.0, 0),
      child: _buildCardBase(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ANALYSIS', style: const TextStyle(color: kAccentColor, fontWeight: FontWeight.bold, letterSpacing: 1, fontSize: 12)),
              const Divider(color: kSubtleTextColor, height: 16),
              _buildInterpretationRow(Icons.track_changes_rounded, 'Status', _motionPrediction),
              _buildInterpretationRow(Icons.screen_rotation_rounded, 'Orientation', _deviceOrientation),
              _buildInterpretationRow(Icons.explore_rounded, 'Pointing', _compassPrediction),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInterpretationRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Icon(icon, color: kSubtleTextColor, size: 16),
          const SizedBox(width: 8),
          Text(label, style: const TextStyle(color: kSubtleTextColor)),
          const Spacer(),
          Text(value, style: const TextStyle(color: kTextColor, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }


  Widget _buildInfoColumn(String label, String value) { /* ... unchanged ... */ 
      return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: Column(
        children: [
          Text(label.toUpperCase(), style: const TextStyle(color: kSubtleTextColor, fontSize: 10, letterSpacing: 1)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(color: kTextColor, fontSize: 14, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildXYZContent({required List<String> labels, required List<double> values, required double maxVal}) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: List.generate(3, (index) {
        return Column(
          children: [
            Row(
              children: [
                Text(labels[index], style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    values[index].toStringAsFixed(1), 
                    style: const TextStyle(fontFamily: 'RobotoMono'),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _buildMidPointProgressBar(value: values[index], max: maxVal),
          ],
        );
      }),
    );
  }

  Widget _buildMidPointProgressBar({required double value, required double max}) { /* ... Corrected logic from previous step ... */ 
      return LayoutBuilder(builder: (context, constraints) {
      final barWidth = constraints.maxWidth;
      final normalizedValue = (value / max).clamp(-1.0, 1.0);

      final valueBar = Container(
        width: normalizedValue.abs() * (barWidth / 2),
        height: 6,
        decoration: BoxDecoration(
          color: kAccentColor,
          borderRadius: BorderRadius.circular(4),
          boxShadow: [BoxShadow(color: kAccentColor.withOpacity(0.5), blurRadius: 4)],
        ),
      );

      return SizedBox(
        height: 10,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(height: 2, color: kSubtleTextColor.withOpacity(0.3)),
            Container(width: 2, height: 10, color: kSubtleTextColor.withOpacity(0.5)),
            if (normalizedValue >= 0)
              Positioned(left: barWidth / 2, child: valueBar)
            else
              Positioned(right: barWidth / 2, child: valueBar),
          ],
        ),
      );
    });
  }

  Widget _buildGyroscopeVisualizer() { /* ... unchanged ... */ 
      return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _buildGyroRing('X-Axis', gyroX),
        _buildGyroRing('Y-Axis', gyroY),
        _buildGyroRing('Z-Axis', gyroZ),
      ],
    );
  }
  
  Widget _buildGyroRing(String label, double value) {
    const double maxRate = 5; // rad/s
    return Row(
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: kSubtleTextColor)),
        const SizedBox(width: 8),
        Expanded(
          child: _buildMidPointProgressBar(value: value, max: maxRate),
        ),
      ],
    );
  }

  // --- NEW: Magnetometer Visualization ---
  Widget _buildMagnetometerVisualizer() {
    return Column(
      children: [
        Expanded(
          flex: 3,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: math.atan2(magY, magX)),
            duration: const Duration(milliseconds: 200),
            builder: (context, angle, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: kSubtleTextColor.withOpacity(0.5), width: 1),
                    ),
                  ),
                  Transform.rotate(
                    angle: angle,
                    child: const Icon(Icons.arrow_right_alt_rounded, color: kAccentColor, size: 40),
                  ),
                ],
              );
            },
          ),
        ),
        const Spacer(),
        Text(
          "Field Strength: ${_magMagnitude.toStringAsFixed(1)} µT",
          style: const TextStyle(fontSize: 10, color: kSubtleTextColor),
        ),
        LinearProgressIndicator(
          value: (_magMagnitude / 150).clamp(0.0, 1.0),
          backgroundColor: kSubtleTextColor.withOpacity(0.2),
          color: kAccentColor,
        ),
      ],
    );
  }
  
  Widget _buildCompassVisualizer() { /* ... unchanged ... */ 
      return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _previousCompass, end: compass),
      duration: const Duration(milliseconds: 500),
      builder: (context, value, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: kSubtleTextColor.withOpacity(0.5), width: 1),
              ),
            ),
            // Needle
            Transform.rotate(
              angle: (value * math.pi / 180) * -1,
              child: SizedBox(
                height: double.infinity,
                child: Column(
                  children: [
                    const Icon(Icons.arrow_drop_up, color: kAccentColor, size: 40),
                    const Spacer(),
                    Icon(Icons.arrow_drop_down, color: kSubtleTextColor.withOpacity(0.7), size: 40),
                  ],
                ),
              ),
            ),
            // Center text
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
              child: Text("${value.round()}°", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildProximityVisualizer() { /* ... unchanged ... */ 
      final isNear = proximity == 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isNear ? kAccentColor.withOpacity(0.3) : kSubtleTextColor.withOpacity(0.1),
        border: Border.all(color: isNear ? kAccentColor : kSubtleTextColor, width: 2),
        boxShadow: isNear ? [BoxShadow(color: kAccentColor, blurRadius: 20, spreadRadius: 5)] : [],
      ),
      child: Center(
        child: Icon(
          Icons.sensors,
          color: isNear ? kAccentColor : kSubtleTextColor,
          size: 50,
        ),
      ),
    );
  }
}