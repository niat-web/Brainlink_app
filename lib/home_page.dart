import 'package:flutter/material.dart';
import 'brainlink_service.dart';
import 'device_info_page.dart';
import 'instructor_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final BrainLinkService _brainLinkService = BrainLinkService();
  final List<BrainLinkDevice> _devices = [];
  final List<BrainLinkDevice> _historyDevices = [];
  final Map<String, String> _connectionStatus = {};
  bool _isScanning = false;
  bool _hasPermissions = false;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _setupListeners();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final history = await _brainLinkService.getDeviceHistory();
    setState(() {
      _historyDevices.clear();
      _historyDevices.addAll(history);
    });
  }

  Future<void> _checkPermissions() async {
    final hasPerms = await _brainLinkService.hasPermissions();
    setState(() {
      _hasPermissions = hasPerms;
    });
    if (!hasPerms) {
      await _brainLinkService.requestPermissions();
      final hasPermsAfter = await _brainLinkService.hasPermissions();
      setState(() {
        _hasPermissions = hasPermsAfter;
      });
    }
  }

  void _setupListeners() {
    _brainLinkService.deviceFoundStream.listen((device) {
      setState(() {
        if (!_devices.any((d) => d.mac == device.mac)) {
          _devices.add(device);
        }
      });
    });

    _brainLinkService.connectionStatusStream.listen((status) {
      final mac = status['mac'] as String?;
      final statusStr = status['status'] as String?;
      if (mac != null && statusStr != null) {
        setState(() {
          _connectionStatus[mac] = statusStr;
        });
        
        if (statusStr == 'connected') {
          // Find device from either scanned devices or history
          BrainLinkDevice? device;
          try {
            device = _devices.firstWhere((d) => d.mac == mac);
          } catch (e) {
            try {
              device = _historyDevices.firstWhere((d) => d.mac == mac);
            } catch (e) {
              // Device not found in either list
              device = null;
            }
          }
          
          if (device != null) {
            // Create a non-nullable reference for use in the closure
            final connectedDevice = device;
            
            // Save to history
            _brainLinkService.saveDeviceToHistory(connectedDevice);
            _loadHistory();
            
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => DeviceInfoPage(
                  device: connectedDevice,
                  brainLinkService: _brainLinkService,
                ),
              ),
            );
          }
        }
      }
    });

    _brainLinkService.scanStatusStream.listen((status) {
      setState(() {
        _isScanning = status == 'started';
      });
    });
  }

  Future<void> _startScan() async {
    if (!_hasPermissions) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please grant Bluetooth and Location permissions'),
        ),
      );
      await _brainLinkService.requestPermissions();
      return;
    }

    setState(() {
      _devices.clear();
      _connectionStatus.clear();
    });
    await _brainLinkService.startScan();
  }

  Future<void> _stopScan() async {
    await _brainLinkService.stopScan();
  }

  Future<void> _connectDevice(BrainLinkDevice device) async {
    await _brainLinkService.connectDevice(device.mac, device.name, device.isBle);
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear History'),
        content: const Text('Are you sure you want to clear all device history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _brainLinkService.clearDeviceHistory();
      _loadHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('History cleared')),
        );
      }
    }
  }

  Future<void> _removeFromHistory(String mac) async {
    await _brainLinkService.removeDeviceFromHistory(mac);
    _loadHistory();
  }

  @override
  void dispose() {
    _brainLinkService.dispose();
    super.dispose();
  }

  Widget _buildDeviceCard(BrainLinkDevice device, {bool isHistory = false}) {
    final status = _connectionStatus[device.mac] ?? '';
    final isConnecting = status == 'connecting';
    final isConnected = status == 'connected';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isConnected
              ? Colors.green
              : isConnecting
                  ? Colors.orange
                  : isHistory
                      ? Colors.purple
                      : Colors.blue,
          child: Icon(
            device.isBle ? Icons.bluetooth : Icons.bluetooth_connected,
            color: Colors.white,
          ),
        ),
        title: Text(
          device.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MAC: ${device.mac}'),
            Text(
              device.isBle ? 'BLE 4.0' : 'Classic 3.0',
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            if (status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Status: $status',
                  style: TextStyle(
                    fontSize: 12,
                    color: isConnected
                        ? Colors.green
                        : isConnecting
                            ? Colors.orange
                            : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isHistory)
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: () => _removeFromHistory(device.mac),
                color: Colors.red,
                tooltip: 'Remove from history',
              ),
            if (isConnecting)
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              ElevatedButton(
                onPressed: isConnected ? null : () => _connectDevice(device),
                child: const Text('Connect'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BrainLink Devices'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: 'Instructor',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const InstructorPage()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                if (!_hasPermissions)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.orange[100],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.orange),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning, color: Colors.orange),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Bluetooth and Location permissions are required',
                            style: TextStyle(color: Colors.black87),
                          ),
                        ),
                        TextButton(
                          onPressed: _checkPermissions,
                          child: const Text('Grant'),
                        ),
                      ],
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isScanning ? _stopScan : _startScan,
                    icon: Icon(_isScanning ? Icons.stop : Icons.bluetooth_searching),
                    label: Text(_isScanning ? 'Stop Scan' : 'Start Scan'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      backgroundColor: _isScanning ? Colors.red : Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_isScanning)
            const Padding(
              padding: EdgeInsets.all(8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('Scanning for devices...'),
                ],
              ),
            ),
          Expanded(
            child: DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  TabBar(
                    labelColor: Theme.of(context).colorScheme.primary,
                    tabs: [
                      Tab(
                        icon: const Icon(Icons.bluetooth_searching),
                        text: 'Scan (${_devices.length})',
                      ),
                      Tab(
                        icon: const Icon(Icons.history),
                        text: 'History (${_historyDevices.length})',
                      ),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Scanned Devices Tab
                        _devices.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.bluetooth_disabled,
                                      size: 64,
                                      color: Colors.grey[400],
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No devices found',
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Tap "Start Scan" to find BrainLink devices',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.grey[500],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                itemCount: _devices.length,
                                itemBuilder: (context, index) {
                                  return _buildDeviceCard(_devices[index]);
                                },
                              ),
                        // History Tab
                        _historyDevices.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.history,
                                      size: 64,
                                      color: Colors.grey[400],
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No device history',
                                      style: TextStyle(
                                        fontSize: 18,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Previously connected devices will appear here',
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: Colors.grey[500],
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        TextButton.icon(
                                          onPressed: _clearHistory,
                                          icon: const Icon(Icons.delete_sweep, size: 18),
                                          label: const Text('Clear All'),
                                          style: TextButton.styleFrom(
                                            foregroundColor: Colors.red,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: ListView.builder(
                                      itemCount: _historyDevices.length,
                                      itemBuilder: (context, index) {
                                        return _buildDeviceCard(
                                          _historyDevices[index],
                                          isHistory: true,
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

