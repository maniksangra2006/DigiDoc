import 'package:digidoc/config.dart';
import 'package:digidoc/firebase/auth.dart';
import 'package:digidoc/pages/doctorhomepage.dart';
import 'package:digidoc/pages/starterpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_typeahead/flutter_typeahead.dart';

class DoctorSignIn extends StatefulWidget {
  const DoctorSignIn({super.key});

  @override
  State<DoctorSignIn> createState() => _DoctorSignInState();
}

class _DoctorSignInState extends State<DoctorSignIn> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _specController = TextEditingController();

  bool _isLoading = false;
  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String _specialty = '';

  final List<String> _specialties = [
    'Cardiologist', 'Neurologist', 'Pulmonologist', 'Hematologist',
    'Endocrinologist', 'Gastroenterologist', 'Hepatologist', 'Dermatologist',
    'Nephrologist', 'General Physician', 'Pneumonia', 'Gastroenteritis',
    'Migraine', 'Tuberculosis', 'Varicose veins', 'Hepatitis D', 'AIDS',
    'Malaria', 'Hepatitis E', 'Arthritis', 'Hepatitis A',
    'Paralysis (brain hemorrhage)', 'Dimorphic hemmorhoids(piles)', 'Psoriasis',
    'GERD', 'Heart attack', 'Allergy', 'Common Cold', 'Hypothyroidism',
    'Impetigo', 'Fungal infection', 'Urinary tract infection',
    '(vertigo) Paroymsal Positional Vertigo', 'Chicken pox', 'Drug Reaction',
    'Hypoglycemia', 'Diabetes', 'Alcoholic hepatitis', 'Chronic cholestasis',
    'Acne', 'Hepatitis C', 'Osteoarthristis', 'Peptic ulcer diseae',
    'Cervical spondylosis', 'Jaundice', 'Bronchial Asthma', 'Hepatitis B',
    'Hypertension', 'Dengue', 'Typhoid', 'Hyperthyroidism',
  ];

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _confirmPasswordController.dispose();
    _specController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isSignUp && _specialty.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select your medical specialty to register.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final name = _nameController.text.trim();

    setState(() => _isLoading = true);
    try {
      Map<String, dynamic> res;
      if (_isSignUp) {
        res = await AuthService.signUp(
          email: email,
          password: password,
          name: name,
          role: 'doctor',
          specialty: _specialty,
        );
      } else {
        res = await AuthService.signIn(email, password, role: 'doctor');
      }

      final user = (res['user'] as Map<String, dynamic>?) ?? {};
      final finalSpec = (user['specialty'] as String?) ??
          (_specialty.isNotEmpty ? _specialty : 'General Medicine');

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => DoctorHome(spec: finalSpec)),
          (_) => false,
        );
      }
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      final isNetworkError = msg.contains('SocketException') ||
          msg.contains('ClientException') ||
          msg.contains('Failed host lookup') ||
          msg.contains('Connection refused');

      if (AppConfig.useDevMode && isNetworkError) {
        final fallbackSpec = _specialty.isNotEmpty ? _specialty : 'General Medicine';
        await AuthService.saveLocalSession(
          uid: 'local_doctor_${email.hashCode.abs()}',
          email: email,
          name: name.isNotEmpty ? name : email.split('@').first,
          role: 'doctor',
          specialty: fallbackSpec,
        );
        if (mounted) {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => DoctorHome(spec: fallbackSpec)),
            (_) => false,
          );
        }
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GlassBackButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const StarterPage()),
                ),
              ),
              const SizedBox(height: 16),

              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomLeft,
                children: [
                  AuroraMeshCard(
                    gradient: AppGradients.iceBlueAura,
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 34),
                    borderRadius: 30,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Clinician Portal',
                              style: TextStyle(
                                color: AppColors.electricBlueDeep,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'Email Auth',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ink),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _isSignUp ? 'Doctor\nRegistration' : 'Doctor Portal\nEmail Sign In',
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            letterSpacing: -0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Positioned(
                    bottom: -16,
                    left: 22,
                    child: FrostedGlassPill(
                      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                      child: Text(
                        'DigiDoc Specialist',
                        style: TextStyle(color: AppColors.ink, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 32),

              AuroraMeshCard(
                padding: const EdgeInsets.all(22),
                borderRadius: 28,
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _isSignUp = false),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  decoration: BoxDecoration(
                                    color: !_isSignUp ? AppColors.ink : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Sign In',
                                      style: TextStyle(
                                        color: !_isSignUp ? Colors.white : AppColors.inkMuted,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () => setState(() => _isSignUp = true),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(vertical: 11),
                                  decoration: BoxDecoration(
                                    color: _isSignUp ? AppColors.ink : Colors.transparent,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'Sign Up',
                                      style: TextStyle(
                                        color: _isSignUp ? Colors.white : AppColors.inkMuted,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      if (_isSignUp) ...[
                        const Text('Doctor Name', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            hintText: 'Jasmine Nelson',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                          validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name' : null,
                        ),
                        const SizedBox(height: 16),

                        const Text('Medical Specialty', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 8),
                        TypeAheadField<String>(
                          controller: _specController,
                          suggestionsCallback: (pattern) => _specialties
                              .where((s) => s.toLowerCase().contains(pattern.toLowerCase()))
                              .toList(),
                          builder: (context, controller, focusNode) => TextFormField(
                            controller: controller,
                            focusNode: focusNode,
                            decoration: const InputDecoration(
                              hintText: 'Select specialty (e.g. Neurologist)',
                              prefixIcon: Icon(Icons.medical_services_outlined),
                            ),
                            onChanged: (v) => _specialty = v.trim(),
                            validator: (v) => (_specialty.isEmpty && (v == null || v.trim().isEmpty))
                                ? 'Select a medical specialty'
                                : null,
                          ),
                          itemBuilder: (context, s) => ListTile(
                            leading: const Icon(Icons.local_hospital_outlined, size: 18),
                            title: Text(s, style: const TextStyle(fontSize: 14)),
                          ),
                          onSelected: (s) {
                            setState(() => _specialty = s);
                            _specController.text = s;
                          },
                        ),
                        const SizedBox(height: 16),
                      ],

                      const Text('Email Address', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          hintText: 'doctor@example.com',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Enter your email';
                          if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,}$').hasMatch(v.trim())) {
                            return 'Enter a valid email address';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),

                      const Text('Password', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          hintText: '••••••••',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            icon: Icon(_obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                          ),
                        ),
                        validator: (v) => (v == null || v.length < 6) ? 'Minimum 6 characters' : null,
                      ),

                      if (_isSignUp) ...[
                        const SizedBox(height: 16),
                        const Text('Confirm Password', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _confirmPasswordController,
                          obscureText: _obscureConfirmPassword,
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(_obscureConfirmPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                              onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                            ),
                          ),
                          validator: (v) => v != _passwordController.text ? 'Passwords do not match' : null,
                        ),
                      ],

                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _handleSubmit,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : Text(_isSignUp ? 'Create Doctor Account' : 'Sign In'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
