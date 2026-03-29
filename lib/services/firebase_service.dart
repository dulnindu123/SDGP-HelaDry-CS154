import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';

/// Represents the real-time telemetry and state of a HelaDry device.
/// 
/// This model maps the 'live' node data from Firebase Realtime Database, 
/// containing sensor readings (temperature, humidity, weight) and 
/// hardware status (heater, fan).
class FirebaseLiveState {
  /// Firmware version currently running on the ESP32.
  String fw = "";
  /// Unique hardware identifier.
  String deviceId = "";
  /// The Bluetooth name advertised by the device.
  String bleName = "";
  /// Current weight measurement in grams from the load cell.
  double weightG = 0;
  /// Current fan speed percentage (0-100).
  int fanSpeedPct = 0;
  /// Whether the physical heating element is currently active.
  bool heaterOn = false;
  /// Ambient temperature reading in Celsius.
  double tempC = 0.0;
  /// Relative humidity percentage.
  double humPct = 0.0;
  /// Atmospheric pressure in Hectopascals.
  double presHpa = 0.0;
  /// Light intensity reading in Lux.
  double lux = 0.0;
  /// Current battery voltage of the device.
  double batteryV = 0.0;
  /// Whether the automatic heating mode (thermostat) is enabled.
  bool autoHeatEnabled = false;
  /// The user-defined target temperature for the session.
  double targetTempC = 0.0;
  /// The recorded weight at the start of the session for progress calculation.
  double initialWeightG = 0.0;
  /// Calculated dehydration progress percentage based on weight loss.
  double progressPct = 0.0;
  /// Current session state (IDLE, ACTIVE, CALIBRATING, etc.).
  String sessionState = "IDLE";
  /// The type of crop currently being dehydrated.
  String sessionCrop = "";
  /// Alert triggered when temperature exceeds safety limits.
  bool alertOverTemp = false;
  /// Alert triggered when battery levels are critically low.
  bool alertLowBat = false;
  /// Alert triggered by general sensor failures.
  bool alertSensor = false;
  /// Timestamp (milliseconds) of the last data update from the hardware.
  int tsMs = 0;

  /// Creates a state object from a Firebase Realtime Database JSON map.
  FirebaseLiveState.fromJson(Map<dynamic, dynamic> json) {
    fw = json['fw'] ?? "";
    deviceId = json['device_id'] ?? "";
    bleName = json['ble_name'] ?? "";
    weightG = (json['weight_g'] ?? 0.0).toDouble();
    fanSpeedPct = json['fan_speed_pct'] ?? 0;
    heaterOn = json['heater_on'] ?? false;
    tempC = (json['temp_c'] ?? 0.0).toDouble();
    humPct = (json['hum_pct'] ?? 0.0).toDouble();
    presHpa = (json['pres_hpa'] ?? 0.0).toDouble();
    lux = (json['lux'] ?? 0.0).toDouble();
    batteryV = (json['battery_v'] ?? 0.0).toDouble();
    autoHeatEnabled = json['auto_heat_enabled'] ?? false;
    targetTempC = (json['target_temp_c'] ?? 0.0).toDouble();
    initialWeightG = (json['initial_weight_g'] ?? 0.0).toDouble();
    progressPct = (json['progress_pct'] ?? 0.0).toDouble();
    sessionState = json['session_state'] ?? "IDLE";
    sessionCrop = json['session_crop'] ?? "";
    alertOverTemp = json['alert_over_temp'] ?? false;
    alertLowBat = json['alert_low_bat'] ?? false;
    alertSensor = json['alert_sensor'] ?? false;
    tsMs = json['ts_ms'] ?? 0;
  }
}

/// A single historical data point recorded during a dehydration session.
class BatchHistoryEntry {
  String key;
  double weightG;
  int fanPct;
  bool heaterOn;
  double tempC;
  double humPct;
  double lux;
  double batteryV;
  double progressPct;
  int tsMs;

  BatchHistoryEntry({
    required this.key,
    required this.weightG,
    required this.fanPct,
    required this.heaterOn,
    required this.tempC,
    required this.humPct,
    required this.lux,
    required this.batteryV,
    required this.progressPct,
    required this.tsMs,
  });

