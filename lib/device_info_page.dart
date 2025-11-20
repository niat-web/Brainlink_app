import 'package:brainlink_poc/instructor_page.dart';
import 'package:brainlink_poc/sms_service.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:collection';
import 'brainlink_service.dart';
import 'gemini_service.dart';
import 'notification_service.dart';

class DeviceInfoPage extends StatefulWidget {
  final BrainLinkDevice device;
  final BrainLinkService brainLinkService;

  const DeviceInfoPage({
    super.key,
    required this.device,
    required this.brainLinkService,
  });

  @override
  State<DeviceInfoPage> createState() => _DeviceInfoPageState();
}

class _DeviceInfoPageState extends State<DeviceInfoPage> {
  BrainWaveData? _latestData;
  GravityData? _latestGravity;
  bool _isConnected = true;


  final GeminiService _geminiService = GeminiService();
  final NotificationService _notificationService = NotificationService();
  DateTime? _lastAnalysisTime; // to avoid calling LLM too frequently
  
  // Data history for graphs (last 20 points)
  final Queue<double> _attentionHistory = Queue();
  final Queue<double> _meditationHistory = Queue();
  final Queue<double> _mentalEffortHistory = Queue();
  final Queue<double> _heartbeatHistory = Queue();
  final Queue<double> _hrvHistory = Queue();
  final Queue<double> _appreciationHistory = Queue();
  final Queue<double> _familiarityHistory = Queue();
  final Queue<double> _pitchHistory = Queue();
  final Queue<double> _yawHistory = Queue();
  final Queue<double> _rollHistory = Queue();
  final int _maxDataPoints = 20;

  @override
  void initState() {
    super.initState();
    _setupListeners();
  }

