import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/community_hub_service.dart';
import '../services/village_community_catalog.dart';
import '../widgets/home_typography.dart';

const _green = Color(0xFF073E29);
TextStyle lifeSectionTitle(BuildContext context) =>
    HomeCardTypography.forNativeOverview(context).title.copyWith(color: _green, height: 1.15);
const _cream = Color(0xFFFFFAF1);
const _line = Color(0xFFE3D8C9);
const categories = <String, String>{
  'bookClub': 'Book Club', 'watchParties': 'Watch Parties', 'meetups': 'Meetups',
  'activities': 'Shared Activities', 'gatherings': 'Village Gatherings',
};
typedef ExperienceRow = Map<String, dynamic>;

// Search only data already visible to the current member.
bool matchesExperienceSearch(String query, Iterable<String> fields) {
  final haystack = fields.join(' ').toLowerCase();
  return query.trim().toLowerCase().split(RegExp(r'\s+'))
      .every(haystack.contains);
}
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
    // A write-only, field-validated rule handles edits until the updated callable can be deployed.
    if (action == 'edit') {
      await FirebaseFirestore.instance.collection('life_experiences').doc(fields['id'] as String).update({
        for (final key in ['title', 'description', 'category', 'format', 'location', 'duration', 'capacity']) key: fields[key],
        'startsAt': Timestamp.fromMillisecondsSinceEpoch(fields['startsAt'] as int),
        'status': fields['editStatus'], 'reviewNote': '', 'updatedAt': FieldValue.serverTimestamp(),
        if (fields['startsAt'] != fields['originalStartsAt']) 'reminderSentAt': null,
      });
      return call('home');
    }
    final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
        .httpsCallable('lifeExperience', options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
        .call(<String, dynamic>{'action': action, ...fields});
    return Map<String, dynamic>.from(result.data as Map);
  }
}

String _error(Object error) {
  if (error is FirebaseException && error.plugin == 'cloud_firestore' && error.code == 'permission-denied') {
    return 'Your edit could not be saved. Check your verified email, experience status, time and participant limit.';
  }
  if (error is FirebaseFunctionsException &&
      !['unavailable', 'not-found', 'internal', 'deadline-exceeded'].contains(error.code)) {
    return error.message ?? 'Could not complete this action.';
  }
  return 'Community hosting is unavailable right now. Please try again later.';
}

class LifeExperienceHosting extends StatefulWidget {
  const LifeExperienceHosting({super.key, this.selectedCategory, this.gateway, this.onFind, this.searchController, this.onSearchChanged, this.official, this.hasOfficial = false, this.discovery, this.upcomingKey, this.more, this.officialReady = true, this.eventsOnly = false, this.refreshToken = 0, this.officialBuilder});
  final String? selectedCategory;
  final LifeExperienceGateway? gateway;
  final VoidCallback? onFind;
  final TextEditingController? searchController;
  final ValueChanged<String>? onSearchChanged;
  final Widget? official;
  final bool hasOfficial;
  final bool eventsOnly;
  final int refreshToken;
  final Widget Function(bool isAdmin)? officialBuilder;
  // The discovery layout is supplied by the Life Together overview.
  // Standalone callers retain their existing controls and layout.
  final Widget? discovery;
  final Widget? more;
  final bool officialReady;
  final Key? upcomingKey;
  @override
  State<LifeExperienceHosting> createState() => _LifeExperienceHostingState();
}

class _LifeExperienceHostingState extends State<LifeExperienceHosting> {
  // All surfaces read the same callable. A successful local mutation refreshes
  // any other mounted surface, including the retained Community Hub tab.
  static final _changes = ValueNotifier<int>(0);
  late final LifeExperienceGateway _api = widget.gateway ?? FirebaseLifeExperienceGateway();
  final _searchFocus = FocusNode();
  ExperienceRow? _home;
  bool _busy = false;
  bool _showManagement = false;
  String? _message;
  bool get _signedIn => widget.gateway != null ||
      (Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null);
  bool get _admin => _home?['admin'] == true;
  @override
  void initState() {
    super.initState();
    _changes.addListener(_refreshFromOtherSurface);
    if (_signedIn) _run(() => _api.call('home'));
  }

  void _refreshFromOtherSurface() {
    if (mounted && _signedIn && !_busy) _run(() => _api.call('home'));
  }

  @override
  void didUpdateWidget(covariant LifeExperienceHosting oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _refreshFromOtherSurface();
  }

