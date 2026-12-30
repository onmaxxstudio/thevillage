import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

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

Widget _title(String title) => Text(title,
    style: const TextStyle(fontFamily: 'VillagePlusDisplay', color: _green, fontSize: 25, fontWeight: FontWeight.w700));
Widget _note(String text) => Text(text, style: const TextStyle(color: _green, height: 1.4));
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
    if (mounted) setState(() => _home = home);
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
      MaterialPageRoute(builder: (_) => _JourneyEnrollPage(api: _api, profile: profile)));
    if (mounted && result != null) setState(() { _home = result; _candidates = null; _message = null; });
  }
  Future<void> _openConversation(Map<String,dynamic> room) async {
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => _JourneyConversationPage(api: _api, room: room)));
    if (mounted) await _refresh();
  }
  Future<void> _safety(Map<String,dynamic> room) async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _JourneySafetyPage(api: _api, roomId: _string(room['id']))));
    if (mounted && result == true) await _refresh();
  }

  Widget _room(Map<String,dynamic> room) {
    final status = _string(room['status']), id = _string(room['id']);
    final incoming = room['incoming'] == true;
    return _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const CircleAvatar(backgroundColor: _sage, child: Icon(Icons.person_outline, color: _green)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Anonymous journey partner', style: TextStyle(fontWeight: FontWeight.w700)),
          Text(_string(room['topic'])),
        ])),
      ]),
      const SizedBox(height: 8),
      _note(switch (status) {
        'accepted' => 'Connected • private journey chat',
        'pending' => incoming ? 'They invited you to journey together.' : 'Waiting for your partner to accept.',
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
        title: const Text('Journey Partners'),
        actions: [IconButton(tooltip: 'Refresh', onPressed: _busy ? null : _refresh, icon: const Icon(Icons.refresh))]),
      body: _pageBody(RefreshIndicator(onRefresh: _refresh, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.diversity_1_outlined, size: 36, color: _green),
            const SizedBox(height: 10),
            _title('You don’t have to do life alone.'),
            const SizedBox(height: 8),
            _note('Find someone anywhere in the Village working toward a similar goal. Your profile, name and avatar are not shown to your partner.'),
            const SizedBox(height: 8),
            _note('For members 18 and older. Both people must agree before chatting. Moderators may review reports for safety. Never share identifying details, contact information or money.'),
          ])),
          if (_busy) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator()),
          if (_message != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: _note(_message!)),
          if (_home == null && !_busy)
            OutlinedButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Try again')),
          if (_home != null) ...[
            const SizedBox(height: 16),
            if (!active) ...[
              _title('Find your journey partner'),
              const SizedBox(height: 5),
              _note('Choose a goal and a check-in rhythm. Your anonymous listing lasts seven days and can be renewed or removed anytime.'),
              const SizedBox(height: 10),
              FilledButton(onPressed: _busy ? null : _enroll, child: const Text('Join anonymously')),
            ] else ...[
              _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Your anonymous listing is active', style: TextStyle(fontWeight: FontWeight.w700, color: _green)),
                const SizedBox(height: 5),
                Text('${profile['topic']} · ${profile['rhythm']}'),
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
                _title('Available partners'),
                if (_candidates!.isEmpty) _note('No matching partners yet. Keep your listing active and check back.'),
                for (final candidate in _candidates!) Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Anonymous Village member', style: TextStyle(fontWeight: FontWeight.w700)),
                    Text('${candidate['topic']} · ${candidate['rhythm']}'),
                    const SizedBox(height: 8),
                    OutlinedButton(onPressed: _busy ? null : () => _request(_string(candidate['alias'])),
                      child: const Text('Invite to journey')),
                  ])),
                ),
              ],
            ],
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
  const _JourneyEnrollPage({required this.api, required this.profile});
  final JourneyPartnerGateway api;
  final Map<String,dynamic> profile;
  @override
  State<_JourneyEnrollPage> createState() => _JourneyEnrollPageState();
}
class _JourneyEnrollPageState extends State<_JourneyEnrollPage> {
  String? _topic, _rhythm;
  bool _adult = false, _busy = false;
  String? _message;
  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _topic = _topics.contains(p['topic']) ? p['topic'] as String : null;
    _rhythm = _rhythms.contains(p['rhythm']) ? p['rhythm'] as String : null;
  }
  Future<void> _save() async {
    if (_busy || !_adult || _topic == null || _rhythm == null) return;
    setState(() { _busy = true; _message = null; });
    try {
      final home = await widget.api.call('enroll', {'topic': _topic, 'rhythm': _rhythm, 'adult': _adult});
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
      FilledButton(onPressed: _busy || !_adult || _topic == null || _rhythm == null ? null : _save,
        child: Text(_busy ? 'Joining…' : 'Join anonymously')),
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
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => _JourneySafetyPage(api: widget.api, roomId: _id)));
    if (mounted && result == true) Navigator.pop(context);
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _cream,
    appBar: AppBar(backgroundColor: _cream, foregroundColor: _green,
      title: const Text('Anonymous journey'),
      actions: [IconButton(tooltip: 'Safety options', icon: const Icon(Icons.shield_outlined), onPressed: _safety),
        IconButton(tooltip: 'Refresh messages', icon: const Icon(Icons.refresh), onPressed: _busy ? null : _load)]),
    body: _pageBody(Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: _note('Private to the two partners. Do not share identifying or contact details.')),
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
              Text(m['mine'] == true ? 'You' : 'Your partner', style: const TextStyle(color: _green, fontWeight: FontWeight.w700, fontSize: 11)),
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
  const _JourneySafetyPage({required this.api, required this.roomId});
  final JourneyPartnerGateway api;
  final String roomId;
  @override
  State<_JourneySafetyPage> createState() => _JourneySafetyPageState();
}
class _JourneySafetyPageState extends State<_JourneySafetyPage> {
  final _details = TextEditingController();
  String _action = 'end';
  String? _reason, _message;
  bool _busy = false;
  @override
  void dispose() { _details.dispose(); super.dispose(); }
  Future<void> _submit() async {
    if (_busy || (_action == 'report' && _reason == null)) return;
    setState(() => _busy = true);
    try {
      await widget.api.call('change', {'roomId': widget.roomId, 'change': _action,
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
      RadioListTile<String>(value: 'end', groupValue: _action, title: const Text('End this journey'),
        subtitle: const Text('Stops the conversation.'), onChanged: _busy ? null : (v) => setState(() => _action = v!)),
      RadioListTile<String>(value: 'block', groupValue: _action, title: const Text('Block this partner'),
        subtitle: const Text('Ends the journey and prevents future invitations.'), onChanged: _busy ? null : (v) => setState(() => _action = v!)),
      RadioListTile<String>(value: 'report', groupValue: _action, title: const Text('Report and block'),
        subtitle: const Text('Sends a private report to Village moderators and ends the connection.'),
        onChanged: _busy ? null : (v) => setState(() => _action = v!)),
      if (_action == 'report') ...[
        for (final reason in _reasons) RadioListTile<String>(value: reason, groupValue: _reason,
          title: Text(reason), onChanged: _busy ? null : (v) => setState(() => _reason = v)),
        TextField(controller: _details, maxLength: 450, maxLines: 3,
          decoration: const InputDecoration(labelText: 'What happened? (Optional)', border: OutlineInputBorder())),
      ],
      if (_message != null) _note(_message!),
      FilledButton(onPressed: _busy || (_action == 'report' && _reason == null) ? null : _submit,
        child: Text(_busy ? 'Working…' : switch (_action) {'report'=>'Report and block', 'block'=>'Block partner', _=>'End journey'})),
    ])),
  );
}
