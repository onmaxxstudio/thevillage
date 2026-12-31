import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/community_hub_service.dart';
import '../services/village_community_catalog.dart';
import '../widgets/home_typography.dart';

const _green = Color(0xFF073C24);
const _cream = Color(0xFFFFFAF1);
const _line = Color(0xFFE3D8C9);
const categories = <String, String>{
  'bookClub': 'Book Club', 'watchParties': 'Watch Parties', 'meetups': 'Meetups',
  'activities': 'Shared Activities', 'gatherings': 'Village Gatherings',
};
// The approved Life Together mockup is proportioned for a 390px phone.
double lifeTogetherScale(BuildContext context) =>
    (MediaQuery.sizeOf(context).width / 390).clamp(.82, 1.2).toDouble();
TextStyle lifeTogetherSectionStyle(BuildContext context, HomeCardTypography type) =>
    type.title.copyWith(color: _green, fontSize: 19 * lifeTogetherScale(context), height: 1.12);
TextStyle lifeTogetherBodyStyle(BuildContext context, HomeCardTypography type) =>
    type.subtitle.copyWith(color: const Color(0xFF435447), fontSize: 13 * lifeTogetherScale(context), height: 1.3);

typedef ExperienceRow = Map<String, dynamic>;
List<ExperienceRow> _rows(dynamic value) => value is List
    ? value.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList() : [];
String _str(ExperienceRow row, String key) => (row[key] ?? '').toString();
int _int(ExperienceRow row, String key) => (row[key] as num?)?.toInt() ?? 0;

abstract interface class LifeExperienceGateway {
  Future<ExperienceRow> call(String action, [ExperienceRow fields = const {}]);
}
class FirebaseLifeExperienceGateway implements LifeExperienceGateway {
  @override
  Future<ExperienceRow> call(String action, [ExperienceRow fields = const {}]) async {
    final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
        .httpsCallable('lifeExperience', options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
        .call(<String, dynamic>{'action': action, ...fields});
    return Map<String, dynamic>.from(result.data as Map);
  }
}

String _error(Object error) {
  if (error is FirebaseFunctionsException &&
      !['unavailable', 'not-found', 'internal', 'deadline-exceeded'].contains(error.code)) {
    return error.message ?? 'Could not complete this action.';
  }
  return 'Community hosting is unavailable right now. Please try again later.';
}

class LifeExperienceHosting extends StatefulWidget {
  const LifeExperienceHosting({super.key, this.selectedCategory, this.gateway, this.onFind, this.official, this.hasOfficial = false, this.discovery, this.upcomingKey});
  final String? selectedCategory;
  final LifeExperienceGateway? gateway;
  final VoidCallback? onFind;
  final Widget? official;
  final bool hasOfficial;
  // The discovery layout is supplied by the Life Together overview.
  // Standalone callers retain their existing controls and layout.
  final Widget? discovery;
  final Key? upcomingKey;
  @override
  State<LifeExperienceHosting> createState() => _LifeExperienceHostingState();
}

class _LifeExperienceHostingState extends State<LifeExperienceHosting> {
  late final LifeExperienceGateway _api = widget.gateway ?? FirebaseLifeExperienceGateway();
  ExperienceRow? _home;
  bool _busy = false;
  bool _showReview = false;
  String? _message;
  bool get _signedIn => widget.gateway != null ||
      (Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null);
  bool get _admin => _home?['admin'] == true;
  @override
  void initState() {
    super.initState();
    if (_signedIn) _run(() => _api.call('home'));
  }