  @override
  void dispose() {
    _changes.removeListener(_refreshFromOtherSurface);
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _run(Future<ExperienceRow> Function() task, [String? success, bool changed = false]) async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    try {
      final data = await task();
      if (mounted) setState(() { _home = data; _message = success; });
      if (changed) _changes.value++;
    } on Object catch (error) {
      if (mounted) setState(() { _message = _error(error); });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _host([ExperienceRow? existing]) async {
    if (_home == null || _busy) return;
    final existingId = existing?['id'];
    if (existing != null && _admin && _str(existing, 'location').isEmpty) {
      for (final row in _rows(_home?['review'])) {
        if (row['id'] == existingId) { existing = row; break; }
      }
    }
    final editingRow = existing;
    final values = await Navigator.of(context).push<ExperienceRow>(MaterialPageRoute(
      builder: (_) => _HostForm(existing: editingRow, category: widget.selectedCategory, admin: _admin),
    ));
    if (!mounted || values == null) return;
    await _run(() => _api.call(existing == null ? 'create' : 'edit', {
      ...values, if (existingId != null) 'id': existingId,
      if (editingRow != null) 'originalStartsAt': _int(editingRow, 'startsAt'),
      if (editingRow != null) 'editStatus': _admin ? editingRow['status'] : 'pending',
    }), _admin ? 'Experience saved.' : existing == null ? 'Submitted for administrator approval.' : 'Changes submitted for administrator approval. Existing RSVPs are retained.', true);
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
      _run(() => _api.call(action, {'id': row['id'], ...fields}), success, true);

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
          if ((mine || _admin) && ['pending','published'].contains(row['status']) && !started)
            OutlinedButton.icon(key: ValueKey('edit-experience-${row['id']}'), onPressed: _busy ? null : () => _host(row), icon: const Icon(Icons.edit_outlined, size: 17), label: const Text('Edit experience')),
          if (management && mine && ['pending','published'].contains(row['status']) && !started) ...[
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
      if (widget.officialBuilder != null) widget.officialBuilder!(false)
      else if (widget.official != null) widget.official!,
      if (widget.more != null) widget.more!,
    ]);
    final type = HomeCardTypography.forNativeOverview(context);
    final query = widget.searchController?.text ?? '';
    final upcoming = _rows(_home?['upcoming']).where((row) =>
      (widget.selectedCategory == null || row['category'] == widget.selectedCategory) &&
      matchesExperienceSearch(query, [
        _str(row, 'title'), _str(row, 'description'),
        categories[_str(row, 'category')] ?? '',
        if (row['category'] == 'bookClub') 'Book Clubs',
        row['format'] == 'virtual' ? 'Virtual online' : 'In person in-person',
        _date(context, row),
        if (row['format'] == 'inPerson' && (row['mine'] == true || row['joined'] == true))
          _str(row, 'location'),
      ])).toList();
    final mine = _rows(_home?['mine']);
    final review = _rows(_home?['review']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: widget.discovery != null ? 9 : 12),
      if (!widget.eventsOnly) LayoutBuilder(builder: (context, constraints) {
        if (widget.discovery != null) {
          final textStyle = type.subtitle.copyWith(fontWeight: FontWeight.w600);
          final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(11));
          final findButton = FilledButton.icon(
            onPressed: widget.onFind,
            style: FilledButton.styleFrom(
              backgroundColor: _green, foregroundColor: Colors.white,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              textStyle: textStyle, shape: shape),
            icon: Opacity(opacity: widget.searchController == null ? 1 : 0,
              child: const Icon(Icons.explore_outlined, size: 19)),
            label: Opacity(opacity: widget.searchController == null ? 1 : 0,
              child: const Text('Find an experience', textAlign: TextAlign.center)));
          final find = widget.searchController == null ? findButton : Stack(
            key: const ValueKey('life-experience-search-slot'),
            fit: StackFit.passthrough,
            alignment: Alignment.center,
            children: [
              // Let the previous button's layout determine the slot, including
              // its responsive minimum size, wrapping and tap-target padding.
              ExcludeFocus(child: IgnorePointer(child: ExcludeSemantics(child: findButton))),
              Positioned.fill(
                child: Material(
                    type: MaterialType.transparency,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(children: [
                        GestureDetector(
                          onTap: _searchFocus.requestFocus,
                          child: const Icon(Icons.search, size: 19, color: Colors.white)),
                        const SizedBox(width: 5),
                        Expanded(child: LayoutBuilder(builder: (context, fieldConstraints) {
                          final painter = TextPainter(
                            text: TextSpan(text: 'Find an experience', style: textStyle),
                            textDirection: Directionality.of(context),
                            textScaler: MediaQuery.textScalerOf(context),
                            maxLines: 1,
                          )..layout();
                          final hint = painter.width <= fieldConstraints.maxWidth
                              ? 'Find an experience' : 'Search';
                          painter.dispose();
                          return Semantics(label: 'Find an experience',
                            child: TextField(
                            key: const ValueKey('life-experience-search'),
                            controller: widget.searchController,
                            focusNode: _searchFocus,
                            onChanged: widget.onSearchChanged,
                            onSubmitted: (_) => widget.onFind?.call(),
                            textInputAction: TextInputAction.search,
                            style: textStyle.copyWith(color: Colors.white),
                            cursorColor: Colors.white,
                            decoration: InputDecoration(
                              hintText: hint,
                              hintStyle: textStyle.copyWith(color: Colors.white),
                              isCollapsed: true,
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          );
                        })),
                        if (query.isNotEmpty)
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              widget.searchController!.clear();
                              widget.onSearchChanged?.call('');
                            },
                            child: const SizedBox(width: 24, height: 36,
                              child: Tooltip(message: 'Clear search',
                                child: Icon(Icons.close, size: 17, color: Colors.white))),
                          ),
                      ]),
                    ),
                  ),
              ),
            ],
          );
          final host = OutlinedButton.icon(
            onPressed: _busy || _home == null ? null : () => _host(),
            style: OutlinedButton.styleFrom(
              foregroundColor: _green, disabledForegroundColor: _green.withValues(alpha: .55),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              textStyle: textStyle, shape: shape,
              side: const BorderSide(color: _green)),
            icon: const Icon(Icons.add_circle_outline, size: 19),
            label: const Text('Host an experience', textAlign: TextAlign.center));
          if (constraints.maxWidth < 290 || MediaQuery.textScalerOf(context).scale(1) > 1.35) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              find, const SizedBox(height: 6), host,
            ]);
          }
          return Row(children: [
            Expanded(child: find), const SizedBox(width: 8), Expanded(child: host),
          ]);
        }
        final find = OutlinedButton.icon(onPressed: widget.onFind,
          icon: const Icon(Icons.explore_outlined), label: const Text('Find an experience', textAlign: TextAlign.center));
        final host = FilledButton.icon(onPressed: _busy || _home == null ? null : () => _host(),
          style: FilledButton.styleFrom(backgroundColor: _green),
          icon: const Icon(Icons.add_circle_outline), label: const Text('Host an experience', textAlign: TextAlign.center));
        return constraints.maxWidth < 380
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [find, host])
          : Row(children: [Expanded(child: find), const SizedBox(width: 8), Expanded(child: host)]);
      }),
      if (widget.discovery != null) ...[
        const SizedBox(height: 8), widget.discovery!, const SizedBox(height: 3),
      ],
      if (_busy) const LinearProgressIndicator(),
      if (_message != null) Padding(padding: const EdgeInsets.only(top: 8),
        child: Text(_message!, style: type.subtitle)),
      if (_home == null && !_busy) TextButton(onPressed: () => _run(() => _api.call('home')), child: const Text('Retry hosting')),
      if (widget.discovery != null)
        Padding(key: widget.upcomingKey, padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            const Icon(Icons.calendar_month_outlined, color: Color(0xFF967316), size: 22),
            const SizedBox(width: 6),
            Expanded(child: Text('Happening in the Village', style: lifeSectionTitle(context))),
          ]))
      else
        Row(key: widget.upcomingKey, children: [
          Expanded(child: Text(widget.eventsOnly ? 'Happening in the Village' : 'Upcoming experiences', style: type.title.copyWith(color: _green))),
          IconButton(tooltip: 'Refresh experiences', onPressed: _busy ? null : () => _run(() => _api.call('home')), icon: const Icon(Icons.refresh)),
        ]),
      if (widget.officialBuilder != null) widget.officialBuilder!(_admin)
      else if (widget.official != null) widget.official!,
      if (_home != null) ...[
        if (upcoming.isEmpty && !widget.hasOfficial && widget.officialReady && !_busy)
          if (query.trim().isNotEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('No experiences match your search.', style: type.subtitle))
          else if (widget.discovery != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFECE9D5),
                borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                SizedBox(width: 68, child: Stack(alignment: Alignment.center, children: [
                  const Icon(Icons.calendar_today_rounded, color: _green, size: 42),
                  const Positioned(bottom: 6, child: Icon(Icons.favorite, color: Color(0xFF967316), size: 17)),
                ])),
                Container(width: 1, height: 55, color: const Color(0xFFB8B89C)),
                const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Good things start with someone.', style: type.title.copyWith(color: _green, height: 1.12)),
                  const SizedBox(height: 3),
                  Text('No upcoming experiences yet. Be the person who brings the Village together.',
                    style: type.subtitle.copyWith(height: 1.32)),
                  const SizedBox(height: 4),
                  FilledButton(
                    onPressed: _busy ? null : () => _host(),
                    style: FilledButton.styleFrom(backgroundColor: _green,
                      foregroundColor: Colors.white, minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: type.subtitle.copyWith(fontWeight: FontWeight.w600)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text('Start something')), SizedBox(width: 5),
                      Icon(Icons.arrow_forward, size: 15),
                    ])),
                ])),
              ]))
          else
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text('No experiences scheduled here yet.', style: type.subtitle)),
        for (final row in upcoming) _card(row),
        if (_home?['truncated'] == true)
          Text('Showing a limited set of upcoming experiences.', style: type.subtitle),
        if (widget.more != null) ...[
          const SizedBox(height: 5), widget.more!,
        ],
        if (widget.discovery != null)
          Center(child: TextButton(
            onPressed: () => setState(() => _showManagement = !_showManagement),
            style: TextButton.styleFrom(foregroundColor: _green,
              textStyle: type.subtitle.copyWith(fontWeight: FontWeight.w600)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(_showManagement ? 'Hide management' : 'Manage experiences')),
              const SizedBox(width: 4),
              Icon(_showManagement ? Icons.keyboard_arrow_up : Icons.arrow_forward, size: 15),
            ]))),
        if (widget.discovery != null && _showManagement)
          Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: _busy ? null : () => _run(() => _api.call('home')),
            icon: const Icon(Icons.refresh), label: const Text('Refresh experiences'))),
        if (widget.discovery != null && _showManagement && mine.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('You have no hosted experiences yet.')),
        if ((widget.discovery == null || _showManagement) && mine.isNotEmpty) ExpansionTile(tilePadding: EdgeInsets.zero, visualDensity: VisualDensity.compact, title: Text('My hosted experiences', style: type.subtitle.copyWith(color: _green, fontWeight: FontWeight.w600)), children: [
          for (final row in mine) _card(row, management: true),
        ]),
        if (_admin && (widget.discovery == null || _showManagement)) ExpansionTile(tilePadding: EdgeInsets.zero, visualDensity: VisualDensity.compact, title: Text('Manage experiences (${review.where((r) => r['status'] == 'pending').length} pending)', style: type.subtitle.copyWith(color: _green, fontWeight: FontWeight.w600)), children: [
          if (review.isEmpty) const ListTile(title: Text('Nothing to review')),
          for (final row in review) _card(row, moderation: true),
        ]),
      ] else if (widget.more != null) ...[
        const SizedBox(height: 8), widget.more!,
      ],
    ]);
  }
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
  bool get _audienceLocked => widget.existing != null;
  int get _minimumCapacity => (_int(widget.existing ?? {}, 'count')).clamp(2, 50).toInt();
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
          Text(widget.existing != null
              ? (widget.admin ? 'Update this experience. Existing RSVPs will be retained.' : 'Edit your experience. Changes will be reviewed before publishing again; existing RSVPs will be retained.')
              : widget.admin ? 'Create an official Village experience.' : 'Share a free experience with your village. A moderator will review it before publishing.', style: style.subtitle),
          if (widget.existing != null && _int(widget.existing!, 'count') > 0)
            const Padding(padding: EdgeInsets.only(top: 10), child: Text('Please inform confirmed participants directly if the time or location changes. RSVPs will be retained.')),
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
          ], onChanged: _audienceLocked ? null : (v) => setState(() => scope = v!)),
          if (_audienceLocked) const Text('The audience is locked for this edit to protect existing access.'),
          if (scope == 'community' && _audienceLocked)
            Text('Community: ${community ?? ''}'),
          if (scope == 'community' && !_audienceLocked) FutureBuilder<Set<String>>(future: _communities, builder: (context, snapshot) {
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
            decoration: const InputDecoration(labelText: 'Participant limit (excluding host)'), validator: (v) => _range(v, _minimumCapacity, 50)),
          const SizedBox(height: 14),
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: agree, onChanged: (v) => setState(() => agree = v ?? false),
            title: const Text('This is free and follows the safety guidelines.'),
            subtitle: const Text('No selling or solicitation. Meet in public places; never share a private home address. Respect privacy and copyright.')),
          if (warning != null) Text(warning!, style: const TextStyle(color: Colors.red)),
          FilledButton(onPressed: _submit, style: FilledButton.styleFrom(backgroundColor: _green),
            child: Text(widget.existing != null ? (widget.admin ? 'Save changes' : 'Submit changes for approval') : widget.admin ? 'Publish experience' : 'Submit for approval')),
          const SizedBox(height: 24),
        ])),
      ))),
    );
  }
}
