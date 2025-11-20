import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BrainLinkDevice {
  final String name;
  final String mac;
  final bool isBle;

  BrainLinkDevice({
    required this.name,
    required this.mac,
    required this.isBle,
  });

  factory BrainLinkDevice.fromMap(Map<dynamic, dynamic> map) {
    return BrainLinkDevice(
      name: (map['name'] as String?) ?? 'Unknown BrainLink',
      mac: (map['mac'] as String?) ?? '',
      isBle: map['isBle'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'mac': mac,
      'isBle': isBle,
    };
  }

  factory BrainLinkDevice.fromJson(Map<String, dynamic> json) {
    return BrainLinkDevice(
      name: json['name'] as String? ?? 'Unknown BrainLink',
      mac: json['mac'] as String? ?? '',
      isBle: json['isBle'] as bool? ?? true,
    );
  }
}

class BrainWaveData {
  final String mac;
  final int signal;
  final int attention;
  final int meditation;
  final int battery;
  final int heartRate;
  final int hrv; // Heart Rate Variability (calculated from RR intervals)
  final int temperature;
  final int delta;
  final int theta;
  final int lowAlpha;
  final int highAlpha;
  final int lowBeta;
  final int highBeta;
  final int lowGamma;
  final int middleGamma;
  final int appreciation;
  final int familiarity; // grind field from SDK

  BrainWaveData({
    required this.mac,
    required this.signal,
    required this.attention,
    required this.meditation,
    required this.battery,
    required this.heartRate,
    required this.hrv,
    required this.temperature,
    required this.delta,
    required this.theta,
    required this.lowAlpha,
    required this.highAlpha,
    required this.lowBeta,
    required this.highBeta,
    required this.lowGamma,
    required this.middleGamma,
    required this.appreciation,
    required this.familiarity,
  });

  factory BrainWaveData.fromMap(Map<dynamic, dynamic> map) {
    return BrainWaveData(
      mac: map['mac'] as String? ?? '',
      signal: _toInt(map['signal']),
      attention: _toInt(map['attention']),
      meditation: _toInt(map['meditation']),
      battery: _toInt(map['battery']),
      heartRate: _toInt(map['heartRate']),
      hrv: _toInt(map['hrv']),
      temperature: _toInt(map['temperature']),
      delta: _toInt(map['delta']),
      theta: _toInt(map['theta']),
      lowAlpha: _toInt(map['lowAlpha']),
      highAlpha: _toInt(map['highAlpha']),
      lowBeta: _toInt(map['lowBeta']),
      highBeta: _toInt(map['highBeta']),
      lowGamma: _toInt(map['lowGamma']),
      middleGamma: _toInt(map['middleGamma']),
      appreciation: _toInt(map['appreciation']),
      familiarity: _toInt(map['familiarity']),
    );
  }

  static int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return 0;
  }
}

class GravityData {
  final String mac;
  final int pitch; // X axis
  final int yaw;   // Y axis
  final int roll;  // Z axis

  GravityData({
    required this.mac,
    required this.pitch,
    required this.yaw,
    required this.roll,
  });

  factory GravityData.fromMap(Map<dynamic, dynamic> map) {
    return GravityData(
      mac: map['mac'] as String? ?? '',
      pitch: _toInt(map['pitch']),
      yaw: _toInt(map['yaw']),
      roll: _toInt(map['roll']),
    );
  }

  static int _toInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is double) return value.toInt();
    return 0;
  }
}

class BrainLinkService {
  static const MethodChannel _channel = MethodChannel('brainlink_poc/bluetooth');
  static const EventChannel _dataChannel = EventChannel('brainlink_poc/bluetooth_data');
  static const EventChannel _connectionChannel = EventChannel('brainlink_poc/bluetooth_connection');
  static const EventChannel _scanChannel = EventChannel('brainlink_poc/bluetooth_scan');

  final _deviceFoundController = StreamController<BrainLinkDevice>.broadcast();
  final _connectionStatusController = StreamController<Map<String, dynamic>>.broadcast();
  final _brainWaveDataController = StreamController<BrainWaveData>.broadcast();
  final _gravityDataController = StreamController<GravityData>.broadcast();
  final _scanStatusController = StreamController<String>.broadcast();




  Stream<BrainLinkDevice> get deviceFoundStream => _deviceFoundController.stream;
  Stream<Map<String, dynamic>> get connectionStatusStream => _connectionStatusController.stream;
  Stream<BrainWaveData> get brainWaveDataStream => _brainWaveDataController.stream;
  Stream<GravityData> get gravityDataStream => _gravityDataController.stream;
  Stream<String> get scanStatusStream => _scanStatusController.stream;

