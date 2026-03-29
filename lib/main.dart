import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'theme/theme_controller.dart';
import 'services/session_store.dart';
import 'services/ble_service.dart';
import 'services/firebase_service.dart';
import 'services/auth_service.dart';
import 'services/device_claim_service.dart';
import 'services/api_service.dart';
import 'services/connection_controller.dart';
import 'app/app.dart';
import 'firebase_options.dart';

/// The entry point of the HelaDry Flutter application.
/// 
/// This file initializes essential services like Firebase and sets up the
/// global state management using the `Provider` package.
void main() async {
  // Ensure that Flutter's core framework is fully initialized before execution.
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase with platform-specific options.
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  // Singletons and service instances that will be shared across the app.
  final bleService = BleService();
  final fbService  = FirebaseDeviceService();
  final apiService = ApiService();
  
  // The ConnectionController coordinates transitions between Bluetooth (offline)
  // and Firebase (online) communication modes.
  final connCtrl   = ConnectionController(ble: bleService, fb: fbService, api: apiService);
  final authService = AuthService();
  final deviceClaimService = DeviceClaimService();

  runApp(
    MultiProvider(
      providers: [
        // Manages application-wide theme states (light/dark mode).
        ChangeNotifierProvider(create: (_) => ThemeController()),
        
        // Manages temporary session data like user tokens and preferences.
        ChangeNotifierProvider(create: (_) => SessionStore()),
        
        // Provides real-time Bluetooth Low Energy interaction logic.
        ChangeNotifierProvider.value(value: bleService),
        
        // Handles data synchronization with Firebase Realtime Database.
        ChangeNotifierProvider.value(value: fbService),
        
        // Interface for RESTful API calls to the backend server.
        Provider.value(value: apiService),
        
        // Global controller for managing active device connections.
        ChangeNotifierProvider.value(value: connCtrl),
        
        // Manages user authentication state (login/logout/token refreshing).
        ChangeNotifierProvider.value(value: authService),
        
        // Logic for claiming and registering new hardware devices.
        Provider.value(value: deviceClaimService),
      ],
      // The main application widget.
      child: const HelaDryApp(),
    ),
  );
}