package com.brainlink.brainlink_poc

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import com.boby.bluetoothconnect.LinkManager
import com.boby.bluetoothconnect.bean.BrainWave
import com.boby.bluetoothconnect.bean.Gravity
import com.boby.bluetoothconnect.callback.ScanCallBack
import com.boby.bluetoothconnect.classic.bean.BlueConnectDevice
import com.boby.bluetoothconnect.classic.listener.EEGPowerDataListener
import com.boby.bluetoothconnect.classic.listener.OnConnectListener

class MainActivity : FlutterActivity() {
    private val CHANNEL = "brainlink_poc/bluetooth"
    private val DATA_CHANNEL = "brainlink_poc/bluetooth_data"
    private val CONNECTION_CHANNEL = "brainlink_poc/bluetooth_connection"
    private val SCAN_CHANNEL = "brainlink_poc/bluetooth_scan"

    private var linkManager: LinkManager? = null
    private var dataEventSink: EventChannel.EventSink? = null
    private var connectionEventSink: EventChannel.EventSink? = null
    private var scanEventSink: EventChannel.EventSink? = null
    private var connectedDevice: BlueConnectDevice? = null
    private val scannedDevices = mutableListOf<BlueConnectDevice>()
    private var currentHRV: Int = 0 // Store current HRV value

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Method channel for SDK control
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermissions" -> {
                    requestPermissions()
                    result.success(null)
                }
                "hasPermissions" -> {
                    result.success(hasAllRequiredPermissions())
                }
                "startScan" -> {
                    initializeSDK()
                    startScan()
                    result.success(null)
                }
                "stopScan" -> {
                    stopScan()
                    result.success(null)
                }
                "connectDevice" -> {
                    val mac = call.argument<String>("mac")
                    val name = call.argument<String>("name")
                    val isBle = call.argument<Boolean>("isBle") ?: false
                    
                    if (mac != null && name != null) {
                        connectDevice(mac, name, isBle)
                        result.success(null)
                    } else {
                        result.error("INVALID_ARGS", "Missing device info", null)
                    }
                }
                "disconnectDevice" -> {
                    val mac = call.argument<String>("mac")
                    disconnectDevice()
                    result.success(null)
                }
                "getConnectedDevices" -> {
                    val devices = if (connectedDevice != null) {
                        listOf(mapOf(
                            "name" to connectedDevice!!.name,
                            "mac" to connectedDevice!!.address,
                            "isBle" to connectedDevice!!.isBleConnect
                        ))
                    } else {
                        emptyList()
                    }
                    result.success(devices)
                }
                else -> result.notImplemented()
            }
        }

        // Event channel for brainwave data
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, DATA_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    dataEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    dataEventSink = null
                }
            }
        )

        // Event channel for connection status
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, CONNECTION_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    connectionEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    connectionEventSink = null
                }
            }
        )

        // Event channel for scan results
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, SCAN_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    scanEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    scanEventSink = null
                }
            }
        )
    }

    private fun hasAllRequiredPermissions(): Boolean {
        val required = mutableListOf(
            Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.ACCESS_FINE_LOCATION
        )
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            required.add(Manifest.permission.BLUETOOTH_SCAN)
            required.add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        
        return required.all { permission ->
            checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun requestPermissions() {
        val required = mutableListOf(
            Manifest.permission.ACCESS_COARSE_LOCATION,
            Manifest.permission.ACCESS_FINE_LOCATION
        )
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            required.add(Manifest.permission.BLUETOOTH_SCAN)
            required.add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        
        ActivityCompat.requestPermissions(
            this,
            required.toTypedArray(),
            1001
        )
    }

    private fun initializeSDK() {
        if (linkManager != null) return
        
        linkManager = LinkManager.init(this)
        linkManager?.setDebug(true) // Enable debug logs to see what's happening
        
        // Set up listeners BEFORE any other configuration
        setupDataListener()
        setupConnectionListener()
        setupScanCallback()
        
        // Configure SDK
        linkManager?.setMaxConnectSize(1)
        linkManager?.setScanCount(3) // Number of scan attempts
        linkManager?.setWhiteList("BrainLink_Pro,BrainLink_pro,BrainLink Pro,BrainLink_Lite,BrainLink")
        
        android.util.Log.d("BrainLink", "SDK initialized successfully")
    }

    private fun setupDataListener() {
        linkManager?.setMultiEEGPowerDataListener(object : EEGPowerDataListener {
            override fun onBrainWavedata(mac: String?, brainWave: BrainWave?) {
                if (brainWave != null && mac != null) {
                    try {
                        val data = mapOf(
                            "type" to "brainWaveData",
                            "mac" to mac,
                            "signal" to brainWave.signal,
                            "attention" to brainWave.att,
                            "meditation" to brainWave.med,
                            "delta" to brainWave.delta,
                            "theta" to brainWave.theta,
                            "lowAlpha" to brainWave.lowAlpha,
                            "highAlpha" to brainWave.highAlpha,
                            "lowBeta" to brainWave.lowBeta,
                            "highBeta" to brainWave.highBeta,
                            "lowGamma" to brainWave.lowGamma,
                            "middleGamma" to brainWave.middleGamma,
                            "appreciation" to brainWave.ap,
                            "familiarity" to brainWave.grind,
                            "battery" to brainWave.batteryCapacity,
                            "heartRate" to brainWave.heartRate,
                            "hrv" to currentHRV,
                            "temperature" to brainWave.temperature
                        )
                        runOnUiThread {
                            dataEventSink?.success(data)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("BrainLink", "Error processing brainwave data", e)
                    }
                }
            }

            override fun onRawData(mac: String?, raw: Int) {
                // Raw data - not sending to Flutter for now
            }

            override fun onGravity(mac: String?, gravity: Gravity?) {
                if (gravity != null && mac != null) {
                    try {
                        val gravityData = mapOf(
                            "type" to "gravityData",
                            "mac" to mac,
                            "pitch" to gravity.X,  // X axis = Pitch
                            "yaw" to gravity.Y,    // Y axis = Yaw
                            "roll" to gravity.Z    // Z axis = Roll
                        )
                        runOnUiThread {
                            dataEventSink?.success(gravityData)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("BrainLink", "Error processing gravity data", e)
                    }
                }
            }

            override fun onRR(mac: String?, rr: ArrayList<Int>?, oxygen: Int) {
                // Calculate HRV from RR intervals using RMSSD method
                if (rr != null && rr.size > 1) {
                    try {
                        // Calculate RMSSD (Root Mean Square of Successive Differences)
                        // This is the standard HRV metric that gives values typically in 40-60 ms range
                        var sumSquaredDiffs = 0.0
                        for (i in 0 until rr.size - 1) {
                            val diff = rr[i + 1] - rr[i]
                            sumSquaredDiffs += diff * diff
                        }
                        val rmssd = kotlin.math.sqrt(sumSquaredDiffs / (rr.size - 1))
                        currentHRV = rmssd.toInt()
                        
                        android.util.Log.d("BrainLink", "HRV (RMSSD) calculated: $currentHRV ms from ${rr.size} RR intervals")
                    } catch (e: Exception) {
                        android.util.Log.e("BrainLink", "Error calculating HRV", e)
                    }
                }
            }
        })
    }

    private fun setupConnectionListener() {
        linkManager?.setOnConnectListener(object : OnConnectListener {
            override fun onConnectStart(device: BlueConnectDevice?) {
                device?.let {
                    android.util.Log.d("BrainLink", "Connection starting: ${it.name} (${it.address})")
                    sendConnectionEvent("connecting", it)
                }
            }

            override fun onConnectting(device: BlueConnectDevice?) {
                // Intermediate state - not sending
                device?.let {
                    android.util.Log.d("BrainLink", "Connecting: ${it.name}")
                }
            }

            override fun onConnectFailed(device: BlueConnectDevice?) {
                device?.let {
                    android.util.Log.e("BrainLink", "Connection failed: ${it.name}")
                    connectedDevice = null
                    sendConnectionEvent("failed", it)
                }
            }

            override fun onConnectSuccess(device: BlueConnectDevice?) {
                device?.let {
                    android.util.Log.i("BrainLink", "Connected successfully: ${it.name} (${it.address})")
                    android.util.Log.i("BrainLink", "Please ensure the device is properly worn on your head")
                    android.util.Log.i("BrainLink", "Signal should change from 200 to 0 when properly worn")
                    connectedDevice = it
                    sendConnectionEvent("connected", it)
                }
            }

            override fun onConnectionLost(device: BlueConnectDevice?) {
                device?.let {
                    android.util.Log.w("BrainLink", "Connection lost: ${it.name} - This may be due to:")
                    android.util.Log.w("BrainLink", "1. Device went out of range")
                    android.util.Log.w("BrainLink", "2. Device battery is low")
                    android.util.Log.w("BrainLink", "3. Bluetooth interference")
                    connectedDevice = null
                    sendConnectionEvent("disconnected", it)
                }
            }

            override fun onError(e: Exception?) {
                android.util.Log.e("BrainLink", "Connection error: ${e?.message}", e)
                connectedDevice = null
            }
        })
    }

    private fun setupScanCallback() {
        linkManager?.setScanCallBack(object : ScanCallBack {
            override fun onScaningDeviceFound(device: BlueConnectDevice?) {
                device?.let {
                    android.util.Log.d("BrainLink", "Scan found device: ${it.name}, MAC: ${it.address}, isBleConnect: ${it.isBleConnect}")
                    
                    // Use direct field access like the working code
                    val deviceInfo = mapOf(
                        "type" to "deviceFound",
                        "name" to (it.name ?: "Unknown BrainLink"),
                        "mac" to (it.address ?: ""),
                        "isBle" to it.isBleConnect
                    )
                    
                    // Add to scanned devices list
                    if (!scannedDevices.any { d -> d.address == it.address }) {
                        scannedDevices.add(it)
                        android.util.Log.d("BrainLink", "Added device to scanned list")
                    }
                    
                    runOnUiThread {
                        scanEventSink?.success(deviceInfo)
                    }
                }
            }

            override fun onScanFinish() {
                runOnUiThread {
                    scanEventSink?.success(mapOf(
                        "type" to "scanFinished"
                    ))
                }
            }
        })
    }

    private fun sendConnectionEvent(status: String, device: BlueConnectDevice) {
        val event = mapOf(
            "type" to "connectionStatus",
            "status" to status,
            "name" to (device.name ?: "Unknown"),
            "mac" to (device.address ?: ""),
            "isBle" to device.isBleConnect
        )
        runOnUiThread {
            connectionEventSink?.success(event)
        }
    }

    private fun startScan() {
        android.util.Log.d("BrainLink", "Starting scan...")
        scannedDevices.clear()
        linkManager?.startScan()
    }

    private fun stopScan() {
        android.util.Log.d("BrainLink", "Stopping scan...")
        linkManager?.stopScan()
        runOnUiThread {
            scanEventSink?.success(mapOf("type" to "scanFinished"))
        }
    }

    private fun connectDevice(macAddress: String, name: String, isBle: Boolean) {
        android.util.Log.d("BrainLink", "Attempting to connect to: $name ($macAddress), isBle: $isBle")
        
        // Initialize SDK if not already initialized (needed for direct connect from history)
        initializeSDK()
        
        // Find device in scanned list first
        var device = scannedDevices.find { it.address == macAddress }
        
        // If not found in scanned list, try to get from bonded devices or create from BluetoothAdapter
        if (device == null) {
            android.util.Log.d("BrainLink", "Device not in scan list, trying to get from BluetoothAdapter")
            try {
                val bluetoothManager = getSystemService(BLUETOOTH_SERVICE) as BluetoothManager
                val bluetoothAdapter = bluetoothManager.adapter
                val bluetoothDevice = bluetoothAdapter?.getRemoteDevice(macAddress)
                
                if (bluetoothDevice != null) {
                    device = BlueConnectDevice(bluetoothDevice).apply {
                        isBleConnect = isBle
                    }
                    // Add to scanned devices list so it can be tracked
                    scannedDevices.add(device)
                    android.util.Log.d("BrainLink", "Created device from BluetoothAdapter with isBle=$isBle, device.isBleConnect=${device.isBleConnect}")
                } else {
                    android.util.Log.e("BrainLink", "Could not get BluetoothDevice for MAC: $macAddress")
                    return
                }
            } catch (e: Exception) {
                android.util.Log.e("BrainLink", "Error creating device from history", e)
                return
            }
        } else {
            android.util.Log.d("BrainLink", "Found device in scan list, isBleConnect=${device.isBleConnect}")
        }
        
        android.util.Log.i("BrainLink", "Connecting to device: ${device.name} (${device.address}), isBleConnect=${device.isBleConnect}")
        linkManager?.connectDevice(device)
    }

    private fun disconnectDevice() {
        connectedDevice?.let {
            linkManager?.disconnectDevice(it)
            connectedDevice = null
        }
    }

    private fun cleanup() {
        android.util.Log.d("BrainLink", "Cleaning up LinkManager")
        linkManager?.close()
        linkManager = null
    }

    override fun onDestroy() {
        android.util.Log.d("BrainLink", "Activity onDestroy called")
        cleanup()
        super.onDestroy()
    }

    override fun onPause() {
        super.onPause()
        android.util.Log.d("BrainLink", "Activity onPause - keeping connection alive")
        // Don't disconnect on pause - keep connection alive
    }

    override fun onResume() {
        super.onResume()
        android.util.Log.d("BrainLink", "Activity onResume")
    }
}
