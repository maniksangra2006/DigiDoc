import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/doctorlistpage.dart';
import 'package:digidoc/pages/health_assistant_page.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:geoflutterfire_plus/geoflutterfire_plus.dart';

class MedicalReportsPage extends StatefulWidget {
  const MedicalReportsPage({super.key});

  @override
  State<MedicalReportsPage> createState() => _MedicalReportsPageState();
}

class _MedicalReportsPageState extends State<MedicalReportsPage> {
  final TextEditingController _reportTextController = TextEditingController();
  final TextEditingController _filenameController = TextEditingController(text: 'cbc_lab_report.txt');

  bool _isAnalyzing = false;
  bool _isLoadingHistory = true;
  Map<String, dynamic>? _latestAnalysis;
  List<Map<String, dynamic>> _savedReports = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _reportTextController.dispose();
    _filenameController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final list = await ApiService.getMedicalReports();
      if (mounted) {
        setState(() {
          _savedReports = list;
          _isLoadingHistory = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  void _fillSampleReport() {
    _reportTextController.text =
        'Hemoglobin: 11.4 g/dL (Ref: 13.5 - 17.5)\n'
        'WBC: 8.2 K/uL (Ref: 4.0 - 11.0)\n'
        'Platelets: 245 K/uL (Ref: 150 - 450)\n'
        'HbA1c: 6.1 % (Ref: 4.0 - 5.6)\n'
        'Creatinine: 1.0 mg/dL';
  }

  Future<void> _analyzeReport() async {
    final text = _reportTextController.text.trim();
    if (text.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste your lab report lines (at least 10 characters).'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isAnalyzing = true);
    try {
      final result = await ApiService.analyzeTextReport(
        filename: _filenameController.text.trim().isEmpty
            ? 'lab_report.txt'
            : _filenameController.text.trim(),
        rawText: text,
      );
      if (mounted) {
        setState(() {
          _latestAnalysis = result;
          _isAnalyzing = false;
        });
        _loadHistory();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isAnalyzing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'within_lab_range':
        return AppColors.success;
      case 'above_lab_range':
      case 'below_lab_range':
        return AppColors.danger;
      default:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _latestAnalysis;
    final params = (active?['parameters'] as List?) ?? [];
    final summary = (active?['summary'] as Map<String, dynamic>?) ?? {};
    final flags = (active?['uncertainty_flags'] as List?) ?? [];
    final suggestedSpecs = (summary['suggested_specialties'] as List?) ?? [];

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
                          'Medical Reports',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          'Encrypted storage · Preserves units & lab ranges',
                          style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              AuroraMeshCard(
                gradient: AppGradients.iceBlueAura,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Analyze Lab Report',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink),
                        ),
                        TextButton(
                          onPressed: _fillSampleReport,
                          child: const Text('Load Sample CBC', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _filenameController,
                      decoration: const InputDecoration(
                        labelText: 'Report Label / Filename',
                        prefixIcon: Icon(Icons.description_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _reportTextController,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        hintText: 'Paste lab values e.g.\nHemoglobin: 12.5 g/dL (Ref: 13.5 - 17.5)',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: _isAnalyzing ? null : _analyzeReport,
                        icon: _isAnalyzing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(_isAnalyzing ? 'Extracting & Validating...' : 'Analyze Report'),
                      ),
                    ),
                  ],
                ),
              ),

              if (active != null) ...[
                const SizedBox(height: 20),
                AuroraMeshCard(
                  gradient: AppGradients.nextAppointmentViolet,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Report Understanding',
                            style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          FrostedGlassPill(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            child: Text(
                              'Conf ${((active['extraction_confidence'] ?? 0.0) * 100).round()}%',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        summary['overview'] ?? '',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.94), fontSize: 13, height: 1.45),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        summary['safety_disclaimer'] ?? '',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11),
                      ),
                      if (suggestedSpecs.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FrostedGlassPill(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => DoctorListPage(
                                      specialty: suggestedSpecs.first.toString().split('/').first.trim(),
                                      userLocation: GeoFirePoint(28.5355, 77.3910),
                                    ),
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Center(
                                  child: Text(
                                    'Find ${suggestedSpecs.first.toString().split('/').first.trim()}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.ink),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FrostedGlassPill(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => HealthAssistantPage(
                                      initialReportId: active['id'] as int?,
                                      initialPrompt: 'Explain my uploaded blood report and suggest a specialist.',
                                    ),
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: const Center(
                                  child: Text(
                                    'Ask AI Coordinator',
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.ink),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 18),
                const Text(
                  'Extracted Parameters',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
                const SizedBox(height: 10),
                ...params.map((p) {
                  final status = p['status']?.toString() ?? 'requires_context';
                  final color = _statusColor(status);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: AuroraMeshCard(
                      padding: const EdgeInsets.all(16),
                      borderRadius: 22,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p['test']?.toString() ?? '',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Ref: ${p['reference_range']}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${p['value']} ${p['unit']}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  status.replaceAll('_', ' '),
                                  style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),

                if (flags.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  AuroraMeshCard(
                    gradient: AppGradients.blushRoseAura,
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Extraction Uncertainty Notes',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.ink),
                        ),
                        const SizedBox(height: 6),
                        ...flags.map(
                          (f) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text('• $f', style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],

              const SizedBox(height: 22),
              const Text(
                'Saved Reports History',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              if (_isLoadingHistory)
                const Center(child: CircularProgressIndicator())
              else if (_savedReports.isEmpty)
                const Text(
                  'No medical reports saved yet.',
                  style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
                )
              else
                ..._savedReports.map(
                  (r) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: AuroraMeshCard(
                      onTap: () => setState(() => _latestAnalysis = r),
                      padding: const EdgeInsets.all(16),
                      borderRadius: 20,
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline_rounded, color: AppColors.violetPrimary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r['filename']?.toString() ?? 'Report',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                                Text(
                                  '${(r['parameters'] as List?)?.length ?? 0} parameters · Encrypted',
                                  style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
                        ],
                      ),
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
