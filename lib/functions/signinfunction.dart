import 'package:digidoc/config.dart';
import 'package:digidoc/firebase/auth.dart';
import 'package:flutter/foundation.dart';

/// Thin wrapper around [AuthService] using simple email authentication.
class SignInFunctions {
  static Future<Map<String, dynamic>> emailSignIn(
    String email,
    String password, {
    String? role,
  }) async {
    try {
      return await AuthService.signIn(email, password, role: role);
    } catch (e) {
      debugPrint('[SignInFunctions] emailSignIn error: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> emailSignUp({
    required String email,
    required String password,
    required String name,
    required String role,
    String? specialty,
  }) async {
    try {
      return await AuthService.signUp(
        email: email,
        password: password,
        name: name,
        role: role,
        specialty: specialty,
      );
    } catch (e) {
      debugPrint('[SignInFunctions] emailSignUp error: $e');
      rethrow;
    }
  }

  static Future<void> signOut() async {
    await AuthService.signOut();
  }

  static Map<String, String?>? get currentUser {
    if (AppConfig.mockUid == null || AppConfig.mockEmail == null) return null;
    return {
      'uid': AppConfig.mockUid,
      'email': AppConfig.mockEmail,
      'name': AppConfig.mockName,
      'role': AppConfig.mockRole,
    };
  }

  static bool get isSignedIn => currentUser != null;
}
