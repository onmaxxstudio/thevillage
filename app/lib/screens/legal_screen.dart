import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum LegalDocument { privacy, terms }

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.document});

  final LegalDocument document;

  static const cream = Color(0xFFFFFAF1);
  static const sage = Color(0xFF355C3B);

  @override
  Widget build(BuildContext context) {
    final privacy = document == LegalDocument.privacy;
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(title: Text(privacy ? 'Privacy Policy' : 'Terms of Use')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 36),
          children: [
            Text(
              privacy ? 'Your privacy in the Village' : 'Using Ask the Village',
              style: GoogleFonts.playfairDisplay(
                color: sage,
                fontSize: 31,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            const Text('Updated December 27, 2026'),
            const SizedBox(height: 22),
            for (final item in privacy ? _privacySections : _termsSections)
              Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.$1,
                      style: const TextStyle(
                        color: sage,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(item.$2, style: const TextStyle(height: 1.5)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _privacySections = [
    ('Information we use', 'We use your sign-in details, username, posts, replies, Circle activity, reports, and settings to operate the app. Your email is private and used for account communication.'),
    ('Personal growth and sensitive information', 'When you choose to use these features, we store mood ratings, health notes, menstrual and cycle information, private journals and attachments, budget amounts, goals, plans and progress. You can skip optional features. Do not enter information you are not comfortable storing online.'),
    ('Who can see your information', 'Account-only check-ins, journals and budgets are designed to be restricted to you by access controls. Other participants can see shared messages and posts you choose to publish. An anonymous display name is not a guarantee that no one can identify you.'),
    ('Device storage and service providers', 'Some features retain information on your device to support offline access and synchronization. Firebase provides authentication, database and file storage. Stripe handles optional Village Plus billing and receives billing information; payment card details are handled by Stripe.'),
    ('Retention and deletion', 'Use Profile to request a copy of your account data or submit an account deletion request. Eligible requests are processed by our account-deletion service; paid and protected accounts or requests requiring review must contact support. Private account information is removed from active systems when deletion completes, subject to the limited exceptions below. Shared conversations and posts may remain with identifying details removed; copies others already made may remain available to them. Deleted files may remain recoverable for seven days. Database recovery keeps historical versions for up to seven days; daily database backups are retained for seven days from creation. These recovery copies may temporarily contain information removed from active systems and are used for disaster recovery, not ordinary member access. Recovery procedures must prevent deleted account data from being returned to active use. Limited restricted identity and content-attribution records are retained for 365 days after completed deletion, subject to investigation or legal holds. Billing, fraud-prevention and other legally required records may need to be retained separately.'),
    ('Optional website analytics', 'If offered and you enable optional website analytics, Google Analytics measures website sessions, returning visits, engagement and sign-ups. It uses browser identifiers and cookies; we do not send member IDs, messages, journal content or private profile details. Change your choice on the welcome screen or in Settings. Declining does not restrict app access.'),
    ('Optional Village Question reports', 'You may choose whether to allow eligible Village Question survey answers to be included in grouped, anonymous reports shared or sold to research or marketing partners. This permission is optional and does not include your private journal, wellness, cycle, budget, or private message records. Contact support about changing your choice or questions about past reports. A change cannot undo reports already distributed.'),
    ('Contact and assistance', 'Use About & Contact within Ask the Village or email support@askthevillage.app to ask about privacy, data access, deletion or corrections. If an export is too large or incomplete, contact support for assistance.'),
    ('Safety and moderation', 'Reports may be reviewed to protect the community, enforce guidelines, prevent abuse, and respond to valid legal or safety requests.'),
    ('Your choices', 'You can change your username, manage notifications, block accounts, request a copy of your information, and request account deletion from Profile.'),
    ('Data protection', 'We use Firebase authentication and database security rules. No online service can promise absolute security, so use a unique password and share only what feels safe.'),
  ];

  static const _termsSections = [
    ('Peer support—not professional care', 'Ask the Village connects people for community support. It does not provide emergency, medical, mental-health, legal, or financial services.'),
    ('Community conduct', 'Do not harass, threaten, shame, discriminate, scam, impersonate, expose private information, or pressure people to meet, pay, or move conversations elsewhere.'),
    ('Your content', 'You are responsible for what you post. You keep ownership of your content and allow the app to display it to the audience you selected.'),
    ('Moderation', 'Content or accounts may be limited or removed when necessary for safety, legal compliance, or enforcement of these terms.'),
    ('Account responsibility', 'Keep your sign-in secure, use accurate account information, and report unauthorized access. You may request account deletion from Profile.'),
    ('Village Plus', 'Village Plus is optional and billed at \$4.99 per month. The subscription renews monthly unless canceled. Review the price and renewal terms shown at checkout. Manage or cancel your subscription through Settings or contact support if you need help. Cancellation is scheduled for the end of the current paid billing period. Account deletion does not by itself cancel a subscription.'),
  ];
}

/// Legal notices are available before sign-in or registration.
class PreRegistrationLegalLinks extends StatelessWidget {
  const PreRegistrationLegalLinks({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const LegalScreen(document: LegalDocument.privacy))),
        child: const Text('Privacy Policy'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const LegalScreen(document: LegalDocument.terms))),
        child: const Text('Terms of Use'),
      ),
    ],
  );
}
