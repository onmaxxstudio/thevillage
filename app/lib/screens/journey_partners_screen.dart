import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../widgets/home_typography.dart';
import '../services/village_community_catalog.dart';

const _cream = Color(0xFFFFFAF1);
const _green = Color(0xFF274A33);
const _line = Color(0xFFE3D8C9);
const _sage = Color(0xFFE8EBDD);
const _topics = ['Personal growth', 'Fitness & habits', 'Parenting', 'Career & learning',
  'Financial wellness', 'Relationships', 'Grief & life changes', 'Faith & reflection'];
const _rhythms = ['Daily check-ins', 'Weekly check-ins', 'Flexible'];
const _reasons = ['Harassment', 'Hate or discrimination', 'Dangerous advice',
  'Spam or scam', 'Privacy concern', 'Other'];

Map<String, dynamic> _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
List<Map<String, dynamic>> _rows(dynamic value) =>
    value is List ? value.whereType<Map>().map(_map).toList() : [];
String _string(dynamic value) => value is String ? value : '';

abstract interface class JourneyPartnerGateway {
  Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> fields = const {}]);
}

class FirebaseJourneyPartnerGateway implements JourneyPartnerGateway {
  @override
  Future<Map<String, dynamic>> call(String action, [Map<String, dynamic> fields = const {}]) async {
    final function = FirebaseFunctions.instanceFor(region: 'us-east1').httpsCallable(
      'journeyPartner', options: HttpsCallableOptions(timeout: const Duration(seconds: 18)));
    final result = await function.call(<String, dynamic>{'action': action, ...fields});
    return _map(result.data);
  }
}

String _error(Object error) {
  if (error is FirebaseFunctionsException) {
    if (['not-found', 'unavailable', 'internal', 'deadline-exceeded'].contains(error.code)) {
      return 'Journey Partners is not available right now. Your existing Circle is unaffected. Please try again later.';
    }
    if (error.message != null && error.message!.isNotEmpty) return error.message!;
  }
  return 'Could not complete this action. Please try again.';
}

Widget _title(String title) => Builder(builder: (context) => Text(title,
    style: HomeCardTypography.forNativeOverview(context).title.copyWith(color: _green)));
Widget _note(String text) => Builder(builder: (context) => Text(text, style: HomeCardTypography.forNativeOverview(context).subtitle.copyWith(color: _green, height: 1.4)));
Widget _panel(Widget child) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(color: const Color(0xFFFFFCF6), borderRadius: BorderRadius.circular(16),
    border: Border.all(color: _line)),
  child: child,
);
Widget _pageBody(Widget child) => SafeArea(child: Center(child: ConstrainedBox(
  constraints: const BoxConstraints(maxWidth: 740), child: child)));

class JourneyPartnersScreen extends StatefulWidget {
  const JourneyPartnersScreen({super.key, this.gateway});
  final JourneyPartnerGateway? gateway;
  @override
  State<JourneyPartnersScreen> createState() => _JourneyPartnersScreenState();
}

class _JourneyPartnersScreenState extends State<JourneyPartnersScreen> {
  late final JourneyPartnerGateway _api = widget.gateway ?? FirebaseJourneyPartnerGateway();
  Map<String,dynamic>? _home;
  List<Map<String,dynamic>>? _candidates;
  bool _busy = false;
  bool get _lifeReady => _home?['lifeTogetherVersion'] == 1;
  String? _message;

