import 'package:digidoc/config.dart';
import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/bookingformpage.dart';
import 'package:digidoc/pages/bookinglistpage.dart';
import 'package:digidoc/pages/doctorlistpage.dart';
import 'package:digidoc/pages/health_assistant_page.dart';
import 'package:digidoc/pages/medical_reports_page.dart';
import 'package:digidoc/pages/privacy_consent_page.dart';
import 'package:digidoc/pages/symptomsscreen.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:geoflutterfire_plus/geoflutterfire_plus.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _firstName = 'there';
  List<Map<String, dynamic>> _featuredDoctors = [];
  Map<String, dynamic>? _nextBooking;
  final Set<String> _favorites = {};

  @override
  void initState() {
    super.initState();
    final full = AppConfig.mockName ?? AppConfig.mockEmail?.split('@').first ?? 'there';
    _firstName = full.split(' ').first;
    _loadDashboardData();
  }

  String _greetingWord() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Morning';
    if (hour < 17) return 'Afternoon';
    return 'Evening';
  }

  Future<void> _loadDashboardData() async {
    try {
      final rec = await ApiService.recommendDoctors(
        latitude: 28.5355,
        longitude: 77.3910,
      );
      final list = (rec['recommendations'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          [];
      if (mounted && list.isNotEmpty) {
        setState(() => _featuredDoctors = list.take(4).toList());
      }
    } catch (_) {}

    try {
      final bookings = await ApiService.getBookings();
      if (mounted && bookings.isNotEmpty) {
        final active = bookings.firstWhere(
          (b) => (b['status']?.toString().toLowerCase() ?? '') != 'cancelled',
          orElse: () => bookings.first,
        );
        setState(() => _nextBooking = active);
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _displayDoctors {
    if (_featuredDoctors.isNotEmpty) return _featuredDoctors;
    return [
      {
        'user_id': 'preview_doc_1',
        'name': 'Nicky Cooper',
        'specialty': 'Heart Analysis',
        'experience_years': 8,
        'patients_treated': 10000,
        'consultation_fee': 500,
        'rating': 4.9,
        'clinic_name': 'Heart & Vascular Center',
        'address': 'Sector 10, Greater Noida',
        'latitude': 28.5355,
        'longitude': 77.3910,
      },
      {
        'user_id': 'preview_doc_2',
        'name': 'Matt Johan',
        'specialty': 'Lung Analysis',
        'experience_years': 6,
        'patients_treated': 6400,
        'consultation_fee': 450,
        'rating': 4.8,
        'clinic_name': 'Pulmonary Care Clinic',
        'address': 'Sector 18, Noida',
        'latitude': 28.5700,
        'longitude': 77.3200,
      },
    ];
  }

  void _openAiHubSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: AuroraMeshCard(
          gradient: AppGradients.lavenderAura,
          padding: const EdgeInsets.all(20),
          borderRadius: 30,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DigiDoc AI Workflows',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
              const SizedBox(height: 14),
              _HubTile(
                icon: Icons.auto_awesome_rounded,
                title: 'AI Health Coordinator',
                subtitle: 'Multi-step assistant (RAG, reports & specialists)',
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const HealthAssistantPage()));
                },
              ),
              const SizedBox(height: 10),
              _HubTile(
                icon: Icons.analytics_outlined,
                title: 'Symptom Checker (SHAP)',
                subtitle: 'Structured symptoms + Logistic Regression explanations',
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SymptomsScreen()));
                },
              ),
              const SizedBox(height: 10),
              _HubTile(
                icon: Icons.description_outlined,
                title: 'Medical Report Analyzer',
                subtitle: 'Extract lab units, ranges & plain-language context',
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const MedicalReportsPage()));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doctors = _displayDoctors;

    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadDashboardData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top greeting header matching reference mockup
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_greetingWord()} $_firstName',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'How are you today?',
                            style: TextStyle(
                              color: AppColors.inkMuted,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const HealthAssistantPage()),
                      ),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const Icon(Icons.notifications_none_rounded, color: AppColors.ink, size: 22),
                            Positioned(
                              top: 11,
                              right: 12,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppColors.danger,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const PrivacyConsentPage()),
                      ),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: AppGradients.lavenderAura,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            _firstName.isNotEmpty ? _firstName[0].toUpperCase() : 'D',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Organ / System Quick Analysis Carousel (matches mockup top tiles)
                SizedBox(
                  height: 136,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      OrganAnalysisTile(
                        title: 'Heart Analysis',
                        icon: Icons.favorite_rounded,
                        accentColor: const Color(0xFFE11D48),
                        backgroundTint: const Color(0xFFFED7DF),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DoctorListPage(
                              specialty: 'Cardiologist',
                              userLocation: GeoFirePoint(28.5355, 77.3910),
                            ),
                          ),
                        ),
                      ),
                      OrganAnalysisTile(
                        title: 'Lung Analysis',
                        icon: Icons.air_rounded,
                        accentColor: const Color(0xFFFB7185),
                        backgroundTint: const Color(0xFFFDE2E6),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SymptomsScreen(),
                          ),
                        ),
                      ),
                      OrganAnalysisTile(
                        title: 'Lab Reports',
                        icon: Icons.biotech_rounded,
                        accentColor: AppColors.violetPrimary,
                        backgroundTint: AppColors.lavenderTint,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MedicalReportsPage(),
                          ),
                        ),
                      ),
                      OrganAnalysisTile(
                        title: 'Neuro & Pain',
                        icon: Icons.psychology_alt_rounded,
                        accentColor: AppColors.electricBlue,
                        backgroundTint: AppColors.iceBlueTint,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DoctorListPage(
                              specialty: 'Neurologist',
                              userLocation: GeoFirePoint(28.5355, 77.3910),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Dual Aura Specialist Cards Carousel (Ice Blue & Blush Rose)
                SizedBox(
                  height: 238,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: doctors.length,
                    itemBuilder: (context, idx) {
                      final doc = doctors[idx];
                      final isBlue = idx % 2 == 0;
                      final docId = doc['user_id']?.toString() ?? '$idx';
                      final isFav = _favorites.contains(docId);

                      return Container(
                        width: 248,
                        margin: const EdgeInsets.only(right: 14),
                        child: AuroraMeshCard(
                          gradient: isBlue ? AppGradients.iceBlueAura : AppGradients.blushRoseAura,
                          padding: const EdgeInsets.all(16),
                          borderRadius: 28,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 10,
                                    ),
                                  ],
                                ),
                                child: const Icon(Icons.person_rounded, color: AppColors.ink, size: 24),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Dr. ${doc['name']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                doc['specialty']?.toString() ?? 'Specialist',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _MiniDocStat(
                                    value: '+${doc['experience_years'] ?? 5} yrs',
                                    label: 'Experience',
                                  ),
                                  _MiniDocStat(
                                    value: '${doc['rating'] ?? 4.8}',
                                    label: 'Rating',
                                  ),
                                  _MiniDocStat(
                                    value: '₹${doc['consultation_fee'] ?? 500}',
                                    label: 'Per session',
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Row(
                                children: [
                                  Expanded(
                                    child: FrostedGlassPill(
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => BookingFormPage(doctor: doc),
                                        ),
                                      ),
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      child: const Center(
                                        child: Text(
                                          'Set Schedule',
                                          style: TextStyle(
                                            color: AppColors.ink,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        if (isFav) {
                                          _favorites.remove(docId);
                                        } else {
                                          _favorites.add(docId);
                                        }
                                      });
                                    },
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.78),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white),
                                      ),
                                      child: Icon(
                                        isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                        size: 18,
                                        color: isFav ? AppColors.danger : AppColors.ink,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 18),

                // Next Appointment Vibrant Violet Card (matches bottom card in mockup)
                _buildNextAppointmentBanner(),

                const SizedBox(height: 16),

                // Compact Quick Actions Row for Symptom Predictor & AI Assistant
                Row(
                  children: [
                    Expanded(
                      child: AuroraMeshCard(
                        gradient: AppGradients.mintAura,
                        padding: const EdgeInsets.all(16),
                        borderRadius: 22,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const SymptomsScreen()),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.health_and_safety_rounded, color: AppColors.ink, size: 22),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Check Symptoms\n& SHAP Explain',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AuroraMeshCard(
                        gradient: AppGradients.lavenderAura,
                        padding: const EdgeInsets.all(16),
                        borderRadius: 22,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const HealthAssistantPage()),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.auto_awesome_rounded, color: AppColors.violetPrimary, size: 22),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'AI Coordinator\n& Medical RAG',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: FloatingGlassNavBar(
        currentIndex: 0,
        onCenterAiTap: _openAiHubSheet,
        onTap: (index) {
          if (index == 1) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DoctorListPage(
                  specialty: 'General',
                  userLocation: GeoFirePoint(28.5355, 77.3910),
                ),
              ),
            );
          } else if (index == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MedicalReportsPage()),
            );
          } else if (index == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BookingListPage()),
            );
          }
        },
      ),
    );
  }

  Widget _buildNextAppointmentBanner() {
    final booking = _nextBooking;
    if (booking != null) {
      return AuroraMeshCard(
        gradient: AppGradients.nextAppointmentViolet,
        padding: const EdgeInsets.all(20),
        borderRadius: 28,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BookingListPage()),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Next Appointment',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    booking['status']?.toString().toUpperCase() ?? 'SCHEDULED',
                    style: const TextStyle(color: AppColors.ink, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: const Icon(Icons.medical_services_rounded, color: AppColors.violetPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Doctor #${booking['doctor_id']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      Text(
                        booking['clinic_address']?.toString() ?? 'Clinic Consultation',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                _BannerChip(text: booking['time']?.toString() ?? '10:00 AM'),
                const SizedBox(width: 6),
                _BannerChip(text: booking['date']?.toString() ?? ''),
                const Spacer(),
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.ink),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return AuroraMeshCard(
      gradient: AppGradients.nextAppointmentViolet,
      padding: const EdgeInsets.all(20),
      borderRadius: 28,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SymptomsScreen()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'AI Health Checkup',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Available now',
                  style: TextStyle(color: AppColors.ink, fontSize: 10, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Predict symptom patterns with SHAP explanations or analyze your lab report with grounded WHO/NIH sources.',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              _BannerChip(text: 'SHAP Explainable'),
              SizedBox(width: 6),
              _BannerChip(text: 'WHO / NIH RAG'),
              Spacer(),
              CircleAvatar(
                radius: 18,
                backgroundColor: Colors.white,
                child: Icon(Icons.arrow_forward_rounded, size: 18, color: AppColors.ink),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniDocStat extends StatelessWidget {
  final String value;
  final String label;

  const _MiniDocStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(color: AppColors.ink, fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        Text(
          label,
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 10),
        ),
      ],
    );
  }
}

class _BannerChip extends StatelessWidget {
  final String text;
  const _BannerChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _HubTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HubTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.violetLight,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: AppColors.violetPrimary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text(subtitle, style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
                ],
              ),
            ),
            const Icon(Icons.north_east_rounded, size: 16, color: AppColors.inkMuted),
          ],
        ),
      ),
    );
  }
}
