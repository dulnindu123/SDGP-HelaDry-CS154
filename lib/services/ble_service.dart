import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:permission_handler/permission_handler.dart';

/// Possible connection states for the Bluetooth Low Energy service.
enum BleConnectionStatus { disconnected, scanning, connecting, connected }

/// Represents the hardware state received directly via Bluetooth (Offline Mode).
///
/// This model mirrors [FirebaseLiveState] but is populated via
/// real-time notifications from the ESP32's GATT characteristics.
class DeviceState {
  /// Firmware version string.
  String fw = "";

  /// Unique hardware identifier (typically the MAC address).
  String deviceId = "";

  /// The Bluetooth name currently being advertised.
  String bleName = "";

  /// Real-time temperature reading in Celsius.
  double temp = 0.0;

  /// Real-time humidity percentage.
  double hum = 0.0;

  /// Real-time weight in grams.
  double weight = 0.0;

  /// Current fan speed percentage.
  int fan = 0;

  /// Status of the heating element.
  bool heater = false;

  /// Current battery voltage.
  double battery = 0.0;

  /// Light intensity in Lux.
  double lux = 0.0;

  /// Current operation mode (IDLE, DRYING, etc.).
  String session = "IDLE";

  /// Name of the crop being processed.
  String crop = "";

  /// Target temperature for the active session.
  double targetTemp = 0.0;

  /// Calculated progress percentage.
  double progress = 0.0;

  /// Whether the ESP32 is currently connected to a WiFi network.
  bool wifiConnected = false;

  /// High temperature safety alert.
  bool alertOverTemp = false;

  /// Low battery alert.
  bool alertLowBat = false;

  /// General sensor hardware failure alert.
  bool alertSensorFault = false;

  /// The local IP address of the device on the WiFi network.
  String ip = "10.0.2.2";

  /// Maps a raw JSON map from a BLE notification to the DeviceState model.
  DeviceState.fromJson(Map<String, dynamic> json) {
    fw = json['fw'] ?? "";
    deviceId = json['device_id'] ?? "";
    bleName = json['ble_name'] ?? "";
    temp = (json['temp'] ?? 0.0).toDouble();
    hum = (json['hum'] ?? 0.0).toDouble();
    weight = (json['weight'] ?? 0.0).toDouble();
    fan = json['fan'] ?? 0;
    heater = json['heater'] ?? false;
    battery = (json['bat'] ?? 0.0).toDouble();
    lux = (json['lux'] ?? 0.0).toDouble();
    session = json['session'] ?? "IDLE";
    crop = json['crop'] ?? "";
    targetTemp = (json['tgt_temp'] ?? 0.0).toDouble();
    progress = (json['progress'] ?? 0.0).toDouble();
    wifiConnected = json['wifi'] ?? false;
    ip = json['ip'] ?? "10.0.2.2";
    if (json['alerts'] != null) {
      alertOverTemp = json['alerts']['ot'] ?? false;
      alertLowBat = json['alerts']['lb'] ?? false;
      alertSensorFault = json['alerts']['sf'] ?? false;
    }
  }
}

/// Service class for managing Bluetooth Low Energy communication.
///
/// This service handles the entire BLE lifecycle: scanning for HelaDry devices,
/// establishing secure connections, negotiating MTU for large data transfers,
/// and subscribing to real-time GATT characteristic notifications.
class BleService extends ChangeNotifier {
  /// The primary Service UUID for HelaDry hardware communication.
  static const String serviceUuid = "4fafc201-1fb5-459e-8fcc-c5c9c331914b";

  /// Characteristic UUID for receiving real-time state updates from the device.
  static const String charStateUuid = "beb5483e-36e1-4688-b7f5-ea07361b26a8";

  /// Characteristic UUID for sending JSON commands to the device.
  static const String charCmdUuid = "beb5483e-36e1-4688-b7f5-ea07361b26a9";

  /// Characteristic UUID for receiving acknowledgments and fragmented JSON responses.
  static const String charAckUuid = "beb5483e-36e1-4688-b7f5-ea07361b26aa";

  /// Current connection status.
  BleConnectionStatus status = BleConnectionStatus.disconnected;