  @override
  void initState() {
    super.initState();
    _refresh();
  }
  Future<void> _perform(Future<void> Function() task) async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    try { await task(); }
    on Object catch (error) { if (mounted) setState(() => _message = _error(error)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _refresh() => _perform(() async {
    final home = await _api.call('home');
    if (mounted) setState(() { _home = home; _candidates = null; });
  });
  Future<void> _search() => _perform(() async {
    final result = await _api.call('search');
    if (mounted) setState(() => _candidates = _rows(result['candidates']));
  });
  Future<void> _request(String alias) => _perform(() async {
    final home = await _api.call('request', {'alias': alias});
    if (mounted) setState(() {
      _home = home;
      _candidates?.removeWhere((person) => person['alias'] == alias);
      _message = 'Your anonymous invitation was sent. A connection opens only after acceptance.';
    });
  });
  Future<void> _listingSafety(String alias) async {
    final action = await showDialog<String>(context: context, builder: (context) =>
      SimpleDialog(title: const Text('Request safety'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(context, 'block'), child: const Text('Block this member')),
        SimpleDialogOption(onPressed: () => Navigator.pop(context, 'report'), child: const Text('Report and block')),
        SimpleDialogOption(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      ]));
    if (!mounted || action == null) return;
    String? reason;
    if (action == 'report') {
      reason = await showDialog<String>(context: context, builder: (context) =>
        SimpleDialog(title: const Text('Why are you reporting?'), children: [
          for (final item in _reasons) SimpleDialogOption(onPressed: () => Navigator.pop(context, item), child: Text(item)),
        ]));
      if (!mounted || reason == null) return;
    }
    await _perform(() async {
      final result = await _api.call('listingSafety', {'alias': alias, 'change': action, if (reason != null) 'reason': reason});
      if (mounted) setState(() {
        _home = result;
        _candidates?.removeWhere((person) => person['alias'] == alias);
        _message = action == 'report' ? 'Request reported and member blocked.' : 'Member blocked.';
      });
    });
  }
  Future<void> _change(String roomId, String action) => _perform(() async {
    final home = await _api.call('change', {'roomId': roomId, 'change': action});
    if (mounted) setState(() => _home = home);
  });
  Future<void> _leave() => _perform(() async {
    final home = await _api.call('leave');
    if (mounted) setState(() { _home = home; _candidates = null; });
  });
  Future<void> _enroll() async {
    final profile = _map(_home?['profile']);
    final result = await Navigator.of(context).push<Map<String,dynamic>>(
      MaterialPageRoute(builder: (_) => _JourneyEnrollPage(api: _api, profile: profile, lifeReady: _lifeReady)));
    if (mounted && result != null) setState(() { _home = result; _candidates = null; _message = null; });
  }
  Future<void> _openConversation(Map<String,dynamic> room) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => _JourneyConversationPage(api: _api, room: room)));
    if (mounted) await _refresh();
  }
  Future<void> _safety(Map<String,dynamic> room) async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _JourneySafetyPage(api: _api, roomId: _string(room['id']), members: _rows(room['members']))));
    if (mounted && result == true) await _refresh();
  }

  Widget _room(Map<String,dynamic> room) {
    final status = _string(room['status']), id = _string(room['id']);
    final incoming = room['incoming'] == true;
    final isGroup = room['kind'] == 'group';
    final groupInvitation = room['kind'] == 'group-invite';
    return _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const CircleAvatar(backgroundColor: _sage, child: Icon(Icons.person_outline, color: _green)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(isGroup ? 'Group journey · ${room['memberCount']} members' : groupInvitation ? 'Group join request' : 'Anonymous journey partner', style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(_string(room['topic'])),
        ])),
      ]),
      if (_string(room['goal']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_string(room['goal']))),
      const SizedBox(height: 8),
      _note(switch (status) {
        'accepted' => 'Connected • private journey chat',
        'pending' => groupInvitation ? (incoming ? 'Someone wants to join your small group.' : 'Waiting for the group organizer to accept.') : incoming ? 'They invited you to journey together.' : 'Waiting for your partner to accept.',
        'declined' => 'Invitation declined.',
        _ => 'Journey ended.',
      }),
      if (status == 'pending' && incoming)
        Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton(onPressed: _busy ? null : () => _change(id, 'accept'), child: const Text('Accept')),
          OutlinedButton(onPressed: _busy ? null : () => _change(id, 'decline'), child: const Text('Decline')),
          TextButton(onPressed: _busy ? null : () => _safety(room), child: const Text('Safety options')),
        ]),
      if (status == 'pending' && !incoming)
        TextButton(onPressed: _busy ? null : () => _change(id, 'end'), child: const Text('Withdraw invitation')),
      if (isGroup && status != 'accepted' && room['canLeave'] == true)
        TextButton(onPressed: () => _safety(room), child: const Text('Leave group or safety options')),
      if (status == 'accepted')
        Wrap(spacing: 8, children: [
          FilledButton.icon(onPressed: () => _openConversation(room),
            icon: const Icon(Icons.chat_bubble_outline), label: const Text('Open journey')),
          TextButton(onPressed: () => _safety(room), child: const Text('Safety options')),
        ]),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final profile = _map(_home?['profile']);
    final active = profile['active'] == true;
    final rooms = _rows(_home?['rooms']);
    return Scaffold(
      backgroundColor: _cream,
      appBar: AppBar(backgroundColor: _cream, foregroundColor: _green,
        title: Text('Life Together', style: HomeOverviewTypography.header(context, native: true)),
        actions: [IconButton(tooltip: 'Refresh', onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh))]),
      body: _pageBody(RefreshIndicator(onRefresh: _refresh, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (widget.gateway == null) ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(lifeTogetherCover, height: 150, width: double.infinity,
                fit: BoxFit.contain, errorBuilder: (_, error, stack) => const SizedBox(height: 64,
                  child: Center(child: Icon(Icons.diversity_1_outlined, size: 36, color: _green))))),
            if (widget.gateway != null) const Icon(Icons.diversity_1_outlined, size: 36, color: _green),
            const SizedBox(height: 10),
            _title('Find your people. Share your journey.'),
            const SizedBox(height: 8),
            _note('Find a partner or small group with a similar goal. Your name, avatar and profile stay private.'),
          ])),
          if (_busy) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
          if (_message != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: _note(_message!)),
          if (_home == null && !_busy)
            OutlinedButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          if (_home != null) ...[
            if (!_lifeReady) Padding(padding: const EdgeInsets.only(top: 12),
              child: _note('Life Together requests and groups are not available on this server yet. Existing anonymous journeys still work.')),
            const SizedBox(height: 16),
            if (!active) ...[
              _title(_lifeReady ? 'Post a journey request' : 'Find your journey partner'),
              const SizedBox(height: 5),
              _note('Choose a goal, partner or group, and a check-in rhythm. Requests stay visible for seven days and can be renewed or removed anytime.'),
              const SizedBox(height: 10),
              FilledButton(onPressed: _busy ? null : _enroll, child: Text(_lifeReady ? 'Post a request' : 'Join anonymously')),
            ] else ...[
              _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Your anonymous listing is active', style: TextStyle(fontWeight: FontWeight.w700, color: _green)),
                const SizedBox(height: 5),
                Text('${profile['topic']} · ${profile['rhythm']}'),
                if (_string(profile['goal']).isNotEmpty) Text(_string(profile['goal'])),
                if (_string(profile['mode']).isNotEmpty) Text(profile['mode'] == 'group' ? 'Small group (up to 5)' : 'One-on-one'),
                Wrap(spacing: 8, children: [
                  TextButton(onPressed: _busy ? null : _enroll, child: const Text('Edit or renew')),
                  TextButton(onPressed: _busy ? null : _leave, child: const Text('Pause discovery')),
                ]),
              ])),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _busy ? null : _search,
                icon: const Icon(Icons.search), label: const Text('Find matching partners')),
              if (_candidates != null) ...[
                const SizedBox(height: 12),
                _title('Matching requests'),
                if (_candidates!.isEmpty) _note('No matching requests yet. Keep your listing active and check back.'),
                for (final candidate in _candidates!) Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(candidate['mode'] == 'group' ? 'Looking for a small group' : 'Looking for a journey partner', style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (_string(candidate['goal']).isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Text(_string(candidate['goal']))),
                    Text('${candidate['topic']} · ${candidate['rhythm']}'),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _busy ? null : () => _request(_string(candidate['alias'])),
                      child: Text(candidate['mode'] == 'group' ? 'Request to join' : 'Invite to journey')),
                    if (_lifeReady) TextButton(onPressed: _busy ? null : () => _listingSafety(_string(candidate['alias'])), child: const Text('Report or block')),
                  ])),
                ),
              ],
            ],
            const SizedBox(height: 12),
            _note('18+ only. Connections require acceptance. Small groups may include up to five adults. Moderators may review reports for safety. Never share identifying details, contact information or money.'),
            const SizedBox(height: 22),
            _title('Your journeys'),
            const SizedBox(height: 8),
            if (rooms.isEmpty) _note('Your invitations and accepted journey partners will appear here.'),
            for (final room in rooms) Padding(padding: const EdgeInsets.only(bottom: 10), child: _room(room)),
          ],
        ],
      ))),
    );
  }
}

