import 'package:digidoc/firebase/auth.dart';
import 'package:digidoc/functions/api_service.dart';
import 'package:digidoc/pages/starterpage.dart';
import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:flutter/material.dart';

class PrivacyConsentPage extends StatefulWidget {
  const PrivacyConsentPage({super.key});

  @override
  State<PrivacyConsentPage> createState() => _PrivacyConsentPageState();
}

class _PrivacyConsentPageState extends State<PrivacyConsentPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _consents = [];
  List<Map<String, dynamic>> _auditLogs = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final consents = await ApiService.getConsents();
      final logs = await ApiService.getAuditLogs();
      if (mounted) {
        setState(() {
          _consents = consents;
          _auditLogs = logs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleConsent(String type, bool granted) async {
    try {
      await ApiService.updateConsent(consentType: type, granted: granted);
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update consent: $e'), backgroundColor: AppColors.danger),
        );
      }
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadData,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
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
                                'Privacy & Audit',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'User consents & encrypted data access trail',
                                style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    AuroraMeshCard(
                      gradient: AppGradients.lavenderAura,
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Healthcare Data Consents',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.ink),
                          ),
                          const SizedBox(height: 8),
                          if (_consents.isEmpty)
                            const Text('Sign in with backend connectivity to manage consents.',
                                style: TextStyle(color: AppColors.inkSecondary, fontSize: 12))
                          else
                            ..._consents.map(
                              (c) => SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                activeTrackColor: AppColors.ink,
                                title: Text(
                                  c['consent_type'].toString().replaceAll('_', ' ').toUpperCase(),
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                                ),
                                value: c['granted'] == true,
                                onChanged: (v) => _toggleConsent(c['consent_type'].toString(), v),
                              ),
                            ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),
                    const Text(
                      'Recent Audit Trail',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.ink),
                    ),
                    const SizedBox(height: 10),
                    if (_auditLogs.isEmpty)
                      const Text('No audit events recorded yet.', style: TextStyle(color: AppColors.inkMuted, fontSize: 12))
                    else
                      ..._auditLogs.take(15).map(
                            (log) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: AuroraMeshCard(
                                padding: const EdgeInsets.all(14),
                                borderRadius: 18,
                                child: Row(
                                  children: [
                                    const Icon(Icons.verified_user_outlined, size: 18, color: AppColors.electricBlue),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            log['action']?.toString() ?? '',
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                          ),
                                          Text(
                                            '${log['resource_type']} · ${log['status']}',
                                            style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _signOut,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Sign Out', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
