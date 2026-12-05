import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/bookingformpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';

class HealthAssistantPage extends StatefulWidget {
  final int? initialReportId;
  final List<String>? initialSymptoms;
  final String? initialPrompt;

  const HealthAssistantPage({
    super.key,
    this.initialReportId,
    this.initialSymptoms,
    this.initialPrompt,
  });

  @override
  State<HealthAssistantPage> createState() => _HealthAssistantPageState();
}

class _HealthAssistantPageState extends State<HealthAssistantPage> {
  final TextEditingController _inputController = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  bool _useCoordinator = true;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialPrompt != null && widget.initialPrompt!.isNotEmpty) {
      _inputController.text = widget.initialPrompt!;
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.isEmpty || _isSending) return;

    setState(() {
      _messages.add({'sender': 'user', 'text': text});
      _isSending = true;
      if (preset == null) _inputController.clear();
    });

    try {
      if (_useCoordinator) {
        final res = await ApiService.coordinatorChat(
          message: text,
          reportId: widget.initialReportId,
          symptoms: widget.initialSymptoms,
        );
        if (mounted) {
          setState(() {
            _messages.add({
              'sender': 'assistant',
              'mode': 'coordinator',
              'text': res['response'] ?? 'Completed analysis.',
              'workflows': res['workflows_executed'] ?? [],
              'rag': res['health_information'],
              'doctors': (res['doctor_recommendations'] as Map?)?['recommendations'] ?? [],
              'pending_approval': res['pending_approval'],
            });
          });
        }
      } else {
        final res = await ApiService.queryMedicalRag(text);
        if (mounted) {
          setState(() {
            _messages.add({
              'sender': 'assistant',
              'mode': 'rag',
              'text': res['answer'] ?? '',
              'references': res['references'] ?? [],
              'grounding': res['grounding'],
              'urgency': res['urgency_banner'],
              'disclaimer': res['disclaimer'],
            });
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.add({
            'sender': 'assistant',
            'mode': 'error',
            'text': 'Could not reach the assistant: ${e.toString().replaceFirst('Exception: ', '')}',
          });
        });
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _handleApproval(int msgIndex, String approvalId, bool approve) async {
    try {
      final res = await ApiService.coordinatorApprove(approvalId: approvalId, approve: approve);
      if (!mounted) return;
      setState(() {
        _messages[msgIndex]['pending_approval'] = {
          ...(_messages[msgIndex]['pending_approval'] as Map<String, dynamic>),
          'resolved_status': res['status'],
        };
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(approve ? 'Approved & booking created!' : 'Action declined.'),
          backgroundColor: approve ? AppColors.success : AppColors.inkSecondary,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Approval failed: $e'), backgroundColor: AppColors.danger),
        );
      }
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
                          'AI Health Assistant',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        Text(
                          'Source-grounded · Permission-controlled',
                          style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Mode switcher pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTab(
                        label: 'Coordinator (LangGraph)',
                        selected: _useCoordinator,
                        onTap: () => setState(() => _useCoordinator = true),
                      ),
                    ),
                    Expanded(
                      child: _ModeTab(
                        label: 'Medical RAG',
                        selected: !_useCoordinator,
                        onTap: () => setState(() => _useCoordinator = false),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Quick prompt chips
            if (_messages.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AuroraMeshCard(
                      gradient: AppGradients.lavenderAura,
                      padding: EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.auto_awesome_rounded, color: AppColors.violetPrimary, size: 18),
                              SizedBox(width: 8),
                              Text(
                                'Trusted Clinical Guidance',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.ink),
                              ),
                            ],
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Ask about WHO/NIH health guidelines, explain your blood report and find a matching specialist, or ask for approval-gated scheduling.',
                            style: TextStyle(fontSize: 12.5, color: AppColors.inkSecondary, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _QuickPromptChip(
                          label: 'Explain my blood report & find a specialist',
                          onTap: () => _sendMessage('Explain my blood report and help me find a relevant specialist.'),
                        ),
                        _QuickPromptChip(
                          label: 'What does HbA1c measure?',
                          onTap: () => _sendMessage('What does HbA1c measure and what ranges are used?'),
                        ),
                        _QuickPromptChip(
                          label: 'WHO blood pressure guidance',
                          onTap: () => _sendMessage('What does WHO recommend for managing high blood pressure?'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

            // Chat feed
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                itemCount: _messages.length + (_isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_isSending && index == _messages.length) {
                    return const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: FrostedGlassPill(
                          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                              SizedBox(width: 10),
                              Text('Grounding response...', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                      ),
                    );
                  }

                  final msg = _messages[index];
                  if (msg['sender'] == 'user') {
                    return Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12, left: 48),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.ink,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Text(
                          msg['text'] ?? '',
                          style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.4),
                        ),
                      ),
                    );
                  }

                  final refs = (msg['references'] as List?) ??
                      ((msg['rag'] as Map?)?['references'] as List?) ??
                      [];
                  final doctors = (msg['doctors'] as List?) ?? [];
                  final workflows = (msg['workflows'] as List?) ?? [];
                  final approval = msg['pending_approval'] as Map<String, dynamic>?;
                  final urgency = msg['urgency'] as String?;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 14, right: 12),
                    child: AuroraMeshCard(
                      gradient: AppGradients.iceBlueAura,
                      padding: const EdgeInsets.all(16),
                      borderRadius: 24,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (workflows.isNotEmpty) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: workflows
                                  .map(
                                    (w) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.85),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        w.toString().replaceAll('_', ' '),
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.violetPrimary,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (urgency != null) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: AppColors.danger.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                urgency,
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          Text(
                            msg['text'] ?? '',
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                          ),
                          if (refs.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            const Text(
                              'Trusted References',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 11.5, color: AppColors.inkSecondary),
                            ),
                            const SizedBox(height: 6),
                            ...refs.map(
                              (r) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  '[${r['citation_id']}] ${r['source_name']} — ${r['title']}',
                                  style: const TextStyle(fontSize: 11, color: AppColors.inkSecondary),
                                ),
                              ),
                            ),
                          ],
                          if (doctors.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            ...doctors.take(2).map(
                                  (d) => Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Dr. ${d['name']}',
                                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                              ),
                                              Text(
                                                '${d['specialty']} · Score ${d['match_score']}/100 · ₹${d['consultation_fee']}',
                                                style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                                              ),
                                            ],
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) => BookingFormPage(
                                                doctor: Map<String, dynamic>.from(d as Map),
                                              ),
                                            ),
                                          ),
                                          child: const Text('Schedule', style: TextStyle(fontWeight: FontWeight.w700)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                          ],
                          if (approval != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                gradient: AppGradients.blushRoseAura,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: Colors.white),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Permission Required',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppColors.ink),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    approval['summary'] ?? '',
                                    style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary),
                                  ),
                                  const SizedBox(height: 10),
                                  if (approval['resolved_status'] != null)
                                    Text(
                                      'Status: ${approval['resolved_status']}',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                                    )
                                  else
                                    Row(
                                      children: [
                                        ElevatedButton(
                                          onPressed: () => _handleApproval(index, approval['approval_id'], true),
                                          style: ElevatedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                          ),
                                          child: const Text('Approve & Book'),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          onPressed: () => _handleApproval(index, approval['approval_id'], false),
                                          style: OutlinedButton.styleFrom(
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                                          ),
                                          child: const Text('Decline', style: TextStyle(fontSize: 12)),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            msg['disclaimer'] ??
                                'Educational health information only — not a personal diagnosis or prescription.',
                            style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Input bar
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: const BoxDecoration(
                gradient: AppGradients.auroraFooter,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: _useCoordinator
                            ? 'Ask to explain report, check symptoms, or find doctor...'
                            : 'Ask a medical information question...',
                        fillColor: Colors.white.withValues(alpha: 0.92),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => _sendMessage(),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: AppGradients.aiOrbBlue,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.electricBlue.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
                    ),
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

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.inkMuted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickPromptChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickPromptChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.ink),
        ),
      ),
    );
  }
}
