import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/auth_service.dart';
import '../services/profile_service.dart';
import '../widgets/village_avatar.dart';
import 'avatar_builder_screen.dart';
import 'welcome_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const sage = Color(0xFF355C3B);
  static const paleSage = Color(0xFFE8EBDD);
  static const ink = Color(0xFF172019);
  static const line = Color(0xFFE3D8C9);

  final service = ProfileService();
  final usernameController = TextEditingController();
  VillageProfile? profile;
  bool loading = true;
  bool saving = false;
  String? loadError;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  @override
  void dispose() {
    usernameController.dispose();
    super.dispose();
  }

  Future<void> loadProfile() async {
    try {
      final loaded = await service.loadProfile();
      if (!mounted) return;
      usernameController.text = loaded.username;
      setState(() {
        profile = loaded;
        loading = false;
        loadError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadError = messageFor(error);
      });
    }
  }

  Future<void> saveUsername() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await service.updateUsername(usernameController.text);
      if (!mounted) return;
      await loadProfile();
      if (!mounted) return;
      showMessage('Your username was saved.');
    } catch (error) {
      if (mounted) showMessage(messageFor(error));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> chooseAvatar() async {
    final current = profile;
    if (current == null || saving) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AvatarBuilderScreen(profile: current)),
    );
    if (changed == true && mounted) {
      await loadProfile();
      if (mounted) showMessage('Your avatar was updated.');
    }
  }

  Future<void> requestEmailChange() async {
    final controller = TextEditingController(text: profile?.email ?? '');
    final newEmail = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cream,
        title: const Text('Change email'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'New email address',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Send verification'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newEmail == null || newEmail.isEmpty) return;

    try {
      await service.requestEmailChange(newEmail);
      if (mounted) {
        showMessage(
          'Verification sent to $newEmail. Your email changes after verification.',
        );
      }
    } catch (error) {
      if (mounted) showMessage(messageFor(error));
    }
  }

  Future<void> sendPasswordReset() async {
    try {
      await service.sendPasswordReset();
      if (mounted) showMessage('Password reset email sent.');
    } catch (error) {
      if (mounted) showMessage(messageFor(error));
    }
  }

  Future<void> exportMyData() async {
    try {
      final data = await service.exportMyData();
      await Clipboard.setData(ClipboardData(text: data));
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: cream,
          title: const Text('Your data is ready'),
          content: const Text(
            'A copy of your private account records was copied. It may include sensitive information. Paste it only into a secure location. Attachment files, shared conversation records and billing records can be requested through support.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showMessage(messageFor(error));
    }
  }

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

  Future<void> confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: cream,
        constraints: const BoxConstraints(maxWidth: 560),
        scrollable: true,
        title: const Text('Request account deletion?'),
        content: const Text(
          'This requests permanent deletion of your private account information. Shared messages and posts may remain with identifying details removed. Deleted files may remain recoverable for seven days; limited moderation records may be retained for 365 days or longer under a hold. Your account access may end shortly. Village Plus and protected accounts require support review; deletion does not cancel your subscription. For help, email support@askthevillage.app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Request deletion'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      try {
        await service.deleteAccount();
      } on FirebaseAuthException catch (error) {
        if (error.code != 'requires-recent-login') rethrow;
        final user = FirebaseAuth.instance.currentUser;
        if (user == null || !await _reauthenticateForDeletion(user)) return;
        await service.deleteAccount();
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Deletion request received'),
          content: const Text('Your request has been received. You will be signed out. For help or status, email support@askthevillage.app.'),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('OK'))],
        ),
      );
      await AuthService().signOut();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
        (route) => false,
      );
    } catch (error) {
      if (mounted) showMessage(messageFor(error));
    }
  }

  Future<bool> _reauthenticateForDeletion(User user) async {
    final providers = user.providerData.map((info) => info.providerId).toSet();
    if (providers.contains('password')) {
      final controller = TextEditingController();
      final password = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: cream,
          title: const Text('Confirm it’s you'),
          content: TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Account password'),
            onSubmitted: (value) => Navigator.pop(dialogContext, value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (password == null || password.isEmpty) return false;
      await AuthService().reauthenticateForAccountDeletion(password: password);
      return true;
    }

    final providerName = providers.contains('google.com')
        ? 'Google'
        : providers.contains('apple.com')
            ? 'Apple'
            : null;
    if (providerName == null) {
      showMessage('Sign out and sign back in, then try requesting deletion again.');
      return false;
    }

    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: cream,
            title: const Text('Confirm it’s you'),
            content: Text('Continue with $providerName to verify your account.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    await AuthService().reauthenticateForAccountDeletion();
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, true);
                    }
                  } catch (error) {
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, false);
                    }
                    if (mounted) showMessage(messageFor(error));
                  }
                },
                child: Text('Continue with $providerName'),
              ),
            ],
          ),
        ) ??
        false;
  }

  String messageFor(Object error) {
    if (error is ProfileValidationException) return error.message;
    if (error is FirebaseAuthException &&
        error.code == 'requires-recent-login') {
      return 'For security, sign out, sign back in, and try again.';
    }
    return AuthService.messageFor(error);
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        title: Text(
          'Profile',
          style: GoogleFonts.playfairDisplay(
            color: sage,
            fontSize: 29,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : loadError != null
              ? _ErrorState(message: loadError!, onRetry: loadProfile)
              : SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
                        children: [
                          _ProfileHeader(profile: profile!),
                          const SizedBox(height: 18),
                          _sectionTitle('Profile image'),
                          _card(children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: VillageAvatar(avatarMode: profile!.avatarMode, avatarKey: profile!.avatarKey, photoUrl: profile!.photoUrl, radius: 22, avatarSkin: profile!.avatarSkin, avatarHair: profile!.avatarHair, avatarHairColor: profile!.avatarHairColor, avatarFace: profile!.avatarFace, avatarEyes: profile!.avatarEyes, avatarSmile: profile!.avatarSmile, avatarPresentation: profile!.avatarPresentation, avatarFacialHair: profile!.avatarFacialHair, avatarMole: profile!.avatarMole, avatarNose: profile!.avatarNose, avatarBrows: profile!.avatarBrows, avatarGlasses: profile!.avatarGlasses, avatarFreckles: profile!.avatarFreckles, avatarEyeColor: profile!.avatarEyeColor),
                              title: const Text('Build your avatar'),
                              subtitle: const Text('Choose your skin colour, hair and facial features'),
                              trailing: profile!.avatarMode == 'avatar' ? const Icon(Icons.check_circle, color: sage) : const Icon(Icons.chevron_right_rounded),
                              onTap: saving ? null : chooseAvatar,
                            ),
                            if (saving) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator(color: sage)),
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text(
                                'Your illustrated avatar does not show a personal photo. Your username may still appear on attributed posts; anonymous posts and replies continue to hide your identity.',
                                style: TextStyle(fontSize: 12, color: Colors.black54),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 20),
                          _sectionTitle('Public profile'),
                          _card(
                            children: [
                              TextField(
                                controller: usernameController,
                                autocorrect: false,
                                maxLength: 20,
                                decoration: const InputDecoration(
                                  labelText: 'Username',
                                  hintText: 'Choose your username',
                                  prefixText: '@',
                                  helperText:
                                      '3–20 letters, numbers, or underscores',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 50,
                                child: FilledButton.icon(
                                  onPressed: saving ? null : saveUsername,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: sage,
                                  ),
                                  icon: saving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.save_outlined),
                                  label: Text(
                                    saving ? 'Saving...' : 'Save Username',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          _sectionTitle('Private account information'),
                          _card(
                            children: [
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const CircleAvatar(
                                  backgroundColor: paleSage,
                                  child: Icon(Icons.mail_outline, color: sage),
                                ),
                                title: const Text('Email'),
                                subtitle: Text(
                                  profile!.email.isEmpty
                                      ? 'No email available'
                                      : profile!.email,
                                ),
                                trailing: TextButton(
                                  onPressed: requestEmailChange,
                                  child: const Text('Change'),
                                ),
                              ),
                              const Divider(color: line),
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const CircleAvatar(
                                  backgroundColor: paleSage,
                                  child: Icon(Icons.lock_outline, color: sage),
                                ),
                                title: const Text('Password'),
                                subtitle:
                                    const Text('Send a password reset email'),
                                trailing: TextButton(
                                  onPressed: sendPasswordReset,
                                  child: const Text('Reset'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          _sectionTitle('Safety and account'),
                          _card(
                            children: [
                              _actionTile(
                                icon: Icons.block_outlined,
                                title: 'Blocked accounts',
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const BlockedAccountsScreen(),
                                  ),
                                ),
                              ),
                              const Divider(color: line),
                              _actionTile(
                                icon: Icons.download_outlined,
                                title: 'Export my data',
                                onTap: exportMyData,
                              ),
                              const Divider(color: line),
                              _actionTile(
                                icon: Icons.logout_rounded,
                                title: 'Sign Out',
                                onTap: signOut,
                              ),
                              const Divider(color: line),
                              _actionTile(
                                icon: Icons.delete_outline_rounded,
                                title: 'Request account deletion',
                                color: Colors.red.shade700,
                                onTap: confirmDeleteAccount,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Your email stays private and is used only for your account and messages sent to you.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: GoogleFonts.inter(
          color: sage,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _card({required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .65),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(children: children),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color color = sage,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      trailing: Icon(Icons.chevron_right_rounded, color: color),
      onTap: onTap,
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.profile});

  final VillageProfile profile;

  @override
  Widget build(BuildContext context) {
    final name = profile.username.isEmpty ? 'Village Member' : profile.username;
    return Column(
      children: [
        VillageAvatar(
          uid: profile.uid,
          radius: 42,
          avatarMode: profile.avatarMode,
          avatarKey: profile.avatarKey,
          photoUrl: profile.photoUrl,
          avatarSkin: profile.avatarSkin,
          avatarHair: profile.avatarHair,
          avatarHairColor: profile.avatarHairColor,
          avatarFace: profile.avatarFace,
          avatarEyes: profile.avatarEyes,
          avatarSmile: profile.avatarSmile,
          avatarPresentation: profile.avatarPresentation,
          avatarFacialHair: profile.avatarFacialHair,
          avatarMole: profile.avatarMole,
          avatarNose: profile.avatarNose,
          avatarBrows: profile.avatarBrows,
          avatarGlasses: profile.avatarGlasses,
          avatarFreckles: profile.avatarFreckles,
          avatarEyeColor: profile.avatarEyeColor,
        ),
        const SizedBox(height: 10),
        Text(
          name,
          style: GoogleFonts.playfairDisplay(
            color: _ProfileScreenState.ink,
            fontSize: 28,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Text('Your Village profile'),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Try Again')),
          ],
        ),
      ),
    );
  }
}

class BlockedAccountsScreen extends StatefulWidget {
  const BlockedAccountsScreen({super.key});

  @override
  State<BlockedAccountsScreen> createState() => _BlockedAccountsScreenState();
}

class _BlockedAccountsScreenState extends State<BlockedAccountsScreen> {
  final service = ProfileService();
  late Future<List<BlockedAccount>> accounts = service.blockedAccounts();

  Future<void> unblock(BlockedAccount account) async {
    await service.unblock(account.uid);
    if (mounted) {
      setState(() => accounts = service.blockedAccounts());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ProfileScreenState.cream,
      appBar: AppBar(title: const Text('Blocked accounts')),
      body: FutureBuilder<List<BlockedAccount>>(
        future: accounts,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Blocked accounts could not be loaded.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final blocked = snapshot.data!;
          if (blocked.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'You have not blocked anyone.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(18),
            itemCount: blocked.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, index) {
              final account = blocked[index];
              return ListTile(
                leading: const CircleAvatar(
                  backgroundColor: _ProfileScreenState.paleSage,
                  child: Icon(Icons.person_outline),
                ),
                title: Text(account.username),
                trailing: TextButton(
                  onPressed: () => unblock(account),
                  child: const Text('Unblock'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
