import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/village_conversation_types.dart';
import '../navigation/village_navigation_scope.dart';
import '../services/village_post_service.dart';

/// A lightweight social composer. Existing public-post and anonymous-owner
/// transactions remain the sole publishing path.
class ShareVillageScreen extends StatefulWidget {
  const ShareVillageScreen({super.key, this.initialType, this.initialCommunityId});
  final String? initialType;
  final String? initialCommunityId;

  @override
  State<ShareVillageScreen> createState() => _ShareVillageScreenState();
}

class _ShareVillageScreenState extends State<ShareVillageScreen> {
  static const cream = Color(0xFFFFFAF1);
  static const green = Color(0xFF124723);
  static const beige = Color(0xFFF2E9D8);
  static const line = Color(0xFFE3D8C9);
  final controller = TextEditingController();
  final responses = <String>{};
  String? selectedType;
  String? communityId;
  bool anonymous = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    selectedType = widget.initialType;
    communityId = villagePublicDestinations.containsKey(widget.initialCommunityId) ? widget.initialCommunityId : null;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _back({bool posted = false}) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(posted);
    } else {
      if (posted) {
        controller.clear();
        setState(() {
          selectedType = null;
          responses.clear();
          communityId = null;
          anonymous = false;
        });
      }
      VillageNavigationScope.maybeOf(context)?.onSelect(3);
    }
  }

  Future<void> _draftAction(String action) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final preferences = SharedPreferencesAsync();
    final key = 'share_village_draft_${user.uid}';
    try {
      if (action == 'save') {
        await preferences.setString(key, jsonEncode({
          'text': controller.text,
          'type': selectedType,
          'communityId': communityId,
          'anonymous': anonymous,
          'responses': responses.toList(),
        }));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Draft saved on this device.')));
      } else {
        final raw = await preferences.getString(key);
        final legacy = raw == null
            ? await preferences.getString('ask_the_village_current_draft_${user.uid}')
            : null;
        if (!mounted) return;
        if (raw == null && legacy == null) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No saved draft yet.')));
          return;
        }
        final draft = jsonDecode(raw ?? legacy!) as Map<String, dynamic>;
        setState(() {
          controller.text = (draft['text'] ?? draft['question'] ?? '') as String;
          selectedType = draft['type'] as String?;
          communityId = villagePublicDestinations.containsKey(draft['communityId']) ? draft['communityId'] as String : null;
          anonymous = draft['anonymous'] as bool? ?? false;
          responses
            ..clear()
            ..addAll(List<String>.from(draft['responses'] as List? ?? const []));
        });
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open or save the draft.')));
    }
  }

  Future<void> _share() async {
    if (busy) return;
    final text = controller.text.trim();
    if (text.length < 10 || selectedType == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write at least 10 characters and choose a conversation type.')));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      if (RegExp(r'\b(suicide|kill myself|end my life|hurt myself|self harm|want to die)\b', caseSensitive: false).hasMatch(text)) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('You deserve immediate support'),
            content: const Text('The Village is peer support, not emergency care. If you are in immediate danger, contact emergency services or a local crisis support service.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Go back')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Continue sharing')),
            ],
          ),
        );
        if (!mounted || proceed != true) return;
      }
      var postAnonymously = anonymous;
      if (anonymous) {
        final choice = await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: cream,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
          builder: (sheetContext) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.centerRight, child: IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close))),
                  const CircleAvatar(radius: 35, backgroundColor: beige, child: Icon(Icons.visibility_off_outlined, color: green, size: 36)),
                  const SizedBox(height: 12),
                  const Text('Post Anonymously?', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 24)),
                  const SizedBox(height: 8),
                  const Text('Share freely while keeping the community safe and respectful.', textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: beige, borderRadius: BorderRadius.circular(16)),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _PrivacyPoint('Your username and profile won’t be shown.'),
                        _PrivacyPoint('You can receive replies and notifications.'),
                        _PrivacyPoint('Your anonymous alias is persistent; community rules still apply.'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () => Navigator.pop(sheetContext, true), style: FilledButton.styleFrom(backgroundColor: green, padding: const EdgeInsets.all(15)), child: const Text('Yes, Post Anonymously')),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: () => Navigator.pop(sheetContext, false), icon: const Icon(Icons.person_outline), label: const Text('Post with My Name')),
                ],
              ),
            ),
          ),
        );
        if (!mounted || choice == null) return;
        postAnonymously = choice;
      }
      await VillagePostService().publish(
        question: text,
        category: selectedType!,
        audience: 'The Village',
        anonymous: postAnonymously,
        needsSupport: selectedType == 'I Need Support',
        supportIntent: responses.isEmpty ? 'Open conversation' : responses.join(', '),
        welcomesPrayer: false,
        communityId: communityId,
        communityName: villagePublicDestinations[communityId],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your post has been shared with the Village.')));
      _back(posted: true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error is PostValidationException ? error.message : 'Your post could not be shared. Your text is still here.')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: cream,
    appBar: AppBar(
      backgroundColor: cream,
      centerTitle: true,
      leading: IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: busy ? null : () => _back()),
      title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Share with the Village', style: TextStyle(fontWeight: FontWeight.w800))),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Draft options',
          enabled: !busy,
          onSelected: _draftAction,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'save', child: Text('Save draft')),
            PopupMenuItem(value: 'restore', child: Text('Restore draft')),
          ],
          icon: const Icon(Icons.note_alt_outlined),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            children: [
              const Text('What’s happening in your life?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22)),
              const Text('Share a story, ask a question, vent or get advice. Your village is here to listen.'),
              const SizedBox(height: 12),
              TextField(
                enabled: !busy,
                controller: controller,
                minLines: 4,
                maxLines: 9,
                maxLength: 1500,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: 'Share what’s on your mind…', border: OutlineInputBorder(borderRadius: BorderRadius.circular(17), borderSide: const BorderSide(color: line))),
              ),
              const SizedBox(height: 8),
              const Text('Choose a conversation type', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 7,
                children: [
                  for (final type in villageConversationTypes)
                    SizedBox(
                      width: (constraints.maxWidth - 8) / 2,
                      child: Semantics(
                        selected: selectedType == type.$1,
                        child: Material(
                          color: selectedType == type.$1 ? green : beige,
                          borderRadius: BorderRadius.circular(23),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(23),
                            onTap: busy ? null : () => setState(() => selectedType = type.$1),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                              child: Row(children: [
                                Icon(type.$2, color: selectedType == type.$1 ? Colors.white : green, size: 22),
                                const SizedBox(width: 7),
                                Expanded(child: Text(type.$1, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w600, color: selectedType == type.$1 ? Colors.white : Colors.black87))),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              )),
              const SizedBox(height: 18),
              const Text('Share in', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              DropdownButtonFormField<String>(
                initialValue: communityId ?? '',
                isExpanded: true,
                decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                items: [
                  const DropdownMenuItem(value: '', child: Text('The Village')),
                  for (final community in villagePublicDestinations.entries)
                    DropdownMenuItem(value: community.key, child: Text(community.value)),
                ],
                onChanged: busy ? null : (value) => setState(() => communityId = value == '' ? null : value),
              ),
              const Text('Visible to signed-in Village members.', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 18),
              const Text('What do you need from your village today?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const Text('Select all that apply (optional).'),
              for (final response in villageResponsePreferences)
                CheckboxListTile(
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  activeColor: green,
                  title: Text(response.$1),
                  value: responses.contains(response.$2),
                  onChanged: busy ? null : (value) => setState(() {
                    if (value == true) {
                      if (response.$2 == 'No advice') {
                        responses.clear();
                      } else {
                        responses.remove('No advice');
                      }
                      responses.add(response.$2);
                    } else {
                      responses.remove(response.$2);
                    }
                  }),
                ),
              const Divider(color: line),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                secondary: const CircleAvatar(backgroundColor: beige, child: Icon(Icons.visibility_off_outlined, color: green)),
                title: const Text('Post anonymously', style: TextStyle(fontWeight: FontWeight.w800)),
                subtitle: const Text('Your username won’t be shown.'),
                value: anonymous,
                onChanged: busy ? null : (value) => setState(() => anonymous = value),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy ? null : _share,
                style: FilledButton.styleFrom(backgroundColor: green, padding: const EdgeInsets.symmetric(vertical: 17), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                child: Text(busy ? 'Sharing…' : 'Share with the Village', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _PrivacyPoint extends StatelessWidget {
  const _PrivacyPoint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.check_rounded, color: _ShareVillageScreenState.green, size: 20),
      const SizedBox(width: 8),
      Expanded(child: Text(text)),
    ]),
  );
}