  /// List of HelaDry-compatible devices found during the current scan.
  List<ScanResult> scanResults = [];

  /// The most recent hardware state received via BLE.
  DeviceState? deviceState;

  /// The last complete acknowledgment message received.
  String? lastAck;

  /// Buffer for accumulating fragmented JSON packets from the device.
  /// BLE packets are often limited in size, so large responses are sent in chunks.
  String _ackBuffer = "";

  final StreamController<String> _ackStreamController =
      StreamController<String>.broadcast();
  Stream<String> get ackStream => _ackStreamController.stream;

  final StreamController<Map<String, dynamic>> _wifiResultStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get wifiResultStream =>
      _wifiResultStreamController.stream;

  BluetoothDevice? _device;
  BluetoothCharacteristic? _cmdChar;

  DateTime _lastScanNotify = DateTime.now();
  DateTime _lastStateNotify = DateTime.now();

  BluetoothDevice? get connectedDevice => _device;
  String get connectedDeviceName => _device?.platformName ?? "";
  String get connectedDeviceId => _device?.remoteId.str ?? "";
  bool get isConnected => status == BleConnectionStatus.connected;

  BleService() {
    // Listens for nearby Bluetooth devices and filters for 'HELADRY' hardware.
    FlutterBluePlus.scanResults.listen((results) {
      final now = DateTime.now();
      if (now.difference(_lastScanNotify).inMilliseconds > 200) {
        scanResults = results.where((r) {
          final name = (r.device.platformName.isNotEmpty
                  ? r.device.platformName
                  : r.advertisementData.advName)
              .toUpperCase();
          return name.startsWith("HELADRY") ||
              r.advertisementData.serviceUuids.contains(Guid(serviceUuid));
        }).toList();
        _lastScanNotify = now;
        notifyListeners();
      }
    });

    // Monitors scanning status and updates the UI accordingly.
    FlutterBluePlus.isScanning.listen((scanning) {
      if (!scanning && status == BleConnectionStatus.scanning) {
        status = _device != null
            ? BleConnectionStatus.connected
            : BleConnectionStatus.disconnected;
        notifyListeners();
      }
    });
  }

  /// Initiates a Bluetooth scan for HelaDry devices.
  ///
  /// It first requests necessary system permissions (Scan, Connect, Location).
  Future<void> startScan(
      {Duration timeout = const Duration(seconds: 10)}) async {
    Map<Permission, PermissionStatus> statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
      Permission.locationWhenInUse,
    ].request();

    if (statuses.values.any((status) => status.isDenied)) {
      developer.log("Scan error: BLE Permissions denied");
      status = BleConnectionStatus.disconnected;
      notifyListeners();
      return;
    }