  Future<void> _run(Future<ExperienceRow> Function() task, [String? success]) async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    try {
      final data = await task();
      if (mounted) setState(() { _home = data; _message = success; });
    } on Object catch (error) {
      if (mounted) setState(() { _message = _error(error); });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _host([ExperienceRow? existing]) async {
    if (_home == null || _busy) return;
    final values = await Navigator.of(context).push<ExperienceRow>(MaterialPageRoute(
      builder: (_) => _HostForm(existing: existing, category: widget.selectedCategory, admin: _admin),
    ));
    if (!mounted || values == null) return;
    await _run(() => _api.call(existing == null ? 'create' : 'edit', {
      ...values, if (existing != null) 'id': existing['id'],
    }), _admin ? 'Experience saved.' : 'Submitted for administrator approval.');
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(context: context, builder: (context) => AlertDialog(
        title: Text(title), content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm')),
        ],
      )) ?? false;

  Future<void> _change(ExperienceRow row, String action, {ExperienceRow fields = const {}, String? success}) =>
      _run(() => _api.call(action, {'id': row['id'], ...fields}), success);

  Future<void> _moderate(ExperienceRow row, String action) async {
    if (action == 'approve') {
      if (!await _confirm('Approve experience?', 'Check the content, audience, and meeting location before publishing.')) return;
      if (mounted) await _change(row, action, success: 'Experience published.');
      return;
    }
    final controller = TextEditingController();
    final note = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: Text(action == 'reject' ? 'Decline experience' : 'Remove experience'),
      content: TextField(controller: controller, maxLength: 300, maxLines: 3,
        decoration: const InputDecoration(labelText: 'Reason for the host')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(onPressed: () {
          if (controller.text.trim().isNotEmpty) Navigator.pop(context, controller.text.trim());
        }, child: const Text('Confirm')),
      ],
    ));
    controller.dispose();
    if (mounted && note != null) await _change(row, action, fields: {'note': note}, success: 'Moderation decision saved.');
  }