class _JourneyEnrollPage extends StatefulWidget {
  const _JourneyEnrollPage({required this.api, required this.profile, required this.lifeReady});
  final bool lifeReady;
  final JourneyPartnerGateway api;
  final Map<String,dynamic> profile;
  @override
  State<_JourneyEnrollPage> createState() => _JourneyEnrollPageState();
}
class _JourneyEnrollPageState extends State<_JourneyEnrollPage> {
  String? _topic, _rhythm;
  String _mode = 'individual';
  final _goal = TextEditingController();
  bool _adult = false, _busy = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _topic = _topics.contains(p['topic']) ? p['topic'] as String : null;
    _rhythm = _rhythms.contains(p['rhythm']) ? p['rhythm'] as String : null;
    _mode = p['mode'] == 'group' ? 'group' : 'individual';
    _goal.text = _string(p['goal']);
  }
  @override
  void dispose() { _goal.dispose(); super.dispose(); }
  Future<void> _save() async {
    if (_busy || !_adult || _topic == null || _rhythm == null || (widget.lifeReady && _goal.text.trim().isEmpty)) return;
    setState(() { _busy = true; _message = null; });
    try {
      final home = await widget.api.call('enroll', {'topic': _topic, 'rhythm': _rhythm, 'adult': _adult, if (widget.lifeReady) ...{'mode': _mode, 'goal': _goal.text.trim()}});
      if (mounted) Navigator.pop(context, home);
    } on Object catch (error) { if (mounted) setState(() => _message = _error(error)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _cream,
    appBar: AppBar(backgroundColor: _cream, foregroundColor: _green, title: const Text('Your journey')),
    body: _pageBody(ListView(padding: const EdgeInsets.all(20), children: [
      _title('What are you working on?'),
      const SizedBox(height: 12),
      if (widget.lifeReady) ...[
        TextField(controller: _goal, maxLength: 240, minLines: 2, maxLines: 4,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Describe your goal', hintText: 'What would you like to work on together?', border: OutlineInputBorder())),
        _note('Do not share your name, location, contact information or other identifying details.'),
        RadioListTile<String>(value: 'individual', groupValue: _mode,
          onChanged: _busy ? null : (v) => setState(() => _mode = v!), title: const Text('One-on-one partner')),
        RadioListTile<String>(value: 'group', groupValue: _mode,
          onChanged: _busy ? null : (v) => setState(() => _mode = v!), title: const Text('Small group (up to 5)'),
          subtitle: const Text('You approve join requests. Members can join later and see messages sent after joining.')),
        const Divider(),
      ],
      for (final topic in _topics) RadioListTile<String>(
        value: topic, groupValue: _topic, title: Text(topic),
        onChanged: _busy ? null : (v) => setState(() => _topic = v)),
      const Divider(),
      _title('How often would you like to connect?'),
      for (final rhythm in _rhythms) RadioListTile<String>(
        value: rhythm, groupValue: _rhythm, title: Text(rhythm),
        onChanged: _busy ? null : (v) => setState(() => _rhythm = v)),
      CheckboxListTile(value: _adult, onChanged: _busy ? null : (v) => setState(() => _adult = v ?? false),
        title: const Text('I am 18 or older and want to join the anonymous directory.')),
      if (_message != null) _note(_message!),
      FilledButton(onPressed: _busy || !_adult || _topic == null || _rhythm == null || (widget.lifeReady && _goal.text.trim().isEmpty) ? null : _save,
        child: Text(_busy ? 'Posting…' : widget.lifeReady ? 'Publish request' : 'Join anonymously')),
    ])),
  );
}

class _JourneyConversationPage extends StatefulWidget {
  const _JourneyConversationPage({required this.api, required this.room});
  final JourneyPartnerGateway api;
  final Map<String,dynamic> room;
  @override
  State<_JourneyConversationPage> createState() => _JourneyConversationPageState();
}
class _JourneyConversationPageState extends State<_JourneyConversationPage> {
  final _controller = TextEditingController();
  List<Map<String,dynamic>> _messages = [];
  bool _busy = false, _connected = false;
  String? _message;
  Timer? _timer;
  String get _id => _string(widget.room['id']);
  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) _load();
    });
  }
  @override
  void dispose() { _timer?.cancel(); _controller.dispose(); super.dispose(); }
  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    try {
      final r = await widget.api.call('messages', {'roomId': _id});
      if (mounted) setState(() { _messages = _rows(r['messages']); _connected = true; _message = null; });
    } on Object catch (error) {
      if (mounted) setState(() { _connected = false; _messages = []; _message = _error(error); });
    } finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _send() async {
    final text = _controller.text.trim();
    if (_busy || !_connected || text.isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await widget.api.call('send', {'roomId': _id, 'text': text});
      if (mounted) setState(() { _messages = _rows(r['messages']); _controller.clear(); _message = null; });
    } on Object catch(error) { if (mounted) setState(() => _message = _error(error)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  Future<void> _safety() async {
    var room = widget.room;
    try {
      final home = await widget.api.call('home');
      for (final item in _rows(home['rooms'])) { if (item['id'] == _id) { room = item; break; } }
    } on Object { /* Retain the last visible members if refresh fails. */ }
    if (!mounted) return;
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _JourneySafetyPage(api: widget.api, roomId: _id, members: _rows(room['members']))));
    if (mounted && result == true) Navigator.pop(context);
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _cream,
    appBar: AppBar(backgroundColor: _cream, foregroundColor: _green,
      title: Text(widget.room['kind'] == 'group' ? 'Group journey' : 'Anonymous journey'),
      actions: [IconButton(tooltip: 'Safety options', icon: const Icon(Icons.shield_outlined), onPressed: _safety),
        IconButton(tooltip: 'Refresh messages', icon: const Icon(Icons.refresh), onPressed: _busy ? null : _load)]),
    body: _pageBody(Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: _note(widget.room['kind'] == 'group' ? 'Private to accepted group members. Do not share identifying or contact details.' : 'Private to the two partners. Do not share identifying or contact details.')),
      if (_message != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: _note(_message!)),
      if (_busy) const LinearProgressIndicator(),
      Expanded(child: ListView(padding: const EdgeInsets.all(12), children: [
        if (_connected && _messages.isEmpty) _note('Say hello and decide how you want to support each other.'),
        for (final m in _messages) Align(
          alignment: m['mine'] == true ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: m['mine'] == true ? _sage : Colors.white,
              borderRadius: BorderRadius.circular(13), border: Border.all(color: _line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m['mine'] == true ? 'You' : (_string(m['senderLabel']).isEmpty ? 'Your partner' : _string(m['senderLabel'])), style: const TextStyle(color: _green, fontWeight: FontWeight.w700, fontSize: 11)),
              Text(_string(m['text'])),
            ]),
          ),
        ),
      ])),
      if (_connected) Padding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 12), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: TextField(controller: _controller, maxLength: 500, minLines: 1, maxLines: 3,
          decoration: const InputDecoration(hintText: 'Write a message', border: OutlineInputBorder()))),
        IconButton(tooltip: 'Send', onPressed: _busy ? null : _send, icon: const Icon(Icons.send_rounded, color: _green)),
      ])),
    ])),
  );
}