  BrainLinkService() {

  


    // Listen to scan channel
    _scanChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final type = event['type'] as String?;
        if (type == 'deviceFound') {
          _deviceFoundController.add(BrainLinkDevice.fromMap(event));
        } else if (type == 'scanFinished') {
          _scanStatusController.add('stopped');
        }
      }
    });

    // Listen to connection channel
    _connectionChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        _connectionStatusController.add(Map<String, dynamic>.from(event));
      }
    });

    // Listen to data channel
    _dataChannel.receiveBroadcastStream().listen((event) {
      if (event is Map) {
        final type = event['type'] as String?;
        if (type == 'brainWaveData') {
            print("ATTN: ${event['attention']} | MED: ${event['meditation']}");
          _brainWaveDataController.add(BrainWaveData.fromMap(event));
        } else if (type == 'gravityData') {
          _gravityDataController.add(GravityData.fromMap(event));
        }
      }
    });
  }

  Future<bool> hasPermissions() async {
    try {
      final result = await _channel.invokeMethod('hasPermissions');
      return result as bool;
    } catch (e) {
      return false;
    }
  }

  Future<void> requestPermissions() async {
    try {
      await _channel.invokeMethod('requestPermissions');
    } catch (e) {
      print('Error requesting permissions: $e');
    }
  }

  Future<void> startScan() async {
    try {
      await _channel.invokeMethod('startScan');
      _scanStatusController.add('started');
    } catch (e) {
      print('Error starting scan: $e');
    }
  }

  Future<void> stopScan() async {
    try {
      await _channel.invokeMethod('stopScan');
    } catch (e) {
      print('Error stopping scan: $e');
    }
  }

  Future<void> connectDevice(String mac, String name, bool isBle) async {
    try {
      await _channel.invokeMethod('connectDevice', {
        'mac': mac,
        'name': name,
        'isBle': isBle,
      });
    } catch (e) {
      print('Error connecting device: $e');
    }
  }

  Future<void> disconnectDevice(String mac) async {
    try {
      await _channel.invokeMethod('disconnectDevice', {'mac': mac});
    } catch (e) {
      print('Error disconnecting device: $e');
    }
  }

  Future<List<BrainLinkDevice>> getConnectedDevices() async {
    try {
      final result = await _channel.invokeMethod('getConnectedDevices');
      if (result is List) {
        return result.map((e) => BrainLinkDevice.fromMap(e as Map)).toList();
      }
      return [];
    } catch (e) {
      print('Error getting connected devices: $e');
      return [];
    }
  }

  // Device History Management
  static const String _historyKey = 'brainlink_device_history';
  static const int _maxHistorySize = 10;

  Future<void> saveDeviceToHistory(BrainLinkDevice device) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = await getDeviceHistory();
      
      // Remove if already exists (to update timestamp/position)
      history.removeWhere((d) => d.mac == device.mac);
      
      // Add to beginning
      history.insert(0, device);
      
      // Keep only last N devices
      if (history.length > _maxHistorySize) {
        history.removeRange(_maxHistorySize, history.length);
      }
      
      // Save to preferences
      final jsonList = history.map((d) => d.toJson()).toList();
      await prefs.setString(_historyKey, jsonEncode(jsonList));
    } catch (e) {
      print('Error saving device to history: $e');
    }
  }

  Future<List<BrainLinkDevice>> getDeviceHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_historyKey);
      
      if (jsonString == null || jsonString.isEmpty) {
        return [];
      }
      
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => BrainLinkDevice.fromJson(json as Map<String, dynamic>)).toList();
    } catch (e) {
      print('Error getting device history: $e');
      return [];
    }
  }

  Future<void> clearDeviceHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_historyKey);
    } catch (e) {
      print('Error clearing device history: $e');
    }
  }

  Future<void> removeDeviceFromHistory(String mac) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = await getDeviceHistory();
      
      history.removeWhere((d) => d.mac == mac);
      
      final jsonList = history.map((d) => d.toJson()).toList();
      await prefs.setString(_historyKey, jsonEncode(jsonList));
    } catch (e) {
      print('Error removing device from history: $e');
    }
  }

  void dispose() {
    _deviceFoundController.close();
    _connectionStatusController.close();
    _brainWaveDataController.close();
    _gravityDataController.close();
    _scanStatusController.close();
  }
}