  factory BatchHistoryEntry.fromJson(String key, Map<dynamic, dynamic> json) {
    return BatchHistoryEntry(
      key: key,
      weightG: (json['weight_g'] ?? 0.0).toDouble(),
      fanPct: json['fan_pct'] ?? 0,
      heaterOn: json['heater_on'] ?? false,
      tempC: (json['temp_c'] ?? 0.0).toDouble(),
      humPct: (json['hum_pct'] ?? 0.0).toDouble(),
      lux: (json['lux'] ?? 0.0).toDouble(),
      batteryV: (json['battery_v'] ?? 0.0).toDouble(),
      progressPct: (json['progress_pct'] ?? 0.0).toDouble(),
      tsMs: json['ts_ms'] ?? 0,
    );
  }
}

/// Service class for real-time communication with hardware via Firebase Realtime Database.
/// 
/// This service acts as a bridge between the Flutter App and the physical HelaDry
/// device. It listens for incoming telemetry in the `live` node and sends outgoing
/// control signals through the `commands` node.
class FirebaseDeviceService extends ChangeNotifier {
  /// The most recent live telemetry data from the active device.
  FirebaseLiveState? liveState;
  /// A list of historical metrics for the current session.
  List<BatchHistoryEntry> history = [];
  
  StreamSubscription? _liveSubscription;
  String? _deviceId;
  
  /// Whether the service is currently actively listening for updates.
  bool isListening = false;
  
  String? get deviceId => _deviceId;

  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  /// Sets the active device ID and re-initiates listeners if necessary.
  void setDeviceId(String id) {
    if (_deviceId == id) return;
    stopListening();
    _deviceId = id;
    notifyListeners();
  }

  /// Begins listening for real-time updates from the `live` node of the current device.
  void startListening() {
    if (_deviceId == null || isListening) return;
    isListening = true;
    _liveSubscription = _db.child('devices').child(_deviceId!).child('live').onValue.listen((event) {
      if (!isListening) return; 
      if (event.snapshot.value != null) {
        liveState = FirebaseLiveState.fromJson(event.snapshot.value as Map<dynamic, dynamic>);
        notifyListeners();
      }
    });
  }

  /// Cancels any active Firebase listeners to save resources and bandwidth.
  void stopListening() {
    isListening = false;
    _liveSubscription?.cancel();
    _liveSubscription = null;
  }

  /// Returns a stream of live metrics for a specific device.
  Stream<Map<String, dynamic>> listenToLiveMetrics(String deviceId) {
    return _db.child('devices').child(deviceId).child('live').onValue.map((event) {
      if (event.snapshot.value != null) {
        final map = event.snapshot.value as Map<dynamic, dynamic>;
        return Map<String, dynamic>.from(map);
      }
      return {};
    });
  }

  /// Convenience method for streaming live state.
  Stream<Map<String, dynamic>> streamLiveState(String deviceId) {
    return listenToLiveMetrics(deviceId);
  }

