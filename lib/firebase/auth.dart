import 'package:digidoc/config.dart';
import 'package:digidoc/functions/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simple Email & Password Authentication Service (Firebase removed).
class AuthService {
  /// Registers a new user with email, password, name, and role on the FastAPI backend.
  static Future<Map<String, dynamic>> signUp({
    required String email,
    required String password,
    required String name,
    required String role,
    String? specialty,
    bool consentAccepted = true,
  }) async {
    final res = await ApiService.registerEmail(
      email: email,
      password: password,
      name: name,
      role: role,
      specialty: specialty,
      consentAccepted: consentAccepted,
    );

    final token = res['access_token'] as String?;
    final user = (res['user'] as Map<String, dynamic>?) ?? {};
    await saveLocalSession(
      uid: user['id'] as String? ?? '${role}_${email.hashCode.abs()}',
      email: user['email'] as String? ?? email,
      name: user['name'] as String? ?? name,
      role: user['role'] as String? ?? role,
      specialty: user['specialty'] as String? ?? specialty,
      token: token,
    );
    return res;
  }

  /// Signs an existing user in using simple email + password authentication.
  static Future<Map<String, dynamic>> signIn(
    String email,
    String password, {
    String? role,
  }) async {
    final res = await ApiService.loginEmail(
      email: email,
      password: password,
      role: role,
    );

    final token = res['access_token'] as String?;
    final user = (res['user'] as Map<String, dynamic>?) ?? {};
    await saveLocalSession(
      uid: user['id'] as String? ?? 'user_${email.hashCode.abs()}',
      email: user['email'] as String? ?? email,
      name: user['name'] as String? ?? email.split('@').first,
      role: user['role'] as String? ?? role ?? 'patient',
      specialty: user['specialty'] as String?,
      token: token,
    );
    return res;
  }

  /// Persists local JWT & session details to SharedPreferences.
  static Future<void> saveLocalSession({
    required String uid,
    required String email,
    required String name,
    required String role,
    String? specialty,
    String? token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_uid', uid);
    await prefs.setString('session_email', email);
    await prefs.setString('session_name', name);
    await prefs.setString('session_role', role);
    if (token != null && token.isNotEmpty) {
      await prefs.setString('session_token', token);
    } else {
      await prefs.remove('session_token');
    }
    if (specialty != null && specialty.isNotEmpty) {
      await prefs.setString('session_specialty', specialty);
    } else {
      await prefs.remove('session_specialty');
    }

    AppConfig.authToken = token;
    AppConfig.mockUid = uid;
    AppConfig.mockEmail = email;
    AppConfig.mockName = name;
    AppConfig.mockRole = role;
    AppConfig.mockSpecialty = specialty;
  }

  /// Restores session details from SharedPreferences on application startup.
  static Future<bool> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('session_uid');
    final email = prefs.getString('session_email');
    final name = prefs.getString('session_name');
    final role = prefs.getString('session_role');
    final specialty = prefs.getString('session_specialty');
    final token = prefs.getString('session_token');

    if (uid != null && email != null && name != null && role != null) {
      AppConfig.authToken = token;
      AppConfig.mockUid = uid;
      AppConfig.mockEmail = email;
      AppConfig.mockName = name;
      AppConfig.mockRole = role;
      AppConfig.mockSpecialty = specialty;
      return true;
    }
    return false;
  }

  /// Clears any stored session credentials.
  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_uid');
    await prefs.remove('session_email');
    await prefs.remove('session_name');
    await prefs.remove('session_role');
    await prefs.remove('session_specialty');
    await prefs.remove('session_token');

    AppConfig.authToken = null;
    AppConfig.mockUid = null;
    AppConfig.mockEmail = null;
    AppConfig.mockName = null;
    AppConfig.mockRole = null;
    AppConfig.mockSpecialty = null;
  }

  static Future<void> signOut() async {
    await clearSession();
  }
}
