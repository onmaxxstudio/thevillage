import 'dart:convert';
import 'package:flutter/material.dart';
import '../widgets/village_tab_header.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/village_conversation_types.dart';
import '../navigation/village_navigation_scope.dart';
import '../services/village_post_service.dart';
import '../widgets/village_board_layout.dart';

/// Open the composer inside the signed-in tab navigator so the shared
/// navigation stays visible. Standalone feeds can still use the root navigator.
Future<bool?> openShareVillageComposer(
  BuildContext context, {
  String? initialType,
  String? initialCommunityId,
}) {
  final inAppShell = VillageNavigationScope.maybeOf(context) != null;
  return Navigator.of(context, rootNavigator: !inAppShell).push<bool>(
    MaterialPageRoute<bool>(builder: (_) => ShareVillageScreen(
      initialType: initialType,
      initialCommunityId: initialCommunityId,
    )),
  );
}

/// A lightweight social composer. Existing public-post and anonymous-owner
/// transactions remain the sole publishing path.
class ShareVillageScreen extends StatefulWidget {
  const ShareVillageScreen({super.key, this.initialType, this.initialCommunityId, this.rootTab = false});
  final bool rootTab;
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
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(alignment: Alignment.topCenter, children: [
                    const VillageAnonymousMark(size: 65),
                    Align(alignment: Alignment.topRight,
                      child: IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close))),
                  ]),
                  const SizedBox(height: 7),
                  const Text('Post Anonymously?', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 23)),
                  const SizedBox(height: 4),
                  const Text('Share freely while keeping the community safe and respectful.', textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, height: 1.25)),
                  const SizedBox(height: 13),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                  const SizedBox(height: 12),
                  FilledButton(onPressed: () => Navigator.pop(sheetContext, true), style: FilledButton.styleFrom(backgroundColor: green, minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(vertical: 11), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17))), child: const Text('Yes, Post Anonymously')),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: () => Navigator.pop(sheetContext, false), icon: const Icon(Icons.person_outline), label: const Text('Post with My Name'), style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42), foregroundColor: green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)))),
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

  Widget _draftMenu({double? iconSize, Color? color}) => PopupMenuButton<String>(
    tooltip: 'Draft options',
    enabled: !busy,
    onSelected: _draftAction,
    itemBuilder: (_) => const [
      PopupMenuItem(value: 'save', child: Text('Save draft')),
      PopupMenuItem(value: 'restore', child: Text('Restore draft')),
    ],
    icon: Icon(Icons.note_alt_outlined, size: iconSize, color: color),
  );

  @override
  Widget build(BuildContext context) {
    final form = Scaffold(
    backgroundColor: cream,
    appBar: widget.rootTab || VillageRootTabLayout.hasHeader(context) ? null : AppBar(
      backgroundColor: cream,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      toolbarHeight: 50,
      centerTitle: true,
      leading: IconButton(tooltip: 'Back', icon: const Icon(Icons.arrow_back_rounded), onPressed: busy ? null : () => _back()),
      title: const FittedBox(fit: BoxFit.scaleDown, child: Text('Share with the Village', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
      actions: [_draftMenu()],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(13, 7, 13, 16),
            children: [
              const Text('What’s happening in your life?',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              const Text('Share a story, ask a question, vent or get advice. Your village is here to listen.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.25)),
              const SizedBox(height: 9),
              TextField(
                enabled: !busy,
                controller: controller,
                minLines: 3,
                maxLines: 7,
                style: const TextStyle(fontSize: 14, height: 1.25),
                maxLength: 1500,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: 'Share what’s on your mind…',
                  isDense: true, contentPadding: const EdgeInsets.all(11),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: line)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: const BorderSide(color: line))),
              ),
              const SizedBox(height: 8),
              const Text('Choose a conversation type', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 7),
              LayoutBuilder(builder: (context, constraints) => Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (final type in [for (final index in [0, 1, 2, 6, 5, 3, 4, 7]) villageConversationTypes[index]])
                    SizedBox(
                      width: (constraints.maxWidth - 6) / 2,
                      child: Semantics(
                        selected: selectedType == type.$1,
                        child: Material(
                          color: selectedType == type.$1 ? green : beige,
                          borderRadius: BorderRadius.circular(23),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(23),
                            onTap: busy ? null : () => setState(() => selectedType = type.$1),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                              child: Row(children: [
                                Icon(type.$2, color: selectedType == type.$1 ? Colors.white : green, size: 20),
                                const SizedBox(width: 5),
                                Expanded(child: Text(type.$1, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: selectedType == type.$1 ? Colors.white : Colors.black87))),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              )),
              const SizedBox(height: 11),
              Row(children: [
                const Text('Share in', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(width: 12),
                Expanded(child: DropdownButtonFormField<String>(
                  key: ValueKey(communityId),
                  initialValue: communityId ?? '',
                  isExpanded: true,
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                  decoration: InputDecoration(isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: line))),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('The Village')),
                    for (final community in villagePublicDestinations.entries)
                      DropdownMenuItem(value: community.key, child: Text(community.value)),
                  ],
                  onChanged: busy ? null : (value) => setState(() => communityId = value == '' ? null : value),
                )),
              ]),
              const SizedBox(height: 3),
              const Text('Visible to signed-in Village members.', style: TextStyle(fontSize: 10.5)),
              const SizedBox(height: 10),
              const Text('What do you need from your village today?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              const Text('Select all that apply (optional).', style: TextStyle(fontSize: 12)),
              for (final response in villageResponsePreferences)
                CheckboxListTile(
                  dense: true,
                  visualDensity: const VisualDensity(horizontal: -3, vertical: -4),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  activeColor: green,
                  title: Text(response.$1, style: const TextStyle(fontSize: 12.5)),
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
                secondary: const VillageAnonymousMark(size: 38),
                title: const Text('Post anonymously', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                subtitle: const Text('Your username won’t be shown.', style: TextStyle(fontSize: 12)),
                value: anonymous,
                onChanged: busy ? null : (value) => setState(() => anonymous = value),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy ? null : _share,
                style: FilledButton.styleFrom(backgroundColor: green, padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                child: Text(busy ? 'Sharing…' : 'Share with the Village', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              ),
            ],
          ),
        ),
      ),
    ),
    );
    if (!widget.rootTab) return form;
    return VillageRootTabLayout(
      title: 'Share with the Village',
      onMenu: VillageNavigationScope.of(context).onOpenMenu,
      trailingBuilder: (iconSize) =>
          _draftMenu(iconSize: iconSize, color: VillageTabHeader.forest),
      child: form,
    );
  }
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
      Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.2))),
    ]),
  );
}
