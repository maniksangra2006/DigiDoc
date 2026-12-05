class AppConfig {
  /// Base URL for the DigiDoc FastAPI backend.
  static String get baseUrl => 'https://digidoc-backend-l974.onrender.com';

  /// Offline/dev fallback flag when backend server is unreachable in local testing.
  static const bool useDevMode = true;

  /// Active JWT access token & session metadata (simple email auth — no Firebase).
  static String? authToken;
  static String? mockEmail;
  static String? mockName;
  static String? mockUid;
  static String? mockRole;
  static String? mockSpecialty;
}
