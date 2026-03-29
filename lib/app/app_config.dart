/// Global configuration constants for the HelaDry application.
/// 
/// This class serves as a central location for environment-specific
/// variables and application-wide settings.
class AppConfig {
  /// The base URL for the backend REST API hosted on Render.
  static const String baseUrl = 'https://heladry-backend.onrender.com';

  /// The official name of the application.
  static const String appName = 'HelaDry';
  
  /// The standard prefix used for identifying HelaDry hardware devices 
  /// during Bluetooth scanning (e.g., "HELADRY-ESP32").
  static const String devicePrefix = 'HELADRY-';
}

