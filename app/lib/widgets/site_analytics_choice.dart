import 'package:flutter/material.dart';
import '../services/site_analytics.dart';

/// Independent from Village Question consent and never required for access.
class SiteAnalyticsChoice extends StatefulWidget {
  const SiteAnalyticsChoice({super.key, this.signedIn = false});
  final bool signedIn;
  @override
  State<SiteAnalyticsChoice> createState() => _SiteAnalyticsChoiceState();
}

class _SiteAnalyticsChoiceState extends State<SiteAnalyticsChoice> {
  bool _enabled = analyticsOptedIn;
  @override
  Widget build(BuildContext context) {
    if (!analyticsChoiceAvailable) return const SizedBox.shrink();
    return SwitchListTile(
      title: const Text('Optional website analytics'),
      subtitle: const Text(
        'Allow Google Analytics to measure visits and sign-ups. No journal, message or profile details are sent. You can turn this off any time.',
      ),
      value: _enabled,
      onChanged: (value) {
        setState(() => _enabled = setSiteAnalyticsConsent(value));
        if (_enabled && widget.signedIn)
          recordSiteAnalyticsEvent('member_session');
      },
    );
  }
}
