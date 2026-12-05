import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/predictedpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:geoflutterfire_plus/geoflutterfire_plus.dart';
import 'package:geolocator/geolocator.dart';

class SymptomsScreen extends StatefulWidget {
  const SymptomsScreen({super.key});

  @override
  State<SymptomsScreen> createState() => _SymptomsScreenState();
}

class _SymptomsScreenState extends State<SymptomsScreen> {
  List<Map<String, dynamic>> _allSymptoms = [];
  List<Map<String, dynamic>> _filteredSymptoms = [];
  final List<String> _selectedSymptoms = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _severity = 'moderate';
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _durationController = TextEditingController(text: '2');

  @override
  void initState() {
    super.initState();
    _loadSymptoms();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _loadSymptoms() async {
    try {
      final symptoms = await ApiService.fetchSymptoms();
      if (mounted) {
        setState(() {
          _allSymptoms = symptoms;
          _filteredSymptoms = symptoms;
          _isLoading = false;
        });
      }
    } catch (_) {
      final fallback = [
        {"id": "1", "name": "itching", "display_name": "Itching", "category": "Dermatological"},
        {"id": "2", "name": "skin_rash", "display_name": "Skin Rash", "category": "Dermatological"},
        {"id": "3", "name": "continuous_sneezing", "display_name": "Continuous Sneezing", "category": "Respiratory"},
        {"id": "4", "name": "chills", "display_name": "Chills", "category": "Systemic"},
        {"id": "5", "name": "joint_pain", "display_name": "Joint Pain", "category": "Musculoskeletal"},
        {"id": "6", "name": "vomiting", "display_name": "Vomiting", "category": "Digestive"},
        {"id": "7", "name": "fatigue", "display_name": "Fatigue", "category": "Systemic"},
        {"id": "8", "name": "cough", "display_name": "Cough", "category": "Respiratory"},
        {"id": "9", "name": "high_fever", "display_name": "High Fever", "category": "Systemic"},
        {"id": "10", "name": "breathlessness", "display_name": "Breathlessness", "category": "Respiratory"},
        {"id": "11", "name": "headache", "display_name": "Headache", "category": "Neurological"},
        {"id": "12", "name": "nausea", "display_name": "Nausea", "category": "Digestive"},
        {"id": "13", "name": "loss_of_appetite", "display_name": "Loss Of Appetite", "category": "Digestive"},
        {"id": "14", "name": "chest_pain", "display_name": "Chest Pain", "category": "Respiratory"},
      ];
      if (mounted) {
        setState(() {
          _allSymptoms = fallback;
          _filteredSymptoms = fallback;
          _isLoading = false;
        });
      }
    }
  }

  void _applyFilters() {
    setState(() {
      _filteredSymptoms = _allSymptoms.where((s) {
        final display = (s['display_name'] as String).toLowerCase();
        final rawName = (s['name'] as String).toLowerCase();
        final cat = (s['category'] as String? ?? 'Other');
        final matchesText = _searchQuery.isEmpty || display.contains(_searchQuery) || rawName.contains(_searchQuery);
        final matchesCat = _selectedCategory == 'All' || cat == _selectedCategory;
        return matchesText && matchesCat;
      }).toList();
    });
  }

  void _toggleSymptom(String symptomName) {
    setState(() {
      if (_selectedSymptoms.contains(symptomName)) {
        _selectedSymptoms.remove(symptomName);
      } else if (_selectedSymptoms.length < 10) {
        _selectedSymptoms.add(symptomName);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Maximum 10 symptoms can be selected.'),
            backgroundColor: AppColors.warning,
          ),
        );
      }
    });
  }

  Map<String, dynamic> _findSymptom(String symptomName) {
    return _allSymptoms.firstWhere(
      (s) => s['name'] == symptomName,
      orElse: () => {'display_name': symptomName.replaceAll('_', ' ')},
    );
  }

  Future<void> _predict() async {
    if (_selectedSymptoms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one symptom.'), backgroundColor: AppColors.warning),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      } catch (_) {}

      final userLocation = GeoFirePoint(position?.latitude ?? 28.5355, position?.longitude ?? 77.3910);
      final duration = int.tryParse(_durationController.text.trim());
      final detailedResponse = await ApiService.predictDiseaseDetailed(
        _selectedSymptoms,
        durationDays: duration,
        severity: _severity,
      );
      final String topDisease = detailedResponse['disease'] as String? ?? 'Unknown';

      if (mounted) {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PredictedPage(
              disease: topDisease,
              userLocation: userLocation,
              predictions: detailedResponse['predictions'],
              confidenceEvaluation: detailedResponse['confidence_evaluation'] as Map<String, dynamic>?,
              shapExplanation: detailedResponse['shap_explanation'] as List<dynamic>?,
              followUpQuestions: detailedResponse['follow_up_questions'] as List<dynamic>?,
              uncertaintyMessage: detailedResponse['uncertainty_message'] as String?,
              safetyNotice: detailedResponse['safety_notice'] as String?,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Analysis failed: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ['All', ..._allSymptoms.map((s) => (s['category'] as String? ?? 'Other')).toSet().toList()..sort()];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Row(
                      children: [
                        GlassBackButton(),
                        SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Symptom Check',
                                style: TextStyle(color: AppColors.ink, fontSize: 21, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Structured input · Logistic Regression + SHAP',
                                style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Structured Context Card (Duration + Severity)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: AuroraMeshCard(
                      gradient: AppGradients.iceBlueAura,
                      padding: const EdgeInsets.all(14),
                      borderRadius: 22,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 90,
                            child: TextField(
                              controller: _durationController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: 'Days',
                                fillColor: Colors.white.withValues(alpha: 0.85),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              children: ['mild', 'moderate', 'severe'].map((sev) {
                                final selected = _severity == sev;
                                return ChoiceChip(
                                  label: Text(sev[0].toUpperCase() + sev.substring(1)),
                                  selected: selected,
                                  selectedColor: AppColors.ink,
                                  backgroundColor: Colors.white.withValues(alpha: 0.85),
                                  labelStyle: TextStyle(
                                    color: selected ? Colors.white : AppColors.ink,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  onSelected: (_) => setState(() => _severity = sev),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  if (_selectedSymptoms.isNotEmpty)
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: _selectedSymptoms.map((s) {
                          final matched = _findSymptom(s);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Chip(
                              backgroundColor: AppColors.ink,
                              label: Text(
                                matched['display_name'].toString(),
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              deleteIcon: const Icon(Icons.close, size: 14, color: Colors.white),
                              onDeleted: () => _toggleSymptom(s),
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                  // Search bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) {
                        _searchQuery = v.toLowerCase().trim();
                        _applyFilters();
                      },
                      decoration: InputDecoration(
                        hintText: 'Search 130+ symptoms (e.g. fever, headache)...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        fillColor: AppColors.surface,
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  _searchController.clear();
                                  _searchQuery = '';
                                  _applyFilters();
                                },
                              )
                            : null,
                      ),
                    ),
                  ),

                  // Category pills
                  SizedBox(
                    height: 40,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: categories.length,
                      itemBuilder: (context, idx) {
                        final cat = categories[idx];
                        final selected = _selectedCategory == cat;
                        return GestureDetector(
                          onTap: () {
                            _selectedCategory = cat;
                            _applyFilters();
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: selected ? AppColors.ink : AppColors.surface,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              cat,
                              style: TextStyle(
                                color: selected ? Colors.white : AppColors.inkSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // Symptom cards
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                      itemCount: _filteredSymptoms.length,
                      itemBuilder: (context, index) {
                        final s = _filteredSymptoms[index];
                        final name = s['name'] as String;
                        final display = s['display_name'] as String;
                        final cat = s['category'] as String? ?? 'Other';
                        final isSelected = _selectedSymptoms.contains(name);

                        return GestureDetector(
                          onTap: () => _toggleSymptom(name),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(
                              color: isSelected ? AppColors.violetLight : AppColors.surface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected ? AppColors.violetPrimary : Colors.white,
                                width: 1.3,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        display,
                                        style: const TextStyle(
                                          color: AppColors.ink,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                      Text(
                                        cat,
                                        style: const TextStyle(color: AppColors.inkMuted, fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  isSelected ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                                  color: isSelected ? AppColors.violetPrimary : AppColors.inkMuted,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        decoration: const BoxDecoration(
          gradient: AppGradients.auroraFooter,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _predict,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text('Analyze Symptoms (${_selectedSymptoms.length})'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
