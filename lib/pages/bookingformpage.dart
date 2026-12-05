import 'package:digidoc/config.dart';
import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';

class BookingFormPage extends StatefulWidget {
  final Map<String, dynamic> doctor;

  const BookingFormPage({super.key, required this.doctor});

  @override
  State<BookingFormPage> createState() => _BookingFormPageState();
}

class _BookingFormPageState extends State<BookingFormPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ageController = TextEditingController(text: '28');
  final TextEditingController _notesController = TextEditingController();

  final List<DateTime> _upcomingDays = List.generate(
    10,
    (i) => DateTime.now().add(Duration(days: i)),
  );
  late DateTime _selectedDate;
  String? _selectedTime;
  String _consultationMode = 'in_person';
  List<String> _availableSlots = [
    '09:00 AM', '10:00 AM', '11:00 AM', '12:00 PM',
    '02:00 PM', '03:00 PM', '04:00 PM', '05:00 PM',
  ];
  bool _isLoadingSlots = false;
  bool _isSubmitting = false;

  static const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    _nameController.text = AppConfig.mockName ?? '';
    _selectedDate = _upcomingDays[1];
    _fetchAvailableSlots(_selectedDate);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _fetchAvailableSlots(DateTime date) async {
    setState(() => _isLoadingSlots = true);
    final dateStr =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final docId = widget.doctor['user_id']?.toString() ?? '';

    try {
      final slots = await ApiService.getDoctorSlots(docId, dateStr);
      if (mounted) {
        setState(() {
          _availableSlots = slots;
          if (_selectedTime == null || !slots.contains(_selectedTime)) {
            _selectedTime = slots.isNotEmpty ? slots.first : null;
          }
          _isLoadingSlots = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _availableSlots = [
            '09:00 AM', '10:00 AM', '11:00 AM', '12:00 PM',
            '02:00 PM', '03:00 PM', '04:00 PM', '05:00 PM',
          ];
          _selectedTime ??= _availableSlots.first;
          _isLoadingSlots = false;
        });
      }
    }
  }

  Future<void> _confirmBooking() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an available time slot.'), backgroundColor: AppColors.warning),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final dateStr =
        '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
    final docId = widget.doctor['user_id']?.toString() ?? '';
    final clinic = widget.doctor['clinic_name']?.toString() ?? 'City Hospital';
    final address = widget.doctor['address']?.toString() ?? 'Sector 10, Greater Noida';

    final result = await ApiService.createBooking(
      doctorId: docId,
      patientName: _nameController.text.trim(),
      symptoms: ['Consultation'],
      date: dateStr,
      time: _selectedTime!,
      consultationMode: _consultationMode,
      clinicAddress: '$clinic, $address',
      additionalNotes: _notesController.text.trim().isNotEmpty ? _notesController.text.trim() : null,
    );

    if (mounted) setState(() => _isSubmitting = false);

    if (result != null && mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: AppColors.success, size: 28),
              SizedBox(width: 10),
              Text('Schedule Confirmed', style: TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
          content: Text(
            'Scheduled with Dr. ${widget.doctor['name']} on $dateStr at $_selectedTime.',
            style: const TextStyle(fontSize: 14),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pop(context);
              },
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not schedule slot. Please ensure backend is running and doctor exists.'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final docName = widget.doctor['name']?.toString() ?? 'Jasmine Nelson';
    final docSpec = widget.doctor['specialty']?.toString() ?? 'Neurologist';
    final exp = widget.doctor['experience_years'] ?? 10;
    final patients = widget.doctor['patients_treated'] ?? 10000;
    final rating = widget.doctor['rating'] ?? 4.9;
    final fee = widget.doctor['consultation_fee'] ?? 500;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hero header with overlapping FrostedGlassPill nameplate (matches Screen 3!)
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.bottomCenter,
                        children: [
                          Container(
                            width: double.infinity,
                            height: 220,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: AppGradients.darkSlateHero,
                              borderRadius: BorderRadius.circular(32),
                            ),
                            child: Stack(
                              children: [
                                const Positioned(
                                  top: 0,
                                  left: 0,
                                  child: GlassBackButton(darkSurface: true),
                                ),
                                Center(
                                  child: Container(
                                    width: 112,
                                    height: 112,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.18),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 2),
                                    ),
                                    child: const Icon(Icons.person_rounded, size: 62, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            bottom: -24,
                            left: 16,
                            right: 16,
                            child: FrostedGlassPill(
                              borderRadius: 26,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                              child: Column(
                                children: [
                                  Text(
                                    'Dr. $docName',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.ink,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    docSpec,
                                    style: const TextStyle(
                                      color: AppColors.inkSecondary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 40),

                      // 3-column stat badges row (matches Screen 3)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatBadgeItem(
                            icon: Icons.workspace_premium_outlined,
                            iconColor: AppColors.ink,
                            value: '+$exp years',
                            label: 'Experience',
                          ),
                          StatBadgeItem(
                            icon: Icons.groups_outlined,
                            iconColor: AppColors.ink,
                            value: '+$patients',
                            label: 'Patients',
                          ),
                          StatBadgeItem(
                            icon: Icons.star_rounded,
                            iconColor: const Color(0xFFFACC15),
                            value: '$rating',
                            label: 'Rating',
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // Select Date horizontal day strip (matches Screen 3)
                      const Text(
                        'Select Date',
                        style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 82,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: _upcomingDays.length,
                          itemBuilder: (context, idx) {
                            final day = _upcomingDays[idx];
                            final selected = day.year == _selectedDate.year &&
                                day.month == _selectedDate.month &&
                                day.day == _selectedDate.day;
                            final wd = _weekdays[day.weekday - 1];
                            return GestureDetector(
                              onTap: () {
                                setState(() => _selectedDate = day);
                                _fetchAvailableSlots(day);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 60,
                                margin: const EdgeInsets.only(right: 10),
                                decoration: BoxDecoration(
                                  color: selected ? AppColors.ink : AppColors.surface,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.04),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      wd,
                                      style: TextStyle(
                                        color: selected ? Colors.white70 : AppColors.inkMuted,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${day.day}',
                                      style: TextStyle(
                                        color: selected ? Colors.white : AppColors.ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 22),

                      // Select Time pill chips (matches Screen 3)
                      const Text(
                        'Select Time',
                        style: TextStyle(color: AppColors.ink, fontSize: 16, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      if (_isLoadingSlots)
                        const Center(child: CircularProgressIndicator())
                      else
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: _availableSlots.map((slot) {
                            final isSelected = _selectedTime == slot;
                            return GestureDetector(
                              onTap: () => setState(() => _selectedTime = slot),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.ink : AppColors.surface,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.04),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  slot,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : AppColors.ink,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                      const SizedBox(height: 22),

                      // Patient Details & Mode
                      AuroraMeshCard(
                        padding: const EdgeInsets.all(18),
                        borderRadius: 24,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Patient Details',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _nameController,
                              decoration: const InputDecoration(labelText: 'Patient Name'),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter patient name' : null,
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _ageController,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(labelText: 'Age'),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _consultationMode,
                                    decoration: const InputDecoration(labelText: 'Mode'),
                                    items: const [
                                      DropdownMenuItem(value: 'in_person', child: Text('In-Person')),
                                      DropdownMenuItem(value: 'video', child: Text('Video Call')),
                                      DropdownMenuItem(value: 'chat', child: Text('Chat')),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) setState(() => _consultationMode = v);
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _notesController,
                              maxLines: 2,
                              decoration: const InputDecoration(labelText: 'Notes for doctor (optional)'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Aurora-mesh footer with frosted "Set Schedule" pill + fee (matches Screen 3 bottom!)
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 22, 24),
              decoration: const BoxDecoration(
                gradient: AppGradients.auroraFooter,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: FrostedGlassPill(
                      onTap: _isSubmitting ? null : _confirmBooking,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      child: Center(
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text(
                                'Set Schedule',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '₹$fee',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const Text(
                            ' / per session',
                            style: TextStyle(color: AppColors.inkMuted, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
