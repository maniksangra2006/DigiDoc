import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  static const Color background = Color(0xFFF6F7FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSoft = Color(0xFFF1F3F7);

  static const Color ink = Color(0xFF111317);
  static const Color inkSecondary = Color(0xFF565C6B);
  static const Color inkMuted = Color(0xFF8C92A3);

  static const Color electricBlue = Color(0xFF3B82F6);
  static const Color electricBlueDeep = Color(0xFF2563EB);
  static const Color skyGlow = Color(0xFF7DD3FC);

  static const Color violetPrimary = Color(0xFF7C52F4);
  static const Color violetSoft = Color(0xFFA78BFA);
  static const Color violetLight = Color(0xFFEDE8FE);

  static const Color iceBlueTint = Color(0xFFD5EEFC);
  static const Color blushPinkTint = Color(0xFFFCDDE2);
  static const Color mintTint = Color(0xFFD7F3EA);
  static const Color lavenderTint = Color(0xFFE7DFFE);

  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
}

class AppGradients {
  AppGradients._();

  static const LinearGradient iceBlueAura = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF3FAFE), Color(0xFFD3EEFC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient blushRoseAura = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFFEF5F6), Color(0xFFFBDCE2)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient lavenderAura = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF6F4FE), Color(0xFFE5DCFD)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient mintAura = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF2FCF8), Color(0xFFD6F3E8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient nextAppointmentViolet = LinearGradient(
    colors: [Color(0xFF7B52F4), Color(0xFFA589FA), Color(0xFFE8E1FE)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient aiOrbBlue = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF4F8BFF), Color(0xFF7DD3FC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient auroraFooter = LinearGradient(
    colors: [Color(0xFFD9ECFF), Color(0xFFE8DBFF), Color(0xFFFCE1EB)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient darkSlateHero = LinearGradient(
    colors: [Color(0xFF4A5058), Color(0xFF6B7280), Color(0xFF8A919C)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.violetPrimary,
        surface: AppColors.surface,
        primary: AppColors.ink,
        secondary: AppColors.electricBlue,
      ),
      fontFamily: 'SF Pro Display',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: AppColors.ink),
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceSoft,
        hintStyle: const TextStyle(color: AppColors.inkMuted, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: AppColors.ink, width: 1.4),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
    );
  }
}
