import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/admin_content_service.dart';
import 'life_experience_hosting.dart';
import 'village_admin_screen.dart';

/// Both event surfaces read the same hosted records through the callable.
/// The existing official events stream is included once, not copied.
class CommunityHubEventsFeed extends StatefulWidget {
  const CommunityHubEventsFeed({
    super.key, required this.events, this.gateway, this.refreshToken = 0,
  });
  final Stream<List<ManagedContentItem>> events;
  final LifeExperienceGateway? gateway;
  final int refreshToken;

  @override
  State<CommunityHubEventsFeed> createState() => _CommunityHubEventsFeedState();
}

class _CommunityHubEventsFeedState extends State<CommunityHubEventsFeed> {
  static const _sage = Color(0xFF355C3B);
  static const _ink = Color(0xFF172019);
  static const _line = Color(0xFFE7DED1);

  late final Future<bool> _adminAccess = _loadAdminAccess();

  Future<bool> _loadAdminAccess() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    try {
      final doc = await FirebaseFirestore.instance.collection('admins').doc(user.uid).get();
      return doc.data()?['active'] == true;
    } on Object {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ManagedContentItem>>(
    stream: widget.events,
    builder: (context, snapshot) {
      final source = snapshot.data ?? const <ManagedContentItem>[];
      final byId = {for (final item in source) item.id: item};
      final items = AdminContentService.communityHubEventItems(source);
      return FutureBuilder<bool>(
        future: _adminAccess,
        builder: (context, adminSnapshot) {
          final canEditOfficial = isAdmin || adminSnapshot.data == true;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
            children: [
              LifeExperienceHosting(
                gateway: widget.gateway,
                eventsOnly: true,
                refreshToken: widget.refreshToken,
                hasOfficial: items.isNotEmpty,
                officialReady: snapshot.connectionState != ConnectionState.waiting && !snapshot.hasError,
                officialBuilder: (isAdmin) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (snapshot.hasError) const Text('Official events could not be loaded.'),
                    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData)
                      const LinearProgressIndicator(),
                    for (final item in items)
                      _officialCard(context, item, canEditOfficial ? (byId[item.id] ?? item) : null),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );

  Widget _officialCard(BuildContext context, ManagedContentItem item, ManagedContentItem? editable) {
    final uri = Uri.tryParse(item.text('joinUrl').trim());
    final validLink = uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return Container(
      key: ValueKey('community-official-event-${item.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: _line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.calendar_month_outlined, color: _sage),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(item.text('title', item.text('name', 'Village')), style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
          if (item.text('dateTimeLabel').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(item.text('dateTimeLabel'), style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, fontWeight: FontWeight.w600, color: _sage)),
          ],
          const SizedBox(height: 4),
          Text(item.text('description', item.text('body', '')), style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, height: 1.4)),
          if (validLink || editable != null)
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (validLink) OutlinedButton.icon(
                icon: const Icon(Icons.open_in_new, size: 17),
                label: const Text('Open event link'),
                onPressed: () async {
                  try {
                    if (await launchUrl(uri!, mode: LaunchMode.externalApplication)) return;
                  } on Object { /* show a friendly failure */ }
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Could not open the event link. Try again later.')));
                },
              ),
              if (editable != null) OutlinedButton.icon(
                key: ValueKey('edit-official-event-${item.id}'),
                icon: const Icon(Icons.edit_outlined, size: 17), label: const Text('Edit event'),
                onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute<void>(
                  builder: (_) => VillageAdminScreen(initialEvent: editable),
                )),
              ),
            ]),
        ])),
      ]),
    );
  }
}