  void _setupListeners() {
    
   widget.brainLinkService.brainWaveDataStream.listen((data) async {
      if (data.mac == widget.device.mac) {
        print(
          "EEG DATA → Attention: ${data.attention}, Meditation: ${data.meditation}",
        );

        setState(() {
          _latestData = data;

          // Update attention history
          _attentionHistory.add(data.attention.toDouble());
          if (_attentionHistory.length > _maxDataPoints) {
            _attentionHistory.removeFirst();
          }

          // Update meditation history
          _meditationHistory.add(data.meditation.toDouble());
          if (_meditationHistory.length > _maxDataPoints) {
            _meditationHistory.removeFirst();
          }

          // Calculate mental effort
          double mentalEffort = (data.attention + data.meditation) / 2.0;
          _mentalEffortHistory.add(mentalEffort);
          if (_mentalEffortHistory.length > _maxDataPoints) {
            _mentalEffortHistory.removeFirst();
          }

          // Heartbeat
          _heartbeatHistory.add(data.heartRate.toDouble());
          if (_heartbeatHistory.length > _maxDataPoints) {
            _heartbeatHistory.removeFirst();
          }

          // HRV
          _hrvHistory.add(data.hrv.toDouble());
          if (_hrvHistory.length > _maxDataPoints) {
            _hrvHistory.removeFirst();
          }

          // Appreciation
          _appreciationHistory.add(data.appreciation.toDouble());
          if (_appreciationHistory.length > _maxDataPoints) {
            _appreciationHistory.removeFirst();
          }

          // Familiarity
          _familiarityHistory.add(data.familiarity.toDouble());
          if (_familiarityHistory.length > _maxDataPoints) {
            _familiarityHistory.removeFirst();
          }
        });

        // AI analysis block
        _analyzeAndNotify(data);

        // ------------------- SMS LOGIC (Safe Add) -------------------
        try {
          final prefs = await SharedPreferences.getInstance();
          String parentMobile = prefs.getString("parent_mobile") ?? "";
          String instructorMobile = InstructorPage.instructorMobile;

          final sms = SmsService();

          // Attention Alert
          if (data.attention != null && data.attention > 60) {
            String msg =
                "Attention Alert: Student focus is high (${data.attention}). - BrainLink Monitoring";

            if (parentMobile.isNotEmpty) {
              sms.sendSms(mobile: parentMobile, message: msg);
            }
            sms.sendSms(mobile: instructorMobile, message: msg);

            print("** Attention SMS sent **");
          }

          // Meditation Alert
          if (data.meditation != null && data.meditation > 60) {
            String msg =
                "Meditation Alert: Student is in deep meditation (${data.meditation}). - BrainLink Monitoring";

            if (parentMobile.isNotEmpty) {
              sms.sendSms(mobile: parentMobile, message: msg);
            }
            sms.sendSms(mobile: instructorMobile, message: msg);

            print("** Meditation SMS sent **");
          }
        } catch (e) {
          print("SMS sending error: $e");
        }
        // -----------------------------------------------------------
      } // END if (data.mac == widget.device.mac)
    });

    // Listen to gravity data
    widget.brainLinkService.gravityDataStream.listen((data) {
      if (data.mac == widget.device.mac) {
        setState(() {
          _latestGravity = data;
          
          // Update pitch history
          _pitchHistory.add(data.pitch.toDouble());
          if (_pitchHistory.length > _maxDataPoints) {
            _pitchHistory.removeFirst();
          }
          
          // Update yaw history
          _yawHistory.add(data.yaw.toDouble());
          if (_yawHistory.length > _maxDataPoints) {
            _yawHistory.removeFirst();
          }
          
          // Update roll history
          _rollHistory.add(data.roll.toDouble());
          if (_rollHistory.length > _maxDataPoints) {
            _rollHistory.removeFirst();
          }
        });
      }
    });

    widget.brainLinkService.connectionStatusStream.listen((status) {
      final mac = status['mac'] as String?;
      final statusStr = status['status'] as String?;
      
      if (mac == widget.device.mac) {
        if (statusStr == 'disconnected' || statusStr == 'failed') {
          setState(() {
            _isConnected = false;
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Device disconnected: ${widget.device.name}'),
                backgroundColor: Colors.red,
              ),
            );
            Navigator.pop(context);
          }
        }
      }
    });
  }

    Future<void> _analyzeAndNotify(BrainWaveData data) async {
    final now = DateTime.now();
    // analyze at most once every 30 seconds
    if (_lastAnalysisTime != null &&
        now.difference(_lastAnalysisTime!) < const Duration(seconds: 30)) {
      return;
    }

    _lastAnalysisTime = now;

    try {
      final result = await _geminiService.analyzeBrainData(data);

      // Only notify if LLM thinks attention or meditation is relevant
      if (result.status == 'attention' || result.status == 'meditation') {
        await _notificationService.sendStatusToParentAndInstructor(
          status: result.status,
          message: result.message,
        );
      } else {
        // neutral – you can choose to ignore or still notify
        // print('Neutral state, skipping notification.');
      }
    } catch (e) {
      print('Error in LLM analysis / notification: $e');
    }
  }


  Future<void> _disconnect() async {
    await widget.brainLinkService.disconnectDevice(widget.device.mac);
  }

  Widget _buildCompactInfoCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 9,
                      color: Colors.grey[600],
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircularProgress(String label, int value, Color color) {
    return Expanded(
      child: Column(
        children: [
          SizedBox(
            width: 100,
            height: 100,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 100,
                  height: 100,
                  child: CircularProgressIndicator(
                    value: value / 100,
                    strokeWidth: 10,
                    backgroundColor: Colors.grey[300],
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value.toString(),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDualLineChart(String title, Queue<double> data1, Queue<double> data2, 
      String label1, String label2, Color color1, Color color2) {
    if (data1.isEmpty && data2.isEmpty) {
      return Card(
        elevation: 2,
        child: Container(
          height: 180,
          padding: const EdgeInsets.all(16),
          alignment: Alignment.center,
          child: Text(
            'Waiting for $title data...',
            style: TextStyle(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    List<FlSpot> spots1 = [];
    List<FlSpot> spots2 = [];
    int index = 0;
    for (var value in data1) {
      spots1.add(FlSpot(index.toDouble(), value));
      index++;
    }
    index = 0;
    for (var value in data2) {
      spots2.add(FlSpot(index.toDouble(), value));
      index++;
    }

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color1,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(label1, style: const TextStyle(fontSize: 10)),
                    const SizedBox(width: 12),
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: color2,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(label2, style: const TextStyle(fontSize: 10)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey[300]!,
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: 50,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(fontSize: 9),
                          );
                        },
                      ),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  minX: 0,
                  maxX: (_maxDataPoints - 1).toDouble(),
                  minY: 0,
                  maxY: 100,
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots1,
                      isCurved: true,
                      color: color1,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color1,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(show: false),
                    ),
                    LineChartBarData(
                      spots: spots2,
                      isCurved: true,
                      color: color2,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color2,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(show: false),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLineChart(String title, Queue<double> data, Color color) {
    if (data.isEmpty) {
      return Card(
        elevation: 2,
        child: Container(
          height: 180,
          padding: const EdgeInsets.all(16),
          alignment: Alignment.center,
          child: Text(
            'Waiting for $title data...',
            style: TextStyle(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    List<FlSpot> spots = [];
    int index = 0;
    for (var value in data) {
      spots.add(FlSpot(index.toDouble(), value));
      index++;
    }

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey[300]!,
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: 50,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(fontSize: 9),
                          );
                        },
                      ),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  minX: 0,
                  maxX: (_maxDataPoints - 1).toDouble(),
                  minY: 0,
                  maxY: 100,
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: color,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: color.withOpacity(0.2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDynamicLineChart(String title, Queue<double> data, Color color, {String? unit}) {
    if (data.isEmpty) {
      return Card(
        elevation: 2,
        child: Container(
          height: 180,
          padding: const EdgeInsets.all(16),
          alignment: Alignment.center,
          child: Text(
            'Waiting for $title data...',
            style: TextStyle(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    List<FlSpot> spots = [];
    int index = 0;
    for (var value in data) {
      spots.add(FlSpot(index.toDouble(), value));
      index++;
    }

    // Calculate dynamic min and max
    double minY = data.reduce((a, b) => a < b ? a : b);
    double maxY = data.reduce((a, b) => a > b ? a : b);
    
    // Add padding to the range
    double range = maxY - minY;
    if (range == 0) range = 10; // Avoid division by zero
    minY = (minY - range * 0.2).clamp(0, double.infinity);
    maxY = maxY + range * 0.2;
    
    // Calculate appropriate interval
    double interval = (maxY - minY) / 4;
    if (interval < 1) interval = 1;

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey[300]!,
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 35,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            unit != null ? '${value.toInt()}$unit' : value.toInt().toString(),
                            style: const TextStyle(fontSize: 9),
                          );
                        },
                      ),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  minX: 0,
                  maxX: (_maxDataPoints - 1).toDouble(),
                  minY: minY,
                  maxY: maxY,
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: true,
                      color: color,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(
                        show: true,
                        color: color.withOpacity(0.2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTripleLineChart(String title, Queue<double> data1, Queue<double> data2, Queue<double> data3,
      String label1, String label2, String label3, Color color1, Color color2, Color color3) {
    if (data1.isEmpty && data2.isEmpty && data3.isEmpty) {
      return Card(
        elevation: 2,
        child: Container(
          height: 180,
          padding: const EdgeInsets.all(16),
          alignment: Alignment.center,
          child: Text(
            'Waiting for $title data...',
            style: TextStyle(color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    List<FlSpot> spots1 = [];
    List<FlSpot> spots2 = [];
    List<FlSpot> spots3 = [];
    int index = 0;
    for (var value in data1) {
      spots1.add(FlSpot(index.toDouble(), value));
      index++;
    }
    index = 0;
    for (var value in data2) {
      spots2.add(FlSpot(index.toDouble(), value));
      index++;
    }
    index = 0;
    for (var value in data3) {
      spots3.add(FlSpot(index.toDouble(), value));
      index++;
    }

    // Find min and max for dynamic scaling
    double minY = 0;
    double maxY = 100;
    if (data1.isNotEmpty || data2.isNotEmpty || data3.isNotEmpty) {
      List<double> allValues = [...data1, ...data2, ...data3];
      if (allValues.isNotEmpty) {
        minY = allValues.reduce((a, b) => a < b ? a : b);
        maxY = allValues.reduce((a, b) => a > b ? a : b);
        // Add some padding
        double range = maxY - minY;
        minY = minY - range * 0.1;
        maxY = maxY + range * 0.1;
      }
    }

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color1,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(label1, style: const TextStyle(fontSize: 10)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color2,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(label2, style: const TextStyle(fontSize: 10)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: color3,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(label3, style: const TextStyle(fontSize: 10)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 120,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(
                        color: Colors.grey[300]!,
                        strokeWidth: 1,
                      );
                    },
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(fontSize: 9),
                          );
                        },
                      ),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  minX: 0,
                  maxX: (_maxDataPoints - 1).toDouble(),
                  minY: minY,
                  maxY: maxY,
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots1,
                      isCurved: true,
                      color: color1,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color1,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(show: false),
                    ),
                    LineChartBarData(
                      spots: spots2,
                      isCurved: true,
                      color: color2,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color2,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(show: false),
                    ),
                    LineChartBarData(
                      spots: spots3,
                      isCurved: true,
                      color: color3,
                      barWidth: 2,
                      isStrokeCapRound: true,
                      dotData: FlDotData(
                        show: true,
                        getDotPainter: (spot, percent, barData, index) {
                          return FlDotCirclePainter(
                            radius: 3,
                            color: color3,
                            strokeWidth: 1,
                            strokeColor: Colors.white,
                          );
                        },
                      ),
                      belowBarData: BarAreaData(show: false),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBandValuesGrid() {
    if (_latestData == null) return const SizedBox.shrink();

    final bands = [
      {'name': 'Delta', 'value': _latestData!.delta, 'color': Colors.indigo},
      {'name': 'Theta', 'value': _latestData!.theta, 'color': Colors.blue},
      {'name': 'L-Alpha', 'value': _latestData!.lowAlpha, 'color': Colors.cyan},
      {'name': 'H-Alpha', 'value': _latestData!.highAlpha, 'color': Colors.teal},
      {'name': 'L-Beta', 'value': _latestData!.lowBeta, 'color': Colors.green},
      {'name': 'H-Beta', 'value': _latestData!.highBeta, 'color': Colors.lime},
      {'name': 'L-Gamma', 'value': _latestData!.lowGamma, 'color': Colors.orange},
      {'name': 'M-Gamma', 'value': _latestData!.middleGamma, 'color': Colors.deepOrange},
    ];

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: LayoutBuilder(
              builder: (context, constraints) {
                // Calculate responsive column count
                int crossAxisCount = 4;
                if (constraints.maxWidth < 400) {
                  crossAxisCount = 3;
                }
                if (constraints.maxWidth < 300) {
                  crossAxisCount = 2;
                }
                
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    childAspectRatio: 1.3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: bands.length,
                  itemBuilder: (context, index) {
                    final band = bands[index];
                    return Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: (band['color'] as Color).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (band['color'] as Color).withOpacity(0.3),
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              band['name'] as String,
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${band['value']}',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
      ),
    );
  }

  String _getSignalQuality(int signal) {
    if (signal == 0) return 'Excellent';
    if (signal < 50) return 'Good';
    if (signal < 100) return 'Fair';
    if (signal < 200) return 'Poor';
    return 'Not Worn';
  }

  String _getSignalDescription(int signal) {
    if (signal == 0) return 'Device is properly worn';
    if (signal < 50) return 'Good contact with skin';
    if (signal < 100) return 'Adjust device position';
    if (signal < 200) return 'Poor contact - adjust device';
    return 'Device not worn or poor contact';
  }

  Color _getSignalColor(int signal) {
    if (signal == 0) return Colors.green;
    if (signal < 50) return Colors.lightGreen;
    if (signal < 100) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device.name),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.bluetooth_disabled),
            onPressed: _disconnect,
            tooltip: 'Disconnect',
          ),
        ],
      ),
      body: _latestData == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      'Waiting for data from ${widget.device.name}...',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.grey[600],
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Make sure the device is properly worn',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[500],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Compact status indicators
                  Row(
                    children: [
                      _buildCompactInfoCard(
                        'Battery',
                        '${_latestData!.battery}%',
                        Icons.battery_charging_full,
                        Colors.green,
                      ),
                      const SizedBox(width: 8),
                      _buildCompactInfoCard(
                        'Signal',
                        _getSignalQuality(_latestData!.signal),
                        Icons.signal_cellular_alt,
                        _getSignalColor(_latestData!.signal),
                      ),
                      const SizedBox(width: 8),
                      _buildCompactInfoCard(
                        'Temp',
                        '${_latestData!.temperature}°C',
                        Icons.thermostat,
                        Colors.orange,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Signal Warning
                  if (_latestData!.signal >= 200)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.orange[100],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.orange, width: 2),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning, color: Colors.orange, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Device Not Properly Worn',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _getSignalDescription(_latestData!.signal),
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                  // 1. Mental States
                  const Text(
                    'Mental States',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _buildCircularProgress(
                        'Attention',
                        _latestData!.attention,
                        Colors.blue,
                      ),
                      const SizedBox(width: 16),
                      _buildCircularProgress(
                        'Meditation',
                        _latestData!.meditation,
                        Colors.purple,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 2. Real-Time Analysis
                  const Text(
                    'Real-Time Analysis',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildDualLineChart(
                    'Attention & Meditation',
                    _attentionHistory,
                    _meditationHistory,
                    'Attention',
                    'Meditation',
                    Colors.blue,
                    Colors.purple,
                  ),
                  const SizedBox(height: 20),

                  // 3. Mental Effort
                  const Text(
                    'Mental Effort',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildLineChart(
                    'Mental Effort',
                    _mentalEffortHistory,
                    Colors.green,
                  ),
                  const SizedBox(height: 20),

                  // 4. Heartbeat
                  const Text(
                    'Heartbeat',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildDynamicLineChart(
                    'Heart Rate',
                    _heartbeatHistory,
                    Colors.red,
                    unit: ' bpm',
                  ),
                  const SizedBox(height: 20),

                  // 5. HRV
                  const Text(
                    'HRV (Heart Rate Variability)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildDynamicLineChart(
                    'HRV',
                    _hrvHistory,
                    Colors.pink,
                    unit: ' ms',
                  ),
                  const SizedBox(height: 20),

                  // 6. Head Movement
                  const Text(
                    'Head Movement',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_pitchHistory.isNotEmpty || _yawHistory.isNotEmpty || _rollHistory.isNotEmpty)
                    _buildTripleLineChart(
                      'Head Movement (Pitch, Yaw, Roll)',
                      _pitchHistory,
                      _yawHistory,
                      _rollHistory,
                      'Pitch',
                      'Yaw',
                      'Roll',
                      Colors.red,
                      Colors.green,
                      Colors.blue,
                    ),
                  const SizedBox(height: 20),

                  // 7. Brainwave Bands
                  const Text(
                    'Brainwave Bands',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildBandValuesGrid(),
                  const SizedBox(height: 20),

                  // 8. Familiarity
                  const Text(
                    'Familiarity',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildLineChart(
                    'Familiarity (Learning Progress)',
                    _familiarityHistory,
                    Colors.amber,
                  ),
                  const SizedBox(height: 20),

                  // 9. Appreciation
                  const Text(
                    'Appreciation',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildLineChart(
                    'Appreciation',
                    _appreciationHistory,
                    Colors.deepOrange,
                  ),
                  const SizedBox(height: 20),

                  // Disconnect Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _disconnect,
                      icon: const Icon(Icons.bluetooth_disabled),
                      label: const Text('Disconnect Device'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
    );
  }
}