class _JourneySafetyPage extends StatefulWidget {
  const _JourneySafetyPage({required this.api, required this.roomId, this.members = const []});
  final List<Map<String,dynamic>> members;
  final JourneyPartnerGateway api;
  final String roomId;
  @override
  State<_JourneySafetyPage> createState() => _JourneySafetyPageState();
}
class _JourneySafetyPageState extends State<_JourneySafetyPage> {
  final _details = TextEditingController();
  String _action = 'end';
  String? _reason, _message, _memberToken;
  bool _busy = false;
  @override
  void dispose() { _details.dispose(); super.dispose(); }
  Future<void> _submit() async {
    if (_busy || (_action == 'report' && _reason == null) || (widget.members.isNotEmpty && _action != 'end' && _memberToken == null)) return;
    setState(() => _busy = true);
    try {
      await widget.api.call('change', {'roomId': widget.roomId, 'change': _action, if (_memberToken != null) 'memberToken': _memberToken,
        if (_action == 'report') ...{'reason': _reason, 'details': _details.text.trim()}});
      if (mounted) Navigator.pop(context, true);
    } on Object catch(error) { if (mounted) setState(() => _message = _error(error)); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _cream,
    appBar: AppBar(backgroundColor: _cream, foregroundColor: _green, title: const Text('Journey safety')),
    body: _pageBody(ListView(padding: const EdgeInsets.all(20), children: [
      _title('You decide who you connect with.'),
      RadioListTile<String>(value: 'end', groupValue: _action, title: Text(widget.members.isEmpty ? 'End this journey' : 'Leave group'),
        subtitle: const Text('Stops the conversation.'), onChanged: _busy ? null : (v) => setState(() => _action = v!)),
      RadioListTile<String>(value: 'block', groupValue: _action, title: Text(widget.members.isEmpty ? 'Block this partner' : 'Block member and leave group'),
        subtitle: const Text('Ends the journey and prevents future invitations.'), onChanged: _busy ? null : (v) => setState(() => _action = v!)),
      RadioListTile<String>(value: 'report', groupValue: _action, title: const Text('Report and block'),
        subtitle: const Text('Sends a private report to Village moderators and ends the connection.'),
        onChanged: _busy ? null : (v) => setState(() => _action = v!)),
      if (widget.members.isNotEmpty && _action != 'end') ...[
        _note('Choose the member. Blocking or reporting also leaves the group.'),
        for (final member in widget.members) RadioListTile<String>(
          value: _string(member['token']), groupValue: _memberToken,
          title: Text(_string(member['label'])),
          onChanged: _busy ? null : (v) => setState(() => _memberToken = v)),
      ],
      if (_action == 'report') ...[
        for (final reason in _reasons) RadioListTile<String>(value: reason, groupValue: _reason,
          title: Text(reason), onChanged: _busy ? null : (v) => setState(() => _reason = v)),
        TextField(controller: _details, maxLength: 450, maxLines: 3,
          decoration: const InputDecoration(labelText: 'What happened? (Optional)', border: OutlineInputBorder())),
      ],
      if (_message != null) _note(_message!),
      FilledButton(onPressed: _busy || (_action == 'report' && _reason == null) || (widget.members.isNotEmpty && _action != 'end' && _memberToken == null) ? null : _submit,
        child: Text(_busy ? 'Working…' : switch (_action) {'report'=>'Report and block', 'block'=>'Block partner', _=>'End journey'})),
    ])),
  );
}