  /// Commands the hardware to capture the current weight as the 'starting' weight for progress calculation.
  Future<void> setInitialWeight() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'set_initial_weight': true});
  }

  /// Fetches the last [limit] historical data points for the current device's session.
  Future<void> fetchHistory({int limit = 50}) async {
    if (_deviceId == null) return;
    try {
      final snapshot = await _db
          .child('devices')
          .child(_deviceId!)
          .child('history')
          .orderByChild('ts_ms')
          .limitToLast(limit)
          .get();
          
      history.clear();
      if (snapshot.value != null) {
        final Map<dynamic, dynamic> map = snapshot.value as Map<dynamic, dynamic>;
        map.forEach((key, value) {
          history.add(BatchHistoryEntry.fromJson(key.toString(), value as Map<dynamic, dynamic>));
        });
        history.sort((a, b) => b.tsMs.compareTo(a.tsMs)); // descending
      }
      notifyListeners();
    } catch(e) {
      debugPrint("Firebase Fetch History Error: $e");
    }
  }

  /// Remotely adjusts the physical device's fan speed.
  Future<void> setFanSpeed(int pct) async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'fan_speed_pct': pct});
  }

  /// Manually controls the physical heater status.
  Future<void> setHeaterManualOn(bool on) async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({
      'heater_manual_on': on,
      'heater_force_off': !on
    });
  }

  /// Forces the heater to shut down regardless of the current session state.
  Future<void> setHeaterForceOff() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'heater_force_off': true});
  }

  /// Commands the device to reset the load cell (zero out the current weight).
  Future<void> tare() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'tare': true});
  }

  /// Sends a critical priority emergency stop command to kill power to all actuators.
  Future<void> emergencyStop() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'emergency_stop': true});
  }

  /// Initiates a new dehydration session via the Firebase commands node.
  Future<void> startSession(String crop, double targetTemp) async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({
      'session_cmd': 'START',
      'session_crop': crop,
      'session_target_temp': targetTemp
    });
  }

  /// Creates a persistent session record in the global `sessions/` node.
  /// This record is used for long-term tracking and historical analytics.
  Future<String?> createSessionRecord({
    required String crop,
    required double targetTemp,
    required double weightKg,
    int trays = 1,
    int durationHours = 12,
    String? batchName,
  }) async {
    if (_deviceId == null) return null;
    try {
      final ownerSnapshot = await _db.child('devices').child(_deviceId!).child('owner').get();
      String ownerId = ownerSnapshot.value?.toString() ?? '';
      
      // Fallback: If owner is not yet synced in Firebase, use current user's UID
      if (ownerId.isEmpty) {
        ownerId = FirebaseAuth.instance.currentUser?.uid ?? '';
      }

      final sessionRef = _db.child('sessions').push();
      final String sessionKey = sessionRef.key!;
      
      await sessionRef.set({
        'session_id': sessionKey,
        'device_id': _deviceId,
        'user_id': ownerId,
        'crop_name': crop,
        'batch_name': batchName ?? crop,
        'crop_emoji': '🌾', // Default emoji if not provided
        'temperature': targetTemp,
        'weight_kg': weightKg,
        'trays': trays,
        'duration': durationHours,
        'status': 'active',
        'start_date': DateTime.now().toUtc().toIso8601String(),
        'end_date': null,
      });
      return sessionKey;
    } catch (e) {
      debugPrint("Firebase Create Session Error: $e");
      return null;
    }
  }

  /// Retrieves all persistent session records associated with the active device.
  Future<List<Map<String, dynamic>>> fetchSessions() async {
    if (_deviceId == null) return [];
    try {
      final snapshot = await _db.child('sessions')
          .orderByChild('device_id')
          .equalTo(_deviceId)
          .get();
          
      if (snapshot.value != null) {
        final Map<dynamic, dynamic> map = snapshot.value as Map<dynamic, dynamic>;
        List<Map<String, dynamic>> results = [];
        map.forEach((key, value) {
          final data = Map<String, dynamic>.from(value as Map);
          data['id'] = key.toString();
          results.add(data);
        });
        // Sort by start_date descending (newest first)
        results.sort((a, b) {
          final dateA = DateTime.tryParse(a['start_date'] ?? '') ?? DateTime(2000);
          final dateB = DateTime.tryParse(b['start_date'] ?? '') ?? DateTime(2000);
          return dateB.compareTo(dateA);
        });
        return results;
      }
    } catch (e) {
      debugPrint("Firebase Fetch Sessions Error: $e");
    }
    return [];
  }

  /// Halts the current dehydration session.
  Future<void> stopSession() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'session_cmd': 'STOP'});
  }

  /// Pauses the current dehydration session (maintains state but stops actuators).
  Future<void> pauseSession() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'session_cmd': 'PAUSE'});
  }

  /// Resumes a previously paused session.
  Future<void> resumeSession() async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({'session_cmd': 'RESUME'});
  }

  /// Updates hardware-specific configuration settings stored in the `config` node.
  Future<void> setConfig({bool? autoHeat, double? targetTempC, double? calibrationFactor}) async {
    if (_deviceId == null) return;
    Map<String, dynamic> updates = {};
    if (autoHeat != null) updates['auto_heat_enabled'] = autoHeat;
    if (targetTempC != null) updates['target_temp_c'] = targetTempC;
    if (calibrationFactor != null) updates['calibration_factor'] = calibrationFactor;
    if (updates.isNotEmpty) {
      await _db.child('devices').child(_deviceId!).child('config').update(updates);
    }
  }

  /// Internal bookkeeping to record the last successful WiFi connection on the backend.
  Future<void> writeWifiConfig(String ssid, String ip) async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('config').update({
      'last_wifi_ssid': ssid,
      'wifi_connected_at': DateTime.now().toIso8601String(),
      'wifi_ip': ip,
    });
  }

  /// Securely transmits WiFi credentials to the physical device via Firebase.
  /// 
  /// The credentials (including the password) are written to the `commands` node.
  /// For security, the password is automatically removed from the database
  /// 30 seconds after the command is sent.
  Future<void> sendWifiCredentials(String ssid, String password) async {
    if (_deviceId == null) return;
    await _db.child('devices').child(_deviceId!).child('commands').update({
      'wifi_ssid': ssid,
      'wifi_pass': password,
    });
    // Auto-clear password after 30 seconds for security
    Future.delayed(const Duration(seconds: 30), () {
      _db.child('devices').child(_deviceId!).child('commands').child('wifi_pass').remove();
    });
  }
}

