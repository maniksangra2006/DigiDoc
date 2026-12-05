import 'package:digidoc/theme/app_theme.dart';
import 'package:digidoc/widgets/glass_components.dart';
import 'package:expandable_text/expandable_text.dart';
import 'package:flutter/material.dart';
import 'package:wikipedia/wikipedia.dart';

class InformationPage extends StatefulWidget {
  final String disease;
  const InformationPage({super.key, required this.disease});

  @override
  State<InformationPage> createState() => _InformationPageState();
}

class _InformationPageState extends State<InformationPage> {
  bool _isLoading = true;
  bool _hasError = false;
  dynamic _resultDesc;

  Future<void> _getData() async {
    try {
      final wikipedia = Wikipedia();
      final result = await wikipedia.searchQuery(searchQuery: widget.disease, limit: 1);

      if (result == null ||
          result.query == null ||
          result.query!.search == null ||
          result.query!.search!.isEmpty) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _hasError = true;
          });
        }
        return;
      }

      dynamic desc;
      for (final item in result.query!.search!) {
        final pageId = item.pageid;
        if (pageId != null) {
          desc = await wikipedia.searchSummaryWithPageId(pageId: pageId);
          if (desc != null) break;
        }
      }

      if (mounted) {
        setState(() {
          _resultDesc = desc;
          _isLoading = false;
          _hasError = desc == null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _getData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_hasError || _resultDesc == null) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassBackButton(),
                Expanded(
                  child: Center(
                    child: AuroraMeshCard(
                      gradient: AppGradients.blushRoseAura,
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.wifi_off_rounded, size: 48, color: AppColors.inkMuted),
                          SizedBox(height: 12),
                          Text('Could not load encyclopedia summary',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                          SizedBox(height: 6),
                          Text('Check your internet connection or use the grounded RAG assistant.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.inkSecondary, fontSize: 12)),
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

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Rounded hero + overlapping frosted pill
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: [
                  Container(
                    width: double.infinity,
                    height: 190,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: AppGradients.darkSlateHero,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Stack(
                      children: [
                        Positioned(top: 0, left: 0, child: GlassBackButton(darkSurface: true)),
                        Center(
                          child: Icon(Icons.menu_book_rounded, color: Colors.white54, size: 64),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    bottom: -22,
                    left: 20,
                    right: 20,
                    child: FrostedGlassPill(
                      borderRadius: 24,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      child: Column(
                        children: [
                          Text(
                            (_resultDesc.title as String?) ?? widget.disease,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (_resultDesc.description != null)
                            Text(
                              (_resultDesc.description as String?) ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 40),

              AuroraMeshCard(
                gradient: AppGradients.iceBlueAura,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Overview (Wikipedia)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                    const SizedBox(height: 12),
                    ExpandableText(
                      (_resultDesc.extract as String?) ?? 'No information available.',
                      textAlign: TextAlign.justify,
                      animation: true,
                      expandText: 'Read more',
                      collapseText: 'Show less',
                      maxLines: 8,
                      linkColor: AppColors.electricBlueDeep,
                      style: const TextStyle(color: AppColors.inkSecondary, fontSize: 14, height: 1.55),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const AuroraMeshCard(
                gradient: AppGradients.blushRoseAura,
                padding: EdgeInsets.all(16),
                borderRadius: 20,
                child: Text(
                  'Educational Reference: Always consult a qualified physician for medical diagnosis or treatment.',
                  style: TextStyle(color: AppColors.inkSecondary, fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