  Future<void> _safety(ExperienceRow row) async {
    final action = await showDialog<String>(context: context, builder: (context) => SimpleDialog(
      title: const Text('Experience safety'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(context, 'block'), child: const Text('Block host')),
        SimpleDialogOption(onPressed: () => Navigator.pop(context, 'report'), child: const Text('Report and block host')),
      ],
    ));
    if (!mounted || action == null) return;
    if (action == 'block') {
      if (await _confirm('Block host?', 'You will no longer see their experiences, and your RSVP will be removed.')) {
        if (mounted) await _change(row, 'block', success: 'Host blocked.');
      }
      return;
    }
    final reason = await showDialog<String>(context: context, builder: (context) => SimpleDialog(
      title: const Text('Report reason'), children: [
        for (final reason in ['Harassment', 'Spam or scam', 'Unsafe meetup', 'Privacy concern', 'Other'])
          SimpleDialogOption(onPressed: () => Navigator.pop(context, reason), child: Text(reason)),
      ],
    ));
    if (mounted && reason != null) await _change(row, 'report', fields: {'reason': reason}, success: 'Reported to moderators and host blocked.');
  }

  Future<void> _invite(ExperienceRow row) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await _api.call('inviteOptions', {'id': row['id']});
      if (!mounted) return;
      final members = _rows(result['members']);
      final recipient = await showDialog<String>(context: context, builder: (context) => SimpleDialog(
        title: const Text('Invite from My Circle'), children: [
          if (members.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No eligible Circle members to invite.')),
          for (final member in members) SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _str(member, 'uid')), child: Text(_str(member, 'name'))),
        ],
      ));
      if (recipient != null && mounted) {
        final home = await _api.call('invite', {'id': row['id'], 'recipientUid': recipient});
        if (mounted) setState(() { _home = home; _message = 'Invitation sent.'; });
      }
    } on Object catch (error) {
      if (mounted) setState(() => _message = _error(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _calendar(ExperienceRow row) async {
    final start = DateTime.fromMillisecondsSinceEpoch(_int(row, 'startsAt'), isUtc: true);
    String stamp(DateTime d) => d.toIso8601String().replaceAll('-', '').replaceAll(':', '').split('.').first + 'Z';
    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE', 'text': _str(row, 'title'),
      'dates': '${stamp(start)}/${stamp(start.add(Duration(minutes: _int(row, 'duration'))))}',
      'details': 'Free Life Together experience. Open Ask the Village for current event details and RSVP status.',
    });
    try { if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return; } on Object { /* show failure */ }
    if (mounted) setState(() => _message = 'Could not open your calendar.');
  }

  String _date(BuildContext context, ExperienceRow row) {
    final date = DateTime.fromMillisecondsSinceEpoch(_int(row, 'startsAt'));
    final labels = MaterialLocalizations.of(context);
    return '${labels.formatMediumDate(date)} · ${labels.formatTimeOfDay(TimeOfDay.fromDateTime(date))} (local time)';
  }

  Widget _card(ExperienceRow row, {bool management = false, bool moderation = false}) {
    final type = HomeCardTypography.forNativeOverview(context);
    final mine = row['mine'] == true, joined = row['joined'] == true;
    final published = row['status'] == 'published';
    final started = _int(row, 'startsAt') <= DateTime.now().millisecondsSinceEpoch;
    final full = _int(row, 'count') >= _int(row, 'capacity');
    final status = switch (_str(row, 'status')) {
      'pending' => 'Awaiting approval', 'published' => 'Published',
      'rejected' => 'Declined', 'cancelled' => 'Cancelled', _ => 'Unavailable',
    };
    final scope = switch(row['scope']) { 'circle' => 'Host’s Circle', 'community' => 'Community', _ => 'Entire Village' };
    final format = row['format'] == 'virtual' ? 'Virtual' : 'In person';
    final host = row['official'] == true ? 'Official Village event' : 'Hosted by ${_str(row, 'host')}';
    final location = _str(row, 'location');
    return Container(
      margin: const EdgeInsets.only(bottom: 9), padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFFFFCF6), borderRadius: BorderRadius.circular(16), border: Border.all(color: _line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(categories[_str(row, 'category')] ?? 'Experience', style: type.subtitle.copyWith(color: _green, fontWeight: FontWeight.w700))),
          if (!mine && published && !moderation)
            IconButton(tooltip: 'Report or block host', onPressed: _busy ? null : () => _safety(row), icon: const Icon(Icons.more_horiz, color: _green)),
        ]),
        Text(_str(row, 'title'), style: type.title.copyWith(color: _green)),
        const SizedBox(height: 5), Text(host, style: type.subtitle),
        const SizedBox(height: 5), Text(_date(context, row), style: type.subtitle),
        Text('$format · $scope · Free', style: type.subtitle),
        if (management || moderation) Text(status, style: type.subtitle.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 7), Text(_str(row, 'description'), style: type.subtitle.copyWith(height: 1.35)),
        const SizedBox(height: 6), Text('${_int(row, 'count')} / ${_int(row, 'capacity')} RSVPs', style: type.subtitle),
        if (_str(row, 'reviewNote').isNotEmpty && (management || moderation))
          Text('Moderator: ${_str(row, 'reviewNote')}', style: type.subtitle),
        if (location.isNotEmpty && (mine || joined || moderation)) ...[
          const SizedBox(height: 8),
          if (moderation || row['format'] == 'inPerson') SelectableText(location, style: type.subtitle),
          if (!moderation && row['format'] == 'virtual' && published)
            OutlinedButton.icon(onPressed: () async {
              final uri = Uri.tryParse(location);
              if (uri != null && uri.scheme == 'https') {
                try { if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return; } on Object { /* error below */ }
              }
              if (mounted) setState(() => _message = 'Could not open the meeting link.');
            }, icon: const Icon(Icons.open_in_new), label: const Text('Open meeting link')),
        ],
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          if (!management && !moderation && !mine && published)
            FilledButton(onPressed: _busy || (!joined && (full || started)) ? null : () => _change(row, joined ? 'leave' : 'join', success: joined ? 'RSVP removed.' : 'You’re going!'),
              style: FilledButton.styleFrom(backgroundColor: _green), child: Text(joined ? 'Cancel RSVP' : full ? 'Full' : started ? 'In progress' : 'RSVP')),
          if (!moderation && published && (mine || joined)) ...[
            OutlinedButton(onPressed: _busy || started ? null : () => _invite(row), child: const Text('Invite')),
            OutlinedButton(onPressed: () => _calendar(row), child: const Text('Add to calendar')),
          ],
          if (management && ['pending','published'].contains(row['status']) && !started) ...[
            OutlinedButton(onPressed: _busy || _int(row, 'count') > 0 ? null : () => _host(row), child: const Text('Edit')),
            TextButton(onPressed: _busy ? null : () async {
              if (await _confirm('Cancel this experience?', 'It will be removed from upcoming experiences.')) {
                if (mounted) await _change(row, 'cancel', success: 'Experience cancelled.');
              }
            }, child: const Text('Cancel experience')),
          ],
          if (moderation && row['status'] == 'pending') ...[
            FilledButton(onPressed: _busy ? null : () => _moderate(row, 'approve'), child: const Text('Approve')),
            OutlinedButton(onPressed: _busy ? null : () => _moderate(row, 'reject'), child: const Text('Decline')),
          ],
          if (moderation && published)
            TextButton(onPressed: _busy ? null : () => _moderate(row, 'remove'), child: const Text('Remove')),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (widget.discovery != null) widget.discovery!,
      if (widget.official != null) widget.official!,
    ]);
    final type = HomeCardTypography.forNativeOverview(context);
    final scale = lifeTogetherScale(context);
    final discovery = widget.discovery != null;
    final pending = _rows(_home?['review']).where((r) => r['status'] == 'pending').length;
    final upcoming = _rows(_home?['upcoming']).where((row) =>
      widget.selectedCategory == null || row['category'] == widget.selectedCategory).toList();
    final mine = _rows(_home?['mine']);
    final review = _rows(_home?['review']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: discovery ? 22 * scale : 12),
      LayoutBuilder(builder: (context, constraints) {
        final find = OutlinedButton.icon(onPressed: widget.onFind,
          icon: const Icon(Icons.explore_outlined), label: const Text('Find an experience', textAlign: TextAlign.center));
        final host = FilledButton.icon(onPressed: _busy || _home == null ? null : () => _host(),
          style: FilledButton.styleFrom(backgroundColor: _green),
          icon: const Icon(Icons.add_circle_outline), label: const Text('Host an experience', textAlign: TextAlign.center));
        if (discovery) {
          final heading = Text('Browse activities', style: lifeTogetherSectionStyle(context, type));
          final button = FilledButton.icon(
            key: const ValueKey('life-together-host-button'),
            onPressed: _busy || _home == null ? null : () => _host(),
            style: FilledButton.styleFrom(
              backgroundColor: _green, foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 0),
              minimumSize: Size(0, 35 * scale),
              tapTargetSize: MaterialTapTargetSize.padded,
              shape: const StadiumBorder(),
              textStyle: lifeTogetherBodyStyle(context, type).copyWith(
                fontSize: 12.8 * scale, fontWeight: FontWeight.w500),
            ),
            icon: Icon(Icons.add_circle_outline, size: 16 * scale),
            label: const Text('Host an experience', textAlign: TextAlign.center),
          );
          if (MediaQuery.textScalerOf(context).scale(1) > 1.3 || constraints.maxWidth < 250) {
            return Wrap(alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4,
              children: [heading, button]);
          }
          return Row(children: [
            Expanded(child: heading),
            const SizedBox(width: 8),
            SizedBox(width: (constraints.maxWidth * .46).clamp(0.0, 210 * scale).toDouble(), child: button),
          ]);
        }
        return constraints.maxWidth < 380
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [find, host])
          : Row(children: [Expanded(child: find), const SizedBox(width: 8), Expanded(child: host)]);
      }),
      if (widget.discovery != null) ...[
        SizedBox(height: 10 * scale), widget.discovery!, SizedBox(height: 25 * scale),
      ],
      if (_busy) const LinearProgressIndicator(),
      if (_message != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text(_message!, style: type.subtitle)),
      if (_home == null && !_busy) TextButton(onPressed: () => _run(() => _api.call('home')), child: const Text('Retry hosting')),
      Row(key: widget.upcomingKey, children: [
          Expanded(child: Text('Upcoming experiences', style: discovery
              ? lifeTogetherSectionStyle(context, type) : type.title.copyWith(color: _green))),
          if (!discovery || upcoming.isNotEmpty || widget.hasOfficial)
            IconButton(tooltip: 'Refresh experiences', onPressed: _busy ? null : () => _run(() => _api.call('home')), icon: const Icon(Icons.refresh)),
        ]),
      if (widget.official != null) widget.official!,
      if (_home != null) ...[
        if (upcoming.isEmpty && !widget.hasOfficial)
          if (discovery)
            Padding(padding: EdgeInsets.only(top: 12 * scale, bottom: 4 * scale),
              child: Center(child: Column(children: [
                IconButton(
                  key: const ValueKey('life-together-empty-sprout'),
                  tooltip: 'Refresh experiences',
                  onPressed: _busy ? null : () => _run(() => _api.call('home')),
                  icon: SizedBox(width: 32 * scale, height: 32 * scale,
                    child: const CustomPaint(painter: _ExperienceSproutPainter())),
                ),
                SizedBox(height: 4 * scale),
                Text('No experiences scheduled here yet.',
                  textAlign: TextAlign.center, style: lifeTogetherBodyStyle(context, type)),
              ])))
          else Padding(padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No experiences scheduled here yet.', style: type.subtitle)),
        for (final row in upcoming) _card(row),
        if (_home?['truncated'] == true)
          Text('Showing a limited set of upcoming experiences.', style: type.subtitle),
        if (mine.isNotEmpty) ExpansionTile(tilePadding: EdgeInsets.zero, visualDensity: VisualDensity.compact, title: Text('My hosted experiences', style: type.subtitle.copyWith(color: _green, fontWeight: FontWeight.w600)), children: [
          for (final row in mine) _card(row, management: true),
        ]),
        if (_admin && discovery) ...[
          SizedBox(height: 7 * scale),
          Center(child: TextButton(
            key: const ValueKey('life-together-manage-button'),
            onPressed: () => setState(() => _showReview = !_showReview),
            style: TextButton.styleFrom(foregroundColor: _green,
              textStyle: lifeTogetherBodyStyle(context, type).copyWith(
                fontWeight: FontWeight.w600)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(pending == 0 ? 'Manage experiences' : 'Manage experiences ($pending pending)')),
              const SizedBox(width: 4),
              Icon(_showReview ? Icons.keyboard_arrow_up : Icons.arrow_forward, size: 16 * scale),
            ]),
          )),
          if (_showReview) ...[
            if (review.isEmpty) const Center(child: Text('Nothing to review')),
            for (final row in review) _card(row, moderation: true),
          ],
        ] else if (_admin) ExpansionTile(tilePadding: EdgeInsets.zero, visualDensity: VisualDensity.compact, title: Text('Manage experiences ($pending pending)', style: type.subtitle.copyWith(color: _green, fontWeight: FontWeight.w600)), children: [
          if (review.isEmpty) const ListTile(title: Text('Nothing to review')),
          for (final row in review) _card(row, moderation: true),
        ]),
      ],
    ]);
  }
}