    status = BleConnectionStatus.scanning;
    scanResults.clear();
    notifyListeners();
    try {
      await FlutterBluePlus.startScan(
        timeout: timeout,
      );
    } catch (e) {
      developer.log("Scan error: $e");
      status = BleConnectionStatus.disconnected;
      notifyListeners();
    }
  }

  /// Manually stops an active Bluetooth scan.
  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    if (status == BleConnectionStatus.scanning) {
      status = BleConnectionStatus.disconnected;
      notifyListeners();
    }
  }

  /// Attempts to connect to a specific HelaDry hardware device.
  Future<bool> connect(BluetoothDevice device) async {
    status = BleConnectionStatus.connecting;
    notifyListeners();

    try {
      // Execute the sequential connection and discovery logic with a global timeout.
      return await _connectSequence(device)
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      developer.log("Connect error or timeout: $e");
      await disconnect();
      return false;
    }
  }

  /// Internal connection sequence: Connect -> MTU Request -> Service Discovery -> Notification Setup.
  Future<bool> _connectSequence(BluetoothDevice device) async {
    await stopScan();
    await Future.delayed(const Duration(milliseconds: 200));

    await device.connect(autoConnect: false);
    _device = device;

    await Future.delayed(const Duration(milliseconds: 300));

    // Request a higher MTU to allow larger JSON payloads in a single packet.
    try {
      await device.requestMtu(256).timeout(const Duration(seconds: 3));
      developer.log("BLE: Requested 256 MTU");
    } catch (e) {
      developer.log("MTU request failed or timed out: $e");
    }

    // On Android, request high connection priority for faster data transfer.
    try {
      if (Platform.isAndroid) {
        await device
            .requestConnectionPriority(
                connectionPriorityRequest: ConnectionPriority.high)
            .timeout(const Duration(seconds: 2));
        developer.log("BLE: Requested High Priority Connection");
      }
    } catch (e) {
      developer.log("Priority request error: $e");
    }

    List<BluetoothService> services =
        await device.discoverServices().timeout(const Duration(seconds: 5));
    BluetoothService? targetService;
    for (var s in services) {
      if (s.uuid.toString() == serviceUuid) {
        targetService = s;
        break;
      }
    }

    if (targetService == null) throw Exception("Service not found");

    for (var char in targetService.characteristics) {
      // 1. Setup State Notifications
      if (char.uuid.toString() == charStateUuid) {
        await char.setNotifyValue(true).timeout(const Duration(seconds: 2));
        char.lastValueStream.listen((value) {
          if (value.isNotEmpty) {
            try {
              final jsonStr = utf8.decode(value);
              final map = jsonDecode(jsonStr);
              deviceState = DeviceState.fromJson(map);

              final now = DateTime.now();
              if (now.difference(_lastStateNotify).inMilliseconds > 200 ||
                  deviceState!.wifiConnected ||
                  deviceState!.session != "DRYING") {
                _lastStateNotify = now;
                notifyListeners();
              }
            } catch (e) {
              developer.log("Parse state error: $e");
            }
          }
        });

        // Initial read to catch state immediately upon connection.
        try {
          final val = await char.read().timeout(const Duration(seconds: 2));
          if (val.isNotEmpty) {
            final jsonStr = utf8.decode(val);
            final map = jsonDecode(jsonStr);
            deviceState = DeviceState.fromJson(map);
            notifyListeners();
          }
        } catch (e) {
          developer.log("Initial state read failed: $e");
        }
      }
      // 2. Setup Acknowledgment (and Fragmented JSON) Notifications
      else if (char.uuid.toString() == charAckUuid) {
        await char.setNotifyValue(true).timeout(const Duration(seconds: 2));
        char.onValueReceived.listen((value) {
          if (value.isNotEmpty) {
            try {
              final fragment = utf8.decode(value);
              _ackBuffer += fragment;
              developer.log("BLE Fragment [${value.length} bytes]: $fragment");

              // Validate if the buffer contains a complete JSON object.
              final trimmed = _ackBuffer.trim();
              if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
                try {
                  final Map<String, dynamic> map = jsonDecode(trimmed);
                  lastAck = trimmed;
                  developer.log(
                      "BLE Complete JSON decoded: ${lastAck!.length} bytes");
                  _ackStreamController.add(lastAck!);

                  if (map.containsKey('cmd') &&
                      (map['cmd'] == 'WIFI_CONNECT_RESULT' ||
                          map['cmd'] == 'WIFI_SCAN_RESULT')) {
                    _wifiResultStreamController.add(map);
                  }

                  _ackBuffer =
                      ""; // Reset buffer after successful full decoding.
                  notifyListeners();
                } catch (e) {
                  // Buffer not yet a valid JSON, wait for more fragments.
                }
              }
            } catch (e) {
              developer.log("Error handling BLE fragment: $e");
            }
          }
        });
      }
      // 3. Identify Command Characteristic for writing.
      else if (char.uuid.toString() == charCmdUuid) {
        _cmdChar = char;
      }
    }

    // Monitor connectivity status changes.
    device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        status = BleConnectionStatus.disconnected;
        _device = null;
        _cmdChar = null;
        deviceState = null;
        notifyListeners();
      }
    });

    status = BleConnectionStatus.connected;
    notifyListeners();
    return true;
  }

  /// Requests a specific Maximum Transmission Unit (MTU) size for the connection.
  Future<void> requestMtu(int mtu) async {
    if (_device != null) {
      try {
        await _device!.requestMtu(mtu);
      } catch (e) {
        developer.log("MTU request error: $e");
      }
    }
  }

  /// Force-reads the hardware state from the device.
  Future<void> readState() async {
    if (_device == null) return;
    try {
      final services = await _device!.discoverServices();
      for (var s in services) {
        if (s.uuid.toString() == serviceUuid) {
          for (var c in s.characteristics) {
            if (c.uuid.toString() == charStateUuid) {
              final val = await c.read().timeout(const Duration(seconds: 3));
              if (val.isNotEmpty) {
                final jsonStr = utf8.decode(val);
                final map = jsonDecode(jsonStr);
                deviceState = DeviceState.fromJson(map);
                notifyListeners();
                return;
              }
            }
          }
        }
      }
    } catch (e) {
      developer.log("Error reading state: $e");
    }
  }

  /// Gracefully disconnects from the current device and cleans up resources.
  Future<void> disconnect() async {
    if (_device != null) {
      await _device!.disconnect();
    }
    status = BleConnectionStatus.disconnected;
    _device = null;
    _cmdChar = null;
    deviceState = null;
    notifyListeners();
  }

  /// Sends a JSON-formatted command to the physical device.
  Future<bool> sendCommand(Map<String, dynamic> cmd,
      {Duration timeout = const Duration(seconds: 5)}) async {
    if (_cmdChar == null) {
      developer.log("Cmd error: No command characteristic found.");
      return false;
    }

    if (status != BleConnectionStatus.connected) {
      developer.log("Cmd error: Device not connected.");
      return false;
    }

    // Reset fragmentation buffer before sending a new command.
    _ackBuffer = "";

    try {
      final jsonStr = jsonEncode(cmd);
      await _cmdChar!
          .write(
            utf8.encode(jsonStr),
            timeout: timeout.inSeconds,
          )
          .timeout(timeout);

      developer.log("Sent BLE command: $jsonStr");
      return true;
    } catch (e) {
      developer.log("Cmd error sending $cmd: $e");
      return false;
    }
  }

  // --- Convenience Command Methods ---

  /// Commands the device to start a new dehydration session.
  Future<bool> sendStartSession(
          String crop, double targetTemp, double weight) =>
      sendCommand({
        "cmd": "START_SESSION",
        "crop": crop,
        "target_temp": targetTemp,
        "weight": weight
      });

  Future<bool> sendStopSession() => sendCommand({"cmd": "STOP_SESSION"});
  Future<bool> sendPauseSession() => sendCommand({"cmd": "PAUSE_SESSION"});
  Future<bool> sendResumeSession() => sendCommand({"cmd": "RESUME_SESSION"});
  Future<bool> sendTare() => sendCommand({"cmd": "TARE"});
  Future<bool> sendEmergencyStop() => sendCommand({"cmd": "EMERGENCY_STOP"});

  /// Adjusts fan speed and heater status manually.
  Future<bool> sendManualOutputs(
      {int? fanSpeed, bool? heater, double? targetTemp}) {
    Map<String, dynamic> cmd = {"cmd": "SET_MANUAL_OUTPUTS"};
    if (fanSpeed != null) cmd["fan_speed"] = fanSpeed;
    if (heater != null) cmd["heater"] = heater;
    if (targetTemp != null) cmd["target_temp"] = targetTemp;
    return sendCommand(cmd);
  }

  /// Sends WiFi network credentials to the device to enable Online Mode.
  Future<bool> sendWifiCredentials(String ssid, String password) =>
      sendCommand({"cmd": "SET_WIFI_CREDS", "ssid": ssid, "pass": password});

  /// Requests the device to perform a scan for surrounding WiFi networks.
  Future<bool> sendScanWifi() async {
    if (Platform.isAndroid && _device != null) {
      try {
        await _device!.requestConnectionPriority(
            connectionPriorityRequest: ConnectionPriority.high);
        await Future.delayed(const Duration(milliseconds: 200));
      } catch (e) {
        developer.log("Priority request error before scan: $e");
      }
    }
    return sendCommand({"cmd": "SCAN_WIFI"});
  }

  /// Wipes stored WiFi credentials from the hardware memory.
  Future<bool> sendClearWifiCreds() => sendCommand({"cmd": "CLEAR_WIFI_CREDS"});
}
