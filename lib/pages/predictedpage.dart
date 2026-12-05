import 'package:digidoc/pages/doctorlistpage.dart';
import 'package:digidoc/pages/informationpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:geoflutterfire_plus/geoflutterfire_plus.dart';

class PredictedPage extends StatefulWidget {
  final String disease;
  final GeoFirePoint userLocation;
  final List<dynamic>? predictions;
  final Map<String, dynamic>? confidenceEvaluation;
  final List<dynamic>? shapExplanation;
  final List<dynamic>? followUpQuestions;
  final String? uncertaintyMessage;
  final String? safetyNotice;

  const PredictedPage({
    super.key,
    required this.disease,
    required this.userLocation,
    this.predictions,
    this.confidenceEvaluation,
    this.shapExplanation,
    this.followUpQuestions,
    this.uncertaintyMessage,
    this.safetyNotice,
  });

  @override
  State<PredictedPage> createState() => _PredictedPageState();
}

class _PredictedPageState extends State<PredictedPage> {
  final Map<int, bool> _expandedState = {0: true};

  @override
  Widget build(BuildContext context) {
    final List<dynamic> preds = widget.predictions ??
        [
          {
            'disease': widget.disease,
            'confidence': 0.85,
            'description': 'Consult a specialist to review these symptom patterns clinically.',
            'precautions': ['Rest well', 'Stay hydrated'],
            'doctor_specialty': 'General Physician',
          }
        ];

    final shapList = widget.shapExplanation ?? [];
    final followUps = widget.followUpQuestions ?? [];
    final confEval = widget.confidenceEvaluation;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  GlassBackButton(),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Symptom Analysis',
                          style: TextStyle(color: AppColors.ink, fontSize: 21, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Model calibration & SHAP explanations',
                          style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Calibration & Uncertainty Card
              if (confEval != null || widget.uncertaintyMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: AuroraMeshCard(
                    gradient: AppGradients.lavenderAura,
                    padding: const EdgeInsets.all(16),
                    borderRadius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Calibration & Confidence',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.ink),
                            ),
                            if (confEval != null)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Tier: ${confEval['calibration_tier'].toString().toUpperCase()}',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.violetPrimary),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.uncertaintyMessage ?? confEval?['calibration_note']?.toString() ?? '',
                          style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ),

              // SHAP Feature Contributions Card
              if (shapList.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: AuroraMeshCard(
                    gradient: AppGradients.iceBlueAura,
                    padding: const EdgeInsets.all(18),
                    borderRadius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'SHAP Feature Contributions',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'How each symptom influenced the Logistic Regression score:',
                          style: TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                        ),
                        const SizedBox(height: 12),
                        ...shapList.take(5).map((item) {
                          final val = (item['shap_value'] as num?)?.toDouble() ?? 0.0;
                          final supports = val >= 0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Icon(
                                  supports ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                                  size: 16,
                                  color: supports ? AppColors.electricBlueDeep : AppColors.inkMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item['display_name']?.toString() ?? '',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                  ),
                                ),
                                Text(
                                  '${val >= 0 ? '+' : ''}${val.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: supports ? AppColors.electricBlueDeep : AppColors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),

              // Candidate Condition Cards
              ...List.generate(preds.length, (index) {
                final item = preds[index];
                final String name = item['disease'] ?? 'Unknown';
                final double confidence = (item['confidence'] as num?)?.toDouble() ?? 0.0;
                final String desc = item['description'] ?? '';
                final List<dynamic> precautions = item['precautions'] ?? [];
                final String specialty = item['doctor_specialty'] ?? 'General Physician';
                final isExpanded = _expandedState[index] ?? false;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: AuroraMeshCard(
                    gradient: index == 0
                        ? AppGradients.nextAppointmentViolet
                        : (index % 2 == 1 ? AppGradients.blushRoseAura : AppGradients.iceBlueAura),
                    padding: const EdgeInsets.all(18),
                    borderRadius: 26,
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
                                    name,
                                    style: TextStyle(
                                      color: index == 0 ? Colors.white : AppColors.ink,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Statistical Match: ${(confidence * 100).toStringAsFixed(0)}%',
                                    style: TextStyle(
                                      color: index == 0 ? Colors.white.withValues(alpha: 0.9) : AppColors.inkSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                                color: index == 0 ? Colors.white : AppColors.ink,
                              ),
                              onPressed: () => setState(() => _expandedState[index] = !isExpanded),
                            ),
                          ],
                        ),
                        if (isExpanded) ...[
                          const SizedBox(height: 10),
                          Text(
                            desc,
                            style: TextStyle(
                              color: index == 0 ? Colors.white.withValues(alpha: 0.94) : AppColors.inkSecondary,
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                          if (precautions.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            ...precautions.map(
                              (pre) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '• $pre',
                                  style: TextStyle(
                                    color: index == 0 ? Colors.white.withValues(alpha: 0.9) : AppColors.inkSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: FrostedGlassPill(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => DoctorListPage(
                                        specialty: specialty.split('/').first.trim(),
                                        userLocation: widget.userLocation,
                                      ),
                                    ),
                                  ),
                                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                                  child: Center(
                                    child: Text(
                                      'Find ${specialty.split('/').first.trim()}',
                                      style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700, fontSize: 12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FrostedGlassPill(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => InformationPage(disease: name)),
                                ),
                                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                                child: const Text(
                                  'Wiki Info',
                                  style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w700, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),

              if (followUps.isNotEmpty) ...[
                AuroraMeshCard(
                  padding: const EdgeInsets.all(16),
                  borderRadius: 22,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Helpful Context to Share with Your Doctor',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      ...followUps.map((q) => Text('• $q', style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary))),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Safety Notice
              AuroraMeshCard(
                gradient: AppGradients.blushRoseAura,
                padding: const EdgeInsets.all(16),
                borderRadius: 22,
                child: Text(
                  widget.safetyNotice ??
                      'Disclaimer: This is not a medical diagnosis. Please consult a qualified doctor for clinical evaluation.',
                  style: const TextStyle(color: AppColors.ink, fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