class _ExperienceSproutPainter extends CustomPainter {
  const _ExperienceSproutPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 36, size.height / 36);
    final stroke = Paint()
      ..color = const Color(0xFF828F7A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final left = Path()..moveTo(17, 23)..cubicTo(6, 24, 3, 16, 2, 10)
      ..cubicTo(10, 10, 17, 15, 17, 23);
    final right = Path()..moveTo(20, 20)..cubicTo(20, 8, 28, 5, 34, 4)
      ..cubicTo(33, 14, 27, 20, 20, 20);
    final stem = Path()..moveTo(17, 31)..quadraticBezierTo(18, 24, 20, 20);
    canvas.drawPath(left, stroke);
    canvas.drawPath(right, stroke);
    canvas.drawPath(stem, stroke);
    canvas.drawLine(const Offset(10, 16), const Offset(17, 23), stroke);
    canvas.drawLine(const Offset(20, 20), const Offset(27, 12), stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ExperienceSproutPainter oldDelegate) => false;
}

class _HostForm extends StatefulWidget {
  const _HostForm({this.existing, this.category, required this.admin});
  final ExperienceRow? existing;
  final String? category;
  final bool admin;
  @override
  State<_HostForm> createState() => _HostFormState();
}
class _HostFormState extends State<_HostForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: _str(widget.existing ?? {}, 'title'));
  late final _description = TextEditingController(text: _str(widget.existing ?? {}, 'description'));
  late final _location = TextEditingController(text: _str(widget.existing ?? {}, 'location'));
  late final _capacity = TextEditingController(text: (widget.existing?['capacity'] ?? 10).toString());
  late final _duration = TextEditingController(text: (widget.existing?['duration'] ?? 60).toString());
  late String category = (widget.existing?['category'] ?? widget.category ?? 'bookClub').toString();
  late String scope = (widget.existing?['scope'] ?? 'village').toString();
  late String format = (widget.existing?['format'] ?? 'virtual').toString();
  late String? community = widget.existing?['communityId'] as String?;
  late DateTime? date = widget.existing == null ? null :
    DateTime.fromMillisecondsSinceEpoch(_int(widget.existing!, 'startsAt'));
  bool agree = false;
  String? warning;
  late final Future<Set<String>> _communities = CommunityHubService().joinedCommunities(requireServer: true);
  @override
  void dispose() {
    _title.dispose(); _description.dispose(); _location.dispose(); _capacity.dispose(); _duration.dispose();
    super.dispose();
  }

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final chosen = await showDatePicker(context: context,
      initialDate: date != null && date!.isAfter(now) ? date! : now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day), lastDate: now.add(const Duration(days: 180)));
    if (chosen == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: date == null ? const TimeOfDay(hour: 18, minute: 0) : TimeOfDay.fromDateTime(date!));
    if (time != null && mounted) setState(() => date = DateTime(chosen.year, chosen.month, chosen.day, time.hour, time.minute));
  }
  void _submit() {
    if (!_form.currentState!.validate()) return;
    if (date == null || !date!.isAfter(DateTime.now().add(const Duration(minutes: 1))) || !agree ||
        (scope == 'community' && (community == null || community!.isEmpty))) {
      setState(() => warning = 'Choose a future date and time, audience, and confirm the safety guidelines.');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'title': _title.text.trim(), 'description': _description.text.trim(),
      'category': category, 'scope': scope, if (scope == 'community') 'communityId': community,
      'format': format, 'location': _location.text.trim(), 'startsAt': date!.millisecondsSinceEpoch,
      'duration': int.parse(_duration.text), 'capacity': int.parse(_capacity.text), 'free': true, 'safety': agree,
    });
  }
  String? _required(String? v) => v == null || v.trim().isEmpty ? 'Required' : null;
  String? _range(String? value, int min, int max) {
    final number = int.tryParse(value ?? '');
    return number == null || number < min || number > max ? 'Enter $min–$max' : null;
  }
  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final style = HomeCardTypography.forNativeOverview(context);
    return Scaffold(backgroundColor: _cream,
      appBar: AppBar(backgroundColor: _cream, foregroundColor: _green,
        title: Text(widget.existing == null ? 'Host an experience' : 'Edit experience', style: HomeOverviewTypography.header(context, native: true))),
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700), child:
        Form(key: _form, child: ListView(padding: const EdgeInsets.all(18), children: [
          Text(widget.admin ? 'Create an official Village experience.' : 'Share a free experience with your village. A moderator will review it before publishing.', style: style.subtitle),
          const SizedBox(height: 16),
          TextFormField(controller: _title, decoration: const InputDecoration(labelText: 'Experience name'), maxLength: 80, validator: _required),
          DropdownButtonFormField<String>(initialValue: category, isExpanded: true, decoration: const InputDecoration(labelText: 'Category'),
            items: categories.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))).toList(),
            onChanged: (v) => setState(() => category = v!)),
          if (category == 'watchParties') const Padding(padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Watch through your own authorized streaming service. Do not broadcast copyrighted films or shows.')),
          TextFormField(controller: _description, maxLength: 1000, minLines: 3, maxLines: 6,
            decoration: const InputDecoration(labelText: 'Description', helperText: 'No public contact information or links'), validator: _required),
          DropdownButtonFormField<String>(initialValue: scope, isExpanded: true, decoration: const InputDecoration(labelText: 'Who can join?'), items: const [
            DropdownMenuItem(value: 'village', child: Text('Entire Village')),
            DropdownMenuItem(value: 'community', child: Text('A community I belong to', overflow: TextOverflow.ellipsis)),
            DropdownMenuItem(value: 'circle', child: Text('My Circle')),
          ], onChanged: (v) => setState(() => scope = v!)),
          if (scope == 'community') FutureBuilder<Set<String>>(future: _communities, builder: (context, snapshot) {
            if (snapshot.hasError) return const Text('Could not load your communities. Choose another audience or try again.');
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final ids = snapshot.data!.toList()..sort();
            if (ids.isEmpty) return const Text('Join a community first, or choose another audience.');
            final names = {for (final c in villageCommunities) c.id: c.name};
            return DropdownButtonFormField<String>(initialValue: ids.contains(community) ? community : null,
              isExpanded: true, decoration: const InputDecoration(labelText: 'Community'),
              items: ids.map((id) => DropdownMenuItem(value: id, child: Text(names[id] ?? id, overflow: TextOverflow.ellipsis))).toList(),
              validator: (v) => v == null ? 'Choose a community' : null,
              onChanged: (v) => setState(() => community = v));
          }),
          DropdownButtonFormField<String>(initialValue: format, isExpanded: true, decoration: const InputDecoration(labelText: 'Format'), items: const [
            DropdownMenuItem(value: 'virtual', child: Text('Virtual')),
            DropdownMenuItem(value: 'inPerson', child: Text('In person')),
          ], onChanged: (v) => setState(() => format = v!)),
          TextFormField(controller: _location, maxLength: 300, minLines: 1, maxLines: 3,
            decoration: InputDecoration(labelText: format == 'virtual' ? 'HTTPS meeting link' : 'Public venue and address',
              helperText: 'Visible to the host, moderators and confirmed RSVPs'),
            validator: (v) {
              final required = _required(v);
              if (required != null) return required;
              final uri = Uri.tryParse(v!.trim());
              if (format == 'virtual' && (uri?.scheme != 'https' || uri?.host.isEmpty != false)) return 'Enter an HTTPS meeting link';
              return null;
            }),
          OutlinedButton.icon(onPressed: _chooseDate, icon: const Icon(Icons.event),
            label: Text(date == null ? 'Select date and time' :
              '${material.formatMediumDate(date!)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(date!))}')),
          Text('Time is displayed in each participant’s local timezone.', style: style.subtitle),
          TextFormField(controller: _duration, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Duration (minutes)'), validator: (v) => _range(v, 15, 360)),
          TextFormField(controller: _capacity, keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Participant limit (excluding host)'), validator: (v) => _range(v, 2, 50)),
          const SizedBox(height: 14),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: agree, onChanged: (v) => setState(() => agree = v ?? false),
            title: const Text('This is free and follows the safety guidelines.'),
            subtitle: const Text('No selling or solicitation. Meet in public places; never share a private home address. Respect privacy and copyright.')),
          if (warning != null) Text(warning!, style: const TextStyle(color: Colors.red)),
          FilledButton(onPressed: _submit, style: FilledButton.styleFrom(backgroundColor: _green),
            child: Text(widget.admin ? 'Publish experience' : 'Submit for approval')),
          const SizedBox(height: 24),
        ])),
      ))),
    );
  }
}
