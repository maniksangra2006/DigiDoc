import 'package:digidoc/config.dart';
import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';

class BookingListPage extends StatefulWidget {
  const BookingListPage({super.key});

  @override
  State<BookingListPage> createState() => _BookingListPageState();
}

class _BookingListPageState extends State<BookingListPage> {
  late Future<List<Map<String, dynamic>>> _bookingsFuture;
  String _userRole = 'patient';

  @override
  void initState() {
    super.initState();
    _userRole = AppConfig.mockRole ?? 'patient';
    _fetchBookings();
  }

  void _fetchBookings() {
    setState(() {
      _bookingsFuture = ApiService.getBookings();
    });
  }

  Future<void> _updateStatus(int bookingId, String newStatus) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final result = await ApiService.updateBookingStatus(bookingId, newStatus);
      if (mounted) {
        Navigator.pop(context);
        if (result != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Appointment $newStatus.'), backgroundColor: AppColors.success),
          );
          _fetchBookings();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to update status.'), backgroundColor: AppColors.danger),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Status update error: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed':
        return AppColors.success;
      case 'cancelled':
        return AppColors.danger;
      default:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  const GlassBackButton(),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Appointments',
                          style: TextStyle(color: AppColors.ink, fontSize: 21, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Scheduled visits & status updates',
                          style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: AppColors.ink),
                    onPressed: _fetchBookings,
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _bookingsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text('Failed to load appointments: ${snapshot.error}', textAlign: TextAlign.center),
                      ),
                    );
                  }

                  final list = snapshot.data ?? [];
                  if (list.isEmpty) {
                    return Center(
                      child: AuroraMeshCard(
                        gradient: AppGradients.lavenderAura,
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today_rounded, size: 42, color: AppColors.violetPrimary),
                            const SizedBox(height: 12),
                            const Text('No scheduled appointments', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 6),
                            Text(
                              _userRole == 'doctor'
                                  ? 'Patient consultation requests will appear here.'
                                  : 'Select a specialist to schedule your visit.',
                              style: const TextStyle(color: AppColors.inkSecondary, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final b = list[index];
                      final int bookingId = b['id'] ?? 0;
                      final String docId = b['doctor_id'] ?? '';
                      final String patient = b['patient_name'] ?? 'Patient';
                      final String date = b['date'] ?? '';
                      final String time = b['time'] ?? '';
                      final String status = b['status'] ?? 'pending';
                      final String clinic = b['clinic_address'] ?? 'City Hospital';
                      final String? notes = b['additional_notes'];
                      final isFirst = index == 0;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: AuroraMeshCard(
                          gradient: isFirst
                              ? AppGradients.nextAppointmentViolet
                              : (index % 2 == 1 ? AppGradients.iceBlueAura : AppGradients.blushRoseAura),
                          padding: const EdgeInsets.all(18),
                          borderRadius: 26,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '$date · $time',
                                    style: TextStyle(
                                      color: isFirst ? Colors.white : AppColors.ink,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.85),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      status.toUpperCase(),
                                      style: TextStyle(
                                        color: _getStatusColor(status),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                _userRole == 'doctor' ? 'Patient: $patient' : 'Specialist: $docId',
                                style: TextStyle(
                                  color: isFirst ? Colors.white : AppColors.ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                clinic,
                                style: TextStyle(
                                  color: isFirst ? Colors.white.withValues(alpha: 0.88) : AppColors.inkSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              if (notes != null && notes.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Notes: $notes',
                                  style: TextStyle(
                                    color: isFirst ? Colors.white.withValues(alpha: 0.85) : AppColors.inkMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                              if (status.toLowerCase() == 'pending') ...[
                                const SizedBox(height: 14),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (_userRole == 'doctor') ...[
                                      ElevatedButton(
                                        onPressed: () => _updateStatus(bookingId, 'confirmed'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.success,
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                        ),
                                        child: const Text('Accept', style: TextStyle(fontSize: 12)),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    FrostedGlassPill(
                                      onTap: () => _updateStatus(bookingId, 'cancelled'),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                      child: Text(
                                        _userRole == 'doctor' ? 'Decline' : 'Cancel',
                                        style: const TextStyle(color: AppColors.danger, fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
