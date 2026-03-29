import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../app/app_config.dart';

/// A service class responsible for managing interactions with the backend REST API.
/// 
/// This class handles authentication, device registration, session management,
/// and hardware control commands by sending HTTP requests to the centralized
/// Flask/Python backend.
class ApiService {
  /// The current base URL for API requests. Defaults to the value in [AppConfig].
  String _baseUrl = AppConfig.baseUrl;
  String get baseUrl => _baseUrl;

  /// Updates the base URL dynamically.
  /// 
  /// This is particularly useful during development to switch between
  /// production (Render) and local environments. It automatically handles
  /// stripping trailing slashes and appending the default Flask port (:5000)
  /// if necessary.
  /// 
  /// [ip] The new IP address or hostname for the backend server.
  void setBaseUrl(String ip) {
    if (ip.isEmpty) return;
    String cleanIp = ip.trim();
    
    // Strip trailing slashes to avoid double slashes in API calls
    while (cleanIp.endsWith('/')) {
      cleanIp = cleanIp.substring(0, cleanIp.length - 1);
    }
    
    if (!cleanIp.startsWith("http")) {
      // Use HTTP for local networking and HTTPS for production/external URLs.
      if (cleanIp.startsWith("192.168.") || 
          cleanIp.startsWith("10.") || 
          cleanIp.startsWith("172.") || 
          cleanIp.startsWith("localhost")) {
        cleanIp = "http://$cleanIp";
      } else {
        cleanIp = "https://$cleanIp";
      }
    }
    
    // Auto-append port 5000 if no port is specified and it's not a production URL.
    if (!cleanIp.contains(".onrender.com") && !RegExp(r':\d+').hasMatch(cleanIp)) {
      cleanIp = "$cleanIp:5000";
    }
    
    _baseUrl = cleanIp;
    debugPrint("ApiService: Base URL updated to $_baseUrl");
  }

  /// Verifies connectivity to the backend server by calling the root endpoint.
  Future<void> checkServerStatus() async {
    try {
      final response = await http.get(Uri.parse("$_baseUrl/"));
      if (response.statusCode == 200) {
        debugPrint("✅ Success: ${response.body}");
      } else {
        debugPrint(
            "⚠️ Server reached, but returned error: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("❌ Connection failed: $e");
      debugPrint(
          "Please check your internet connection and verify the backend URL: $_baseUrl");
    }
  }

  /// Generates the standard headers required for authenticated API requests.
  /// 
  /// It retrieves the current Firebase User's JWT ID Token to include in the 
  /// 'Authorization' header as a Bearer token.
  Future<Map<String, String>> _getAuthHeaders() async {
    // Force refresh the token to ensure it hasn't expired.
    String? token = await FirebaseAuth.instance.currentUser?.getIdToken(true);

    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  /// Registers a new hardware device with the backend and links it to the current user.
  /// 
  /// [macId] The unique hardware MAC address/ID of the ESP32.
  /// [name] A human-readable nickname for the device.
  Future<void> registerDevice(String macId, String name) async {
    final response = await http.post(
      Uri.parse('$_baseUrl/device/register'),
      headers: await _getAuthHeaders(),
      body: jsonEncode({'device_id': macId, 'device_name': name}),
    );
    if (response.statusCode != 200) {
      throw Exception("Failed to connect to backend: ${response.body}");
    }
  }

  /// Initiates a new dehydration session (batch) for a specific device.
  /// 
  /// [payload] includes session details like target temperature, duration, and crop type.
  Future<void> startSession(Map<String, dynamic> payload) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/device/start'),
        headers: await _getAuthHeaders(),
        body: jsonEncode(payload),
      );
    } catch (e) {
      debugPrint("API Start Session Error: $e");
    }
  }

  /// Gracefully stops an active dehydration session.
  Future<void> stopSession(String deviceId) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/device/stop'),
        headers: await _getAuthHeaders(),
        body: jsonEncode({'device_id': deviceId}),
      );
    } catch (e) {
      debugPrint("API Stop Session Error: $e");
    }
  }

  /// Updates the target dehydration temperature in real-time.
  Future<void> updateTemperature(String deviceId, double temp) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/device/update-temperature'),
        headers: await _getAuthHeaders(),
        body: jsonEncode({'device_id': deviceId, 'temperature': temp}),
      );
    } catch (e) {
      debugPrint("API Update Temp Error: $e");
    }
  }

  /// Adjusts the fan speed of the dehydrator (0-100%).
  Future<void> updateFanSpeed(String deviceId, int speed) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/device/update-fan-speed'),
        headers: await _getAuthHeaders(),
        body: jsonEncode({'device_id': deviceId, 'fan_speed': speed}),
      );
    } catch (e) {
      debugPrint("API Update Fan Error: $e");
    }
  }

  /// Manually toggles the physical heater hardware on or off.
  Future<void> toggleHeater(String deviceId, bool state) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/device/toggle-heater'),
        headers: await _getAuthHeaders(),
        body: jsonEncode(
            {'device_id': deviceId, 'heater_state': state ? 'ON' : 'OFF'}),
      );
    } catch (e) {
      debugPrint("API Toggle Heater Error: $e");
    }
  }

  /// Triggers an immediate emergency shutdown of all hardware components on the device.
  Future<void> emergencyStop(String deviceId) async {
    try {
      await http.post(
        Uri.parse('$_baseUrl/device/emergency-stop'),
        headers: await _getAuthHeaders(),
        body: jsonEncode({'device_id': deviceId}),
      );
    } catch (e) {
      debugPrint("API Emergency Stop Error: $e");
    }
  }

  /// Fetches historical dehydration records (session logs) for the logged-in user.
  Future<List<dynamic>> fetchMyRecords() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/session/my-sessions'),
        headers: await _getAuthHeaders(),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['data'] ?? [];
      }
    } catch (e) {
      debugPrint("API Fetch Records Error: $e");
    }
    return [];
  }
}

