import 'package:digidoc/config.dart';
import 'package:digidoc/firebase/auth.dart';
import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/bookinglistpage.dart';
import 'package:digidoc/pages/privacy_consent_page.dart';
import 'package:digidoc/pages/starterpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

class DoctorHome extends StatefulWidget {
  final String spec;
  const DoctorHome({super.key, required this.spec});

  @override
  State<DoctorHome> createState() => _DoctorHomeState();
}

class _DoctorHomeState extends State<DoctorHome> {
  bool _isLocating = false;
  bool _isLocated = false;
  String _userName = 'Doctor';
  Position? _currentPosition;
  final TextEditingController _scheduleController = TextEditingController(text: 'Mon-Fri 9:00 AM - 5:00 PM');
  final TextEditingController _feeController = TextEditingController(text: '500');

  @override
  void initState() {
    super.initState();
    _userName = AppConfig.mockName ?? AppConfig.mockEmail?.split('@').first ?? 'Doctor';
  }

  @override
  void dispose() {
    _scheduleController.dispose();
    _feeController.dispose();
    super.dispose();
  }

  Future<void> _signOut() async {
    await AuthService.signOut();
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const StarterPage()),
        (_) => false,
      );
    }
  }

  Future<bool> _handleLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location services are disabled.')),
        );
      }
      return false;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permissions are denied.')),
          );
        }
        return false;
      }
    }
    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location permissions permanently denied.')),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _locateMe() async {
    setState(() => _isLocating = true);
    try {
      double lat = 28.5355;
      double lon = 77.3910;
      if (await _handleLocationPermission()) {
        _currentPosition = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
        lat = _currentPosition!.latitude;
        lon = _currentPosition!.longitude;
      }

      final ok = await ApiService.updateDoctorProfile(
        specialty: widget.spec,
        latitude: lat,
        longitude: lon,
        isAvailable: true,
        availabilitySchedule: _scheduleController.text.trim().isNotEmpty
            ? _scheduleController.text.trim()
            : 'Mon-Fri 9:00 AM - 5:00 PM',
        consultationFee: int.tryParse(_feeController.text.trim()) ?? 500,
      );

      if (mounted) {
        setState(() {
          _isLocated = ok;
          _isLocating = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ok ? 'Clinic profile & location updated!' : 'Could not update profile on backend.'),
            backgroundColor: ok ? AppColors.success : AppColors.danger,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLocating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final firstName = _userName.split(' ').first;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dr. $firstName',
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          widget.spec,
                          style: const TextStyle(color: AppColors.inkMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.verified_user_outlined, color: AppColors.ink),
                    tooltip: 'Privacy & Audit',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PrivacyConsentPage()),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.logout_rounded, color: AppColors.ink),
                    tooltip: 'Sign out',
                    onPressed: _signOut,
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Clinic Visibility Violet Card
              AuroraMeshCard(
                gradient: AppGradients.nextAppointmentViolet,
                padding: const EdgeInsets.all(20),
                borderRadius: 28,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Clinic Discovery',
                          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _isLocated ? 'ACTIVE' : 'READY',
                            style: TextStyle(
                              color: _isLocated ? AppColors.success : AppColors.ink,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Publish your clinic coordinates, consultation fee, and hours to appear in patient specialist recommendations.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FrostedGlassPill(
                        onTap: _isLocating ? null : _locateMe,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: Center(
                          child: _isLocating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  _isLocated ? 'Clinic Location Updated' : 'Publish Clinic & Location',
                                  style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w800, fontSize: 13.5),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Manage Appointments Ice Blue Card
              AuroraMeshCard(
                gradient: AppGradients.iceBlueAura,
                padding: const EdgeInsets.all(20),
                borderRadius: 26,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BookingListPage()),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.calendar_month_rounded, color: AppColors.ink),
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Manage Appointments',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.ink)),
                          SizedBox(height: 3),
                          Text('Accept, decline, or review patient visits.',
                              style: TextStyle(fontSize: 12, color: AppColors.inkSecondary)),
                        ],
                      ),
                    ),
                    Icon(Icons.north_east_rounded, color: AppColors.ink),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Availability & Fee Blush Card
              AuroraMeshCard(
                gradient: AppGradients.blushRoseAura,
                padding: const EdgeInsets.all(20),
                borderRadius: 26,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Schedule & Session Fee',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.ink),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _scheduleController,
                      decoration: InputDecoration(
                        labelText: 'Availability Hours',
                        fillColor: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _feeController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Consultation Fee (₹)',
                        fillColor: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
