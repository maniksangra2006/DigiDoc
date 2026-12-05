import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/bookingformpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:geoflutterfire_plus/geoflutterfire_plus.dart';
import 'package:maps_launcher/maps_launcher.dart';
import 'package:url_launcher/url_launcher.dart';

class DoctorListPage extends StatefulWidget {
  final String specialty;
  final GeoFirePoint userLocation;

  const DoctorListPage({
    super.key,
    required this.specialty,
    required this.userLocation,
  });

  @override
  State<DoctorListPage> createState() => _DoctorListPageState();
}

class _DoctorListPageState extends State<DoctorListPage> {
  final TextEditingController _queryController = TextEditingController();
  final TextEditingController _budgetController = TextEditingController();
  String _consultationMode = 'any';
  double _maxDistance = 20.0;
  int _currentTab = 0; // 0 = List, 1 = Map
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _doctors = [];

  @override
  void initState() {
    super.initState();
    _fetchRecommendedDoctors();
  }

  @override
  void dispose() {
    _queryController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _fetchRecommendedDoctors() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final spec = widget.specialty.toLowerCase() == 'general' ? null : widget.specialty;
      final budget = int.tryParse(_budgetController.text.trim());
      final rec = await ApiService.recommendDoctors(
        query: _queryController.text.trim().isNotEmpty ? _queryController.text.trim() : null,
        specialty: spec,
        latitude: widget.userLocation.latitude,
        longitude: widget.userLocation.longitude,
        maxDistanceKm: _maxDistance,
        consultationMode: _consultationMode,
        maxBudget: budget,
      );
      final list = (rec['recommendations'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          [];
      if (mounted) {
        setState(() {
          _doctors = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceFirst('Exception: ', '');
          _loading = false;
        });
      }
    }
  }

  Future<void> _makeCall(String phone) async {
    final Uri url = Uri.parse('tel:${phone.replaceAll(' ', '')}');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not launch dialer for $phone')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  const GlassBackButton(),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.specialty} Specialists',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.ink, fontSize: 19, fontWeight: FontWeight.w800),
                        ),
                        const Text(
                          'Deterministic explainable ranking',
                          style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: AppColors.ink),
                    onPressed: _fetchRecommendedDoctors,
                  ),
                ],
              ),
            ),

            // Search & Filter Bar (Phase 4 inputs)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: AuroraMeshCard(
                padding: const EdgeInsets.all(14),
                borderRadius: 22,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _queryController,
                            onSubmitted: (_) => _fetchRecommendedDoctors(),
                            decoration: const InputDecoration(
                              hintText: 'e.g. neurologist under 800 video...',
                              prefixIcon: Icon(Icons.search_rounded, size: 20),
                              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 92,
                          child: TextField(
                            controller: _budgetController,
                            keyboardType: TextInputType.number,
                            onSubmitted: (_) => _fetchRecommendedDoctors(),
                            decoration: const InputDecoration(
                              hintText: '₹ Max',
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ...['any', 'in_person', 'video'].map((mode) {
                          final selected = _consultationMode == mode;
                          final label = mode == 'any'
                              ? 'All'
                              : mode == 'in_person'
                                  ? 'Clinic'
                                  : 'Video';
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () {
                                setState(() => _consultationMode = mode);
                                _fetchRecommendedDoctors();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: selected ? AppColors.ink : AppColors.surfaceSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: selected ? Colors.white : AppColors.inkSecondary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        const Spacer(),
                        GestureDetector(
                          onTap: () {
                            setState(() => _maxDistance = _maxDistance == 20.0 ? 50.0 : 20.0);
                            _fetchRecommendedDoctors();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.violetLight,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '≤ ${_maxDistance.round()} km',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.violetPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // List / Map Toggle Pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _currentTab = 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _currentTab == 0 ? AppColors.ink : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Center(
                            child: Text(
                              'List View (${_doctors.length})',
                              style: TextStyle(
                                color: _currentTab == 0 ? Colors.white : AppColors.inkMuted,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _currentTab = 1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: _currentTab == 1 ? AppColors.ink : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Center(
                            child: Text(
                              'Map View',
                              style: TextStyle(
                                color: _currentTab == 1 ? Colors.white : AppColors.inkMuted,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!, textAlign: TextAlign.center))
                      : _doctors.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching specialists found within your filters.',
                                style: TextStyle(color: AppColors.inkMuted),
                              ),
                            )
                          : _currentTab == 1
                              ? _buildMapView()
                              : ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                                  itemCount: _doctors.length,
                                  itemBuilder: (context, index) => _buildDoctorCard(_doctors[index], index),
                                ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDoctorCard(Map<String, dynamic> doc, int index) {
    final String name = doc['name'] ?? 'Doctor';
    final String spec = doc['specialty'] ?? widget.specialty;
    final double? distance = (doc['distance'] as num?)?.toDouble();
    final String phone = doc['phone'] ?? '+91 9876543210';
    final double rating = (doc['rating'] as num?)?.toDouble() ?? 4.8;
    final int fee = (doc['consultation_fee'] as num?)?.toInt() ?? 500;
    final int exp = (doc['experience_years'] as num?)?.toInt() ?? 8;
    final double? matchScore = (doc['match_score'] as num?)?.toDouble();
    final List<dynamic> reasons = (doc['ranking_reasons'] as List?) ?? [];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AuroraMeshCard(
        gradient: index % 2 == 0 ? AppGradients.iceBlueAura : AppGradients.blushRoseAura,
        padding: const EdgeInsets.all(18),
        borderRadius: 28,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: const Icon(Icons.person_rounded, color: AppColors.ink, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dr. $name',
                        style: const TextStyle(color: AppColors.ink, fontSize: 16.5, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        spec,
                        style: const TextStyle(color: AppColors.inkSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (matchScore != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${matchScore.round()}/100 Match',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.violetPrimary),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('+$exp yrs Exp', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                Text('★ $rating Rating', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                if (distance != null)
                  Text('${distance.toStringAsFixed(1)} km', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                Text('₹$fee', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ],
            ),
            if (reasons.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: reasons.take(3).map((r) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      r.toString(),
                      style: const TextStyle(fontSize: 10.5, color: AppColors.inkSecondary, fontWeight: FontWeight.w600),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FrostedGlassPill(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => BookingFormPage(doctor: doc)),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: const Center(
                      child: Text(
                        'Set Schedule',
                        style: TextStyle(color: AppColors.ink, fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => _makeCall(phone),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.call_outlined, size: 18, color: AppColors.ink),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    final lat = (doc['latitude'] as num?)?.toDouble();
                    final lon = (doc['longitude'] as num?)?.toDouble();
                    if (lat != null && lon != null) {
                      MapsLauncher.launchCoordinates(lat, lon, name);
                    }
                  },
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.location_on_outlined, size: 18, color: AppColors.ink),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapView() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: AuroraMeshCard(
        gradient: AppGradients.iceBlueAura,
        padding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.my_location_rounded, color: AppColors.electricBlue, size: 28),
                SizedBox(height: 4),
                Text('You', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
            ..._doctors.map((doc) {
              final lat = (doc['latitude'] as num?)?.toDouble();
              final lon = (doc['longitude'] as num?)?.toDouble();
              if (lat == null || lon == null) return const SizedBox.shrink();
              final double latDiff = lat - widget.userLocation.latitude;
              final double lonDiff = lon - widget.userLocation.longitude;
              return Positioned(
                top: (140.0 + (latDiff * 4000.0)).clamp(20.0, 320.0),
                left: (140.0 + (lonDiff * 4000.0)).clamp(20.0, 260.0),
                child: GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => BookingFormPage(doctor: doc)),
                  ),
                  child: FrostedGlassPill(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_rounded, color: AppColors.violetPrimary, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          'Dr. ${doc['name'].toString().split(' ').last}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
