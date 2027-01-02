import 'package:flutter/material.dart';

import '../models/report.dart';
import '../services/offline_queue.dart';

/// Screen: Moral badges and contributions profile.
/// Counts achievements honestly from reports and local initiatives only.
/// No fake numbers — points are symbolic for integrity and privacy.
class BadgesScreen extends StatefulWidget {
  const BadgesScreen({super.key});
  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> {
  late final OfflineQueueService _queue;

  // --- Count reports from local offline queue ----
  int _totalReports = 0;
  int _reportsCount = 0; // used for "3+ reports" badge

  // --- Count initiatives from local offline queue ----
  int _totalInitiatives = 0;

  // --- Derived badge states ----
  bool _hasFirstStep = false;
  bool _hasSentinelEye = false;
  bool _hasGreenStreetFriend = false;
  bool _hasContributingCitizen = false;

  @override
  void initState() {
    super.initState();
    _queue = OfflineQueueService();
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    try {
      final all = await _queue.all();
      if (!mounted) return;
      setState(() {
        _totalReports = all.length;
        _reportsCount = all.length;
        // Count initiatives: reports with serviceCode != basic utilities
        _totalInitiatives = all.where((r) {
          final sc = r.serviceCode;
          if (sc == null) return false;
          // Consider as initiative if serviceCode is not electricity/water/gas/sewage
          // or if description indicates community work
          final name = sc.name;
          if (name == 'electricity' ||
              name == 'water' ||
              name == 'sewage' ||
              name == 'gas') {
            // Could still be an initiative if description mentions it, but we keep it conservative
            return false;
          }
          return true;
        }).length;
      });
      _updateBadges();
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  void _updateBadges() {
    // First Step: registered first report
    _hasFirstStep = _totalReports >= 1;

    // Sentinel Eye: 3+ reports
    _hasSentinelEye = _reportsCount >= 3;

    // Green Street Friend: first gardening/development initiative registered
    _hasGreenStreetFriend = _totalInitiatives >= 1;

    // Contributing Citizen: 5 total contributions (reports + initiatives)
    final totalContributions = _totalReports + _totalInitiatives;
    _hasContributingCitizen = totalContributions >= 5;
  }

  // --- Progress toward next badge ---
  int _nextBadgeThreshold() {
    // Next threshold after current: if <3 reports -> 3, else if <5 -> 5, else done
    if (_reportsCount < 3) return 3;
    if (_totalReports + _totalInitiatives < 5) return 5;
    return 0; // max reached
  }

  int _currentProgress() {
    final threshold = _nextBadgeThreshold();
    if (threshold == 0) return 100;
    return ((_reportsCount + _totalInitiatives).clamp(0, threshold) /
            threshold *
            100)
        .round();
  }

  // --- Egyptian Arabic encouragement messages ----
  String _encouragement() {
    if (_hasContributingCitizen) {
      return 'استمري يا سالمة، كل بلاغ تسجلينه يُحسب تنميةً للحي';
    }
    if (_hasSentinelEye) {
      return 'عينك حارسة للحي، واصل البلاغات ودللي على الأمان';
    }
    if (_hasFirstStep) {
      return 'خطوتك الأولى نحو حي أجمل، واصلة البلاغات ممكن';
    }
    return 'ابدأ بلاغك الأول وساهم في تطوير الحي';
  }

  // --- Progress label ----
  String _progressLabel() {
    final threshold = _nextBadgeThreshold();
    if (threshold == 0) return 'مكتمل (الحد الأقصى)';
    return '${_reportsCount + _totalInitiatives} من ${threshold}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الشارات والنقاط'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Progress summary
              const Text(
                'مساهماتك في حي دار السلام',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                _progressLabel(),
                style: const TextStyle(fontSize: 14, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 16),

              // Simple progress bar
              LinearProgressIndicator(
                value: _currentProgress() / 100,
                backgroundColor: Color(0xFFF1F5F9),
                valueColor:
                    AlwaysStoppedAnimation<Color>(const Color(0xFF0F766E)),
                minHeight: 8,
              ),
              const SizedBox(height: 8),

              // Encouragement message
              Card(
                color: const Color(0xFFFEF2F2),
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _encouragement(),
                    style: const TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      color: Color(0xFFB45F06),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),

              // Badges grid
              const SizedBox(height: 16),
              const Text(
                'الشارات التي حصلت عليها',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12.0,
                runSpacing: 12.0,
                children: [
                  _BadgeCard(
                    isEarned: _hasFirstStep,
                    label: 'شارة أول خطوة',
                    description: 'تسجيل أول بلاغ',
                    icon: Icons.check_circle,
                    color:
                        _hasFirstStep ? Color(0xFF0F766E) : Color(0xFFCFD8DC),
                  ),
                  _BadgeCard(
                    isEarned: _hasSentinelEye,
                    label: 'شارة عين ساهرة',
                    description: '3 بلاغات أو أكثر',
                    icon: Icons.remove_red_eye,
                    color:
                        _hasSentinelEye ? Color(0xFF0F766E) : Color(0xFFCFD8DC),
                  ),
                  _BadgeCard(
                    isEarned: _hasGreenStreetFriend,
                    label: 'شارة صديق الشارع الأخضر',
                    description: 'تسجيل أول مبادرة تشجير/تطوير',
                    icon: Icons.grass,
                    color: _hasGreenStreetFriend
                        ? Color(0xFF0F766E)
                        : Color(0xFFCFD8DC),
                  ),
                  _BadgeCard(
                    isEarned: _hasContributingCitizen,
                    label: 'شارة مساهم حي دار السلام',
                    description: '5 مشاركات إجمالية',
                    icon: Icons.star,
                    color: _hasContributingCitizen
                        ? Color(0xFF0F766E)
                        : Color(0xFFCFD8DC),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Privacy note
              Card(
                color: const Color(0xFFFEF9E7),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.remove_red_eye,
                        color: Color(0xFFB45F06),
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'ملاحظة: الشارات والنقاط معنوية فقط لحماية النزاهة والخصوصية، ولا تُستخدم لأي غرض تجاري أو تتبع.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB45F06),
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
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

/// A single badge card widget.
class _BadgeCard extends StatelessWidget {
  final bool isEarned;
  final String label;
  final String description;
  final IconData icon;
  final Color color;

  const _BadgeCard({
    required this.isEarned,
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: isEarned ? color.withOpacity(0.2) : Color(0xFFCFD8DC),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 28,
              color: isEarned ? color : Colors.grey,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isEarned ? color : Colors.grey,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 2),
            Text(
              description,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
