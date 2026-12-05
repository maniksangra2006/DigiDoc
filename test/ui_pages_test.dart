import 'package:digidoc/pages/bookingformpage.dart';
import 'package:digidoc/pages/doctorsigninpage.dart';
import 'package:digidoc/pages/health_assistant_page.dart';
import 'package:digidoc/pages/homepage.dart';
import 'package:digidoc/pages/medical_reports_page.dart';
import 'package:digidoc/pages/singninpage.dart';
import 'package:digidoc/pages/starterpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('StarterPage renders glassmorphic role selector', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const StarterPage()));
    expect(find.text('Doctor'), findsOneWidget);
    expect(find.text('Patient'), findsOneWidget);
    expect(find.textContaining('DigiDoc'), findsWidgets);
  });

  testWidgets('SignInPage renders simple email login without Firebase', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const SignInPage()));
    expect(find.text('Email Address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign In'), findsWidgets);
  });

  testWidgets('DoctorSignIn renders doctor email portal', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const DoctorSignIn()));
    expect(find.text('Clinician Portal'), findsOneWidget);
    expect(find.text('Email Address'), findsOneWidget);
  });

  testWidgets('HomePage renders greeting, organ tiles, and floating nav bar', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const HomePage()));
    expect(find.text('How are you today?'), findsOneWidget);
    expect(find.text('Heart Analysis'), findsOneWidget);
    expect(find.text('Lung Analysis'), findsOneWidget);
  });

  testWidgets('BookingFormPage renders frosted nameplate, date strip, and Set Schedule footer', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const BookingFormPage(
          doctor: {
            'user_id': 'doc_1',
            'name': 'Jasmine Nelson',
            'specialty': 'Neurologist',
            'experience_years': 10,
            'patients_treated': 10000,
            'rating': 4.9,
            'consultation_fee': 200,
          },
        ),
      ),
    );
    expect(find.text('Dr. Jasmine Nelson'), findsOneWidget);
    expect(find.text('Select Date'), findsOneWidget);
    expect(find.text('Select Time'), findsOneWidget);
    expect(find.text('Set Schedule'), findsOneWidget);
  });

  testWidgets('HealthAssistantPage and MedicalReportsPage render cleanly', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const HealthAssistantPage()));
    expect(find.text('AI Health Assistant'), findsOneWidget);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme, home: const MedicalReportsPage()));
    expect(find.text('Medical Reports'), findsOneWidget);
  });
}
