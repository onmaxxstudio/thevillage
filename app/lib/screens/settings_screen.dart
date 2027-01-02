import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/admin_access_service.dart';
import '../services/auth_service.dart';
import 'community_safety_screen.dart';
import 'legal_screen.dart';
import 'personalization_screen.dart';
import 'profile_screen.dart';
import 'admin_dashboard_screen.dart';
import 'welcome_screen.dart';
import '../widgets/site_analytics_choice.dart';
import '../widgets/settings_membership_tile.dart';
import 'village_plus_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const sage = Color(0xFF355C3B);
  static const paleSage = Color(0xFFE8EBDD);
  static const line = Color(0xFFE3D8C9);

  final preferences = SharedPreferencesAsync();
  final adminAccess = AdminAccessService();
  bool replies = true;
  bool circleRequests = true;
  bool checkInReminders = true;
  bool isAdmin = false;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final values = await Future.wait<Object?>([
      preferences.getBool('setting_reply_notifications'),
      preferences.getBool('setting_circle_notifications'),
      preferences.getBool('setting_checkin_notifications'),
      adminAccess.isCurrentUserAdmin(),
    ]);
    if (!mounted) return;
    setState(() {
      replies = values[0] as bool? ?? true;
      circleRequests = values[1] as bool? ?? true;
      checkInReminders = values[2] as bool? ?? true;
      isAdmin = values[3] as bool? ?? false;
      loading = false;
    });
  }

  Future<void> update(String key, bool value) => preferences.setBool(key, value);

  Future<void> signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cream,
        title: const Text('Sign out?'),
        content: const Text('You can sign back in anytime with your account.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
      (route) => false,
    );
  }

  Widget section(String title, Widget child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: GoogleFonts.playfairDisplay(
                  color: sage, fontSize: 23, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          child,
          const SizedBox(height: 22),
        ],
      );

  Widget card(Widget child, {Color? color}) => Card(
        elevation: 0,
        color: color ?? Colors.white.withValues(alpha: .58),
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: line),
          borderRadius: BorderRadius.circular(18),
        ),
        child: child,
      );

  Widget settingSwitch(String title, String subtitle, bool value,
          ValueChanged<bool> changed) =>
      SwitchListTile(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        value: value,
        activeThumbColor: sage,
        onChanged: changed,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        backgroundColor: cream,
        title: Text('Settings',
            style: GoogleFonts.playfairDisplay(
                color: sage, fontSize: 28, fontWeight: FontWeight.w600)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
              children: [
                if (isAdmin)
                  section(
                    'Village management',
                    card(
                      ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: paleSage,
                          child: Icon(Icons.admin_panel_settings_outlined,
                              color: sage),
                        ),
                        title: const Text('Village Admin',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: const Text(
                            'View analytics and manage communities, resources, events and moderation.'),
                        trailing: const Icon(Icons.arrow_forward_ios_rounded,
                            size: 16),
                        onTap: () => Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const AdminDashboardScreen()),
                        ),
                      ),
                      color: paleSage,
                    ),
                  ),
                const SiteAnalyticsChoice(signedIn: true),
                section(
                  'Your experience',
                  card(
                    ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: paleSage,
                        child: Icon(Icons.tune_rounded, color: sage),
                      ),
                      title: const Text('Personalize your Village', style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: const Text('Identity, support topics, and period tracking.'),
                      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const PersonalizationScreen()),
                      ),
                    ),
                  ),
                ),
                section(
                  'Notifications',
                  card(
                    Column(children: [
                      settingSwitch(
                          'Replies and support',
                          'Updates on your Village posts and comments.',
                          replies, (v) {
                        setState(() => replies = v);
                        update('setting_reply_notifications', v);
                      }),
                      const Divider(height: 1),
                      settingSwitch(
                          'Circle requests',
                          'Requests and activity from trusted people.',
                          circleRequests, (v) {
                        setState(() => circleRequests = v);
                        update('setting_circle_notifications', v);
                      }),
                      const Divider(height: 1),
                      settingSwitch(
                          'Daily check-in reminder',
                          'A gentle reminder to record how you feel.',
                          checkInReminders, (v) {
                        setState(() => checkInReminders = v);
                        update('setting_checkin_notifications', v);
                      }),
                    ]),
                  ),
                ),
                section(
                  'Village Plus',
                  card(SettingsMembershipTile(
                    onUpgrade: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const VillagePlusScreen(),
                      ),
                    ),
                  )),
                ),
                section(
                  'Privacy & legal',
                  card(
                    Column(children: [
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined,
                            color: sage),
                        title: const Text('Privacy Policy'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const LegalScreen(
                                document: LegalDocument.privacy),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.description_outlined,
                            color: sage),
                        title: const Text('Terms of Use'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const LegalScreen(
                                document: LegalDocument.terms),
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
                section(
                  'Account',
                  card(
                    Column(children: [
                      ListTile(
                        leading: const Icon(Icons.person_outline_rounded,
                            color: sage),
                        title: const Text('Profile and account',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text(
                            'Username, email, password and blocked accounts.'),
                        trailing:
                            const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const ProfileScreen()),
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.logout_rounded, color: sage),
                        title: const Text('Sign Out',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: const Text('Sign out of Ask the Village.'),
                        onTap: signOut,
                      ),
                    ]),
                    color: paleSage,
                  ),
                ),
                section(
                  'Community',
                  card(
                    ListTile(
                      leading: const Icon(Icons.shield_outlined, color: sage),
                      title: const Text('Community and safety',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: const Text(
                          'Guidelines, privacy reminders and safety tools.'),
                      trailing:
                          const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                            builder: (_) => const CommunitySafetyScreen()),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
