import 'package:digidoc/config.dart';
import 'package:digidoc/firebase/auth.dart';
import 'package:digidoc/pages/doctorhomepage.dart';
import 'package:digidoc/pages/homepage.dart';
import 'package:digidoc/pages/starterpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Auth-gate page — routes restored simple-email sessions directly to Home or Starter.
class AuthGatePage extends StatefulWidget {
  const AuthGatePage({super.key});

  @override
  State<AuthGatePage> createState() => _AuthGatePageState();
}

class _AuthGatePageState extends State<AuthGatePage> {
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  Future<void> _initSession() async {
    if (AppConfig.mockRole == null) {
      await AuthService.restoreSession();
    }
    if (mounted) {
      setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  gradient: AppGradients.aiOrbBlue,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.electricBlue.withValues(alpha: 0.35),
                      blurRadius: 24,
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 32),
              ),
              const SizedBox(height: 16),
              const Text(
                'DigiDoc',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (AppConfig.mockRole == 'doctor') {
      return DoctorHome(spec: AppConfig.mockSpecialty ?? 'General Medicine');
    }
    if (AppConfig.mockRole == 'patient') {
      return const HomePage();
    }
    return const StarterPage();
  }
}
