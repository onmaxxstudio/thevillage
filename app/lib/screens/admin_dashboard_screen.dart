import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../services/admin_access_service.dart';
import 'admin_moderation_screen.dart';
import 'community_hub_feature_admin_screen.dart';
import 'village_admin_screen.dart';
import 'village_census_admin_screen.dart';

typedef DashboardData = Map<String, dynamic>;
typedef DashboardLoader = Future<DashboardData> Function(DateTimeRange range);

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : {};
List<Map<String, dynamic>> _rows(Object? value) =>
    value is List ? value.map(_map).toList() : [];
num? _number(Map<String, dynamic> data, String key) =>
    data[key] is num ? data[key] as num : null;
String _count(num? n) => n == null
    ? '—'
    : n.round().toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => ',',
      );
String _percent(num? n) => n == null ? '—' : '${(n * 100).toStringAsFixed(1)}%';

String _comparison(Map<String, dynamic> data, String key, String fallback) {
  final before = _number(_map(data['previous']), key);
  final current = _number(data, key);
  if (before == null ||
      current == null ||
      before <= 0 ||
      data['partial'] == true)
    return fallback;
  final change = (current - before) / before * 100;
  return '$fallback • ${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)}% vs prior period';
}

const _forest = Color(0xff073d2c);
const _gold = Color(0xffd7b55d);
const _surface = Color(0xfff6f7f5);
const _line = Color(0xffe0e5e0);
const _ink = Color(0xff17251e);

Future<DashboardData> loadAdminDashboard(DateTimeRange range) async {
  final response = await FirebaseFunctions.instanceFor(region: 'us-east1')
      .httpsCallable('adminAnalytics')
      .call({'start': _day(range.start), 'end': _day(range.end)});
  return _map(response.data);
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    this.load = loadAdminDashboard,
    this.checkAccess,
  });
  final DashboardLoader load;
  final Future<bool> Function()? checkAccess;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late final Future<bool> _allowed;
  late DateTimeRange _range;
  Future<DashboardData>? _report;
  int _period = 30;
  int _section = 0;
  final _scaffold = GlobalKey<ScaffoldState>();
  static const _sections = [
    'Overview',
    'Acquisition',
    'Engagement',
    'Conversion',
    'Village Plus',
  ];

  @override
  void initState() {
    super.initState();
    _range = _lastDays(30);
    _allowed =
        (widget.checkAccess ?? AdminAccessService().isCurrentUserAdmin)();
  }

  DateTimeRange _lastDays(int days) {
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day);
    return DateTimeRange(
      start: DateTime(end.year, end.month, end.day - days + 1),
      end: end,
    );
  }

  void _reload() {
    final report = widget.load(_range);
    setState(() {
      _report = report;
    });
  }
  Future<void> _selectPeriod(int? days) async {
    if (days == null) return;
    if (days == 0) {
      final chosen = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: _range,
      );
      if (!mounted || chosen == null) return;
      if (chosen.duration.inDays >= 366) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a range of at most 366 days.')),
        );
        return;
      }
      _range = chosen;
    } else {
      _range = _lastDays(days);
    }
    _period = days;
    _reload();
  }

  void _navigate(Widget page) {
    if (_scaffold.currentState?.isDrawerOpen ?? false) Navigator.pop(context);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  Widget _nav() {
    Widget item(
      IconData icon,
      String label,
      VoidCallback action, {
      bool selected = false,
      bool inset = false,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.only(left: inset ? 22 : 12, right: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        tileColor: selected ? _gold : null,
        leading: Icon(
          icon,
          color: selected ? _forest : Colors.white70,
          size: 20,
        ),
        title: Text(
          label,
          style: TextStyle(
            color: selected ? _forest : Colors.white,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
        onTap: action,
      ),
    );
    return ColoredBox(
      color: _forest,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(7, 16, 0, 4),
              child: Text(
                'AskTheVillage.app',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Container(
              height: 2,
              margin: const EdgeInsets.fromLTRB(8, 4, 24, 24),
              color: _gold,
            ),
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 6),
              child: Text(
                'ANALYTICS',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  letterSpacing: 1,
                ),
              ),
            ),
            for (var i = 0; i < _sections.length; i++)
              item(
                [
                  Icons.dashboard_outlined,
                  Icons.trending_up,
                  Icons.groups_outlined,
                  Icons.track_changes,
                  Icons.workspace_premium_outlined,
                ][i],
                _sections[i],
                () {
                  if (_scaffold.currentState?.isDrawerOpen ?? false)
                    Navigator.pop(context);
                  setState(() => _section = i);
                },
                selected: _section == i,
              ),
            const Divider(color: Colors.white24, height: 30),
            const Padding(
              padding: EdgeInsets.only(left: 12, bottom: 6),
              child: Text(
                'MANAGEMENT',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  letterSpacing: 1,
                ),
              ),
            ),
            item(
              Icons.edit_note,
              'Content, events & questions',
              () => _navigate(const VillageAdminScreen()),
            ),
            item(
              Icons.dashboard_customize_outlined,
              'Community Hub',
              () => _navigate(const CommunityHubFeatureAdminScreen()),
            ),
            item(
              Icons.shield_outlined,
              'Moderation & reports',
              () => _navigate(const AdminModerationScreen()),
            ),
            item(
              Icons.poll_outlined,
              'Census & daily polls',
              () => _navigate(const VillageCensusAdminScreen()),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _allowed,
    builder: (context, access) {
      if (access.connectionState != ConnectionState.done)
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      if (access.data != true)
        return Scaffold(
          appBar: AppBar(title: const Text('Village Admin')),
          body: const Center(child: Text('Administrator access required.')),
        );
      _report ??= widget.load(_range);
      return LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1000;
          return Scaffold(
            key: _scaffold,
            backgroundColor: _surface,
            drawer: wide ? null : Drawer(child: _nav()),
            appBar: AppBar(
              backgroundColor: Colors.white,
              foregroundColor: _ink,
              title: const Text(
                'Analytics Dashboard',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              leading: wide
                  ? const BackButton()
                  : IconButton(
                      tooltip: 'Administrator navigation',
                      icon: const Icon(Icons.menu),
                      onPressed: () => _scaffold.currentState?.openDrawer(),
                    ),
              actions: [
                IconButton(
                  tooltip: 'Refresh report',
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                ),
                if (!wide)
                  IconButton(
                    tooltip: 'Return to settings',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close),
                  ),
                const SizedBox(width: 8),
              ],
            ),
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide) SizedBox(width: 235, child: _nav()),
                Expanded(
                  child: FutureBuilder<DashboardData>(
                    future: _report,
                    builder: (context, report) => ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Text(
                              _sections[_section],
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: _ink,
                              ),
                            ),
                            DropdownButton<int>(
                              value: _period,
                              onChanged: _selectPeriod,
                              items: const [
                                DropdownMenuItem(
                                  value: 1,
                                  child: Text('Today'),
                                ),
                                DropdownMenuItem(
                                  value: 7,
                                  child: Text('Last 7 days'),
                                ),
                                DropdownMenuItem(
                                  value: 30,
                                  child: Text('Last 30 days'),
                                ),
                                DropdownMenuItem(
                                  value: 90,
                                  child: Text('Last 90 days'),
                                ),
                                DropdownMenuItem(
                                  value: 365,
                                  child: Text('Last 365 days'),
                                ),
                                DropdownMenuItem(
                                  value: 0,
                                  child: Text('Custom dates'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Text(
                          '${_day(_range.start)} – ${_day(_range.end)}',
                          style: const TextStyle(color: Colors.black54),
                        ),
                        const SizedBox(height: 12),
                        if (report.connectionState != ConnectionState.done)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: LinearProgressIndicator(color: _forest),
                          )
                        else if (report.hasError)
                          _panel(
                            'Analytics unavailable',
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'The analytics service could not be reached or access was denied. No statistics are estimated.',
                                ),
                                TextButton.icon(
                                  onPressed: _reload,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        else if (report.hasData)
                          ..._content(report.data!),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  List<Widget> _content(DashboardData report) {
    final t = _map(report['traffic']),
        m = _map(report['members']),
        p = _map(report['plus']);
    final connected = t['status'] == 'connected';
    final status = switch (t['status']) {
      'connected' =>
        'Google Analytics • ${t['timezone'] ?? 'property time zone'} • reporting may be delayed',
      'not-configured' =>
        'Google Analytics reporting is not configured. Connect the GA4 property and web stream.',
      'no-data' =>
        'No measured website sessions in this date range. Tracking may not have been enabled.',
      _ =>
        'Google Analytics is unavailable. Verify property permissions and API configuration.',
    };
    Widget trafficNotice() => _panel(
      connected ? 'Traffic data source' : 'Traffic integration',
      Text(status),
    );
    Widget memberCards() => _responsive([
      _metric(
        'New member profiles',
        _count(_number(m, 'profiles')),
        Icons.person_add_alt_1,
        'Created in period • UTC',
      ),
      _metric(
        'Registered profiles',
        _count(_number(m, 'totalProfiles')),
        Icons.groups,
        'Current total • excludes deleted accounts',
      ),
      _metric(
        'Active member browsers',
        _count(_number(t, 'memberBrowsers')),
        Icons.person_outline,
        'Measured member visits • not distinct accounts',
      ),
    ], maxColumns: 3);
    Widget plusCards() => _responsive([
      _metric(
        'Active subscriptions',
        _count(_number(p, 'active')),
        Icons.workspace_premium,
        'Stripe-synced • current',
      ),
      _metric(
        'Trials',
        _count(_number(p, 'trialing')),
        Icons.hourglass_top,
        'Current • excludes complimentary promo',
      ),
      _metric(
        'Past due',
        _count(_number(p, 'pastDue')),
        Icons.warning_amber,
        'Current',
      ),
      _metric(
        'Scheduled cancellations',
        _count(_number(p, 'cancelScheduled')),
        Icons.event_busy,
        'Active/trialing • current',
      ),
      _metric(
        'Canceled memberships',
        _count(_number(p, 'canceled')),
        Icons.cancel_outlined,
        'Current stored status • not period churn',
      ),
    ], maxColumns: 3);
    Widget conversionCards() => _responsive([
      _metric(
        'Measured sign-ups',
        _count(_number(t, 'signups')),
        Icons.person_add,
        'GA4 sign_up events',
      ),
      _metric(
        'Visit-to-sign-up rate',
        _percent(_number(t, 'signupRate')),
        Icons.track_changes,
        'Sessions with sign_up key event',
      ),
      _metric(
        'New member profiles',
        _count(_number(m, 'profiles')),
        Icons.how_to_reg,
        'Firestore • UTC; not an attributed funnel',
      ),
    ], maxColumns: 3);
    Widget engagement() => _responsive([
      _metric(
        'Engaged sessions',
        _count(_number(t, 'engagedSessions')),
        Icons.bolt,
        'Google Analytics',
      ),
      _metric(
        'Avg. session duration',
        _number(t, 'averageSessionDuration') == null
            ? '—'
            : '${_number(t, 'averageSessionDuration')!.round()}s',
        Icons.timer_outlined,
        'Google Analytics',
      ),
      _metric(
        'Views / session',
        _number(t, 'screenPageViewsPerSession')?.toStringAsFixed(1) ?? '—',
        Icons.view_agenda_outlined,
        'Google Analytics',
      ),
      _metric(
        'Bounce rate',
        _percent(_number(t, 'bounceRate')),
        Icons.exit_to_app,
        'Non-engaged sessions',
      ),
    ], maxColumns: 4);
    final widgets = <Widget>[];
    void add(Widget w) {
      widgets.add(w);
      widgets.add(const SizedBox(height: 14));
    }

    if (_section != 4) add(trafficNotice());
    if (t['partial'] == true && _section != 4)
      add(
        const Text(
          'Google Analytics may suppress or group some rows. Totals can be incomplete.',
        ),
      );
    if (_section == 0 || _section == 1) {
      add(
        _responsive([
          _metric(
            'Total site visits',
            _count(_number(t, 'sessions')),
            Icons.groups,
            _comparison(t, 'sessions', 'Sessions'),
          ),
          _metric(
            'Unique visitors',
            _count(_number(t, 'totalUsers')),
            Icons.person,
            _comparison(t, 'totalUsers', 'Measured users'),
          ),
          _metric(
            'Returning visitors',
            _count(_number(t, 'returningVisitors')),
            Icons.cached,
            'Users with prior sessions',
          ),
          _metric(
            'Conversions',
            _count(_number(t, 'signups')),
            Icons.track_changes,
            'Measured sign-ups',
          ),
          _metric(
            'Conversion rate',
            _percent(_number(t, 'signupRate')),
            Icons.show_chart,
            'Sessions with sign-up',
          ),
        ], maxColumns: 5),
      );
      add(
        _responsive(
          [
            _panel(
              'Site visits & unique visitors',
              _TrendChart(rows: _rows(t['trend'])),
            ),
            _panel('Traffic sources', _channelDonut(t['channels'])),
          ],
          maxColumns: 2,
          minimumWidth: 360,
        ),
      );
      add(_panel('Top session sources', _breakdown(t['referrals'])));
    }
    if (_section == 1) {
      add(
        _responsive([
          _metric(
            'New visitors',
            _count(_number(t, 'newUsers')),
            Icons.person_add,
            'First measured visit',
          ),
          _metric(
            'Active visitors',
            _count(_number(t, 'activeUsers')),
            Icons.groups_outlined,
            'GA4 active users',
          ),
          _metric(
            'Page views',
            _count(_number(t, 'screenPageViews')),
            Icons.web,
            'Measured website page views',
          ),
        ], maxColumns: 3),
      );
    }
    if (_section == 0 || _section == 2) {
      add(engagement());
      add(memberCards());
    }
    if (_section == 3) {
      add(conversionCards());
      add(
        _panel(
          'Conversion measurement',
          const Text(
            'Sign-up attribution requires the GA4 sign_up key event. Subscription conversion, checkout completion and historical funnels require a verified billing-event integration.',
          ),
        ),
      );
    }
    if (_section == 0 || _section == 4) {
      add(
        const Text(
          'Village Plus • current membership snapshot',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
        ),
      );
      add(plusCards());
      add(
        _panel(
          'Revenue & retention',
          const Text(
            'Actual revenue, recurring revenue, refunds and period churn are not connected to this report. Complimentary Founding Village access is not paid membership.',
          ),
        ),
      );
    }
    add(
      Text(
        '— = unavailable or not instrumented. Counts are aggregate only. Membership snapshot does not change with the date filter. Updated: ${report['asOf'] ?? 'unknown'}',
        style: const TextStyle(color: Colors.black54, fontSize: 12),
      ),
    );
    return widgets;
  }
}

Widget _responsive(
  List<Widget> children, {
  int maxColumns = 3,
  double minimumWidth = 170,
}) => LayoutBuilder(
  builder: (context, c) {
    const gap = 12.0;
    final cols = math.max(
      1,
      math.min(maxColumns, ((c.maxWidth + gap) / (minimumWidth + gap)).floor()),
    );
    final width = (c.maxWidth - gap * (cols - 1)) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final child in children) SizedBox(width: width, child: child),
      ],
    );
  },
);

Widget _panel(String title, Widget child) => Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: Colors.white,
    border: Border.all(color: _line),
    borderRadius: BorderRadius.circular(12),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: _ink,
        ),
      ),
      const SizedBox(height: 12),
      child,
    ],
  ),
);
Widget _metric(String label, String value, IconData icon, String detail) =>
    _panel(
      label,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xffe4efe8),
                foregroundColor: _forest,
                child: Icon(icon, size: 21),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: _ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            detail,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
Widget _breakdown(Object? data) {
  final rows = _rows(data);
  if (rows.isEmpty)
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 30),
      child: Text('No report data available.'),
    );
  final max = rows.fold<num>(
    1,
    (a, r) => math.max(a, _number(r, 'sessions') ?? 0),
  );
  return Column(
    children: [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row['label']?.toString() ?? 'Unknown',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(_count(_number(row, 'sessions'))),
                ],
              ),
              const SizedBox(height: 5),
              LinearProgressIndicator(
                value: ((_number(row, 'sessions') ?? 0) / max)
                    .clamp(0.0, 1.0)
                    .toDouble(),
                color: _forest,
                backgroundColor: const Color(0xffe6eee8),
              ),
            ],
          ),
        ),
    ],
  );
}

String _trendDate(Object? label) {
  final value = label.toString();
  if (value.length != 8) return value;
  return '${value.substring(4, 6)}/${value.substring(6, 8)}';
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.rows});
  final List<Map<String, dynamic>> rows;
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty ||
        rows.every(
          (r) =>
              _number(r, 'sessions') == null &&
              _number(r, 'totalUsers') == null,
        ))
      return const SizedBox(
        height: 180,
        child: Center(child: Text('No traffic trend available.')),
      );
    return Column(
      children: [
        const Wrap(
          spacing: 14,
          children: [
            Text('● Site visits', style: TextStyle(color: _forest)),
            Text(
              '● Unique visitors',
              style: TextStyle(color: Color(0xffa77b14)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 185,
          width: double.infinity,
          child: CustomPaint(painter: _TrendPainter(rows)),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _trendDate(rows.first['label']),
              style: const TextStyle(fontSize: 10),
            ),
            Text(
              _trendDate(rows.last['label']),
              style: const TextStyle(fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ExpansionTile(
          title: const Text('Daily figures'),
          children: [
            for (final row in rows)
              ListTile(
                dense: true,
                title: Text(row['label'].toString()),
                trailing: Text(
                  '${_count(_number(row, 'sessions'))} visits / ${_count(_number(row, 'totalUsers'))} users',
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.rows);
  final List<Map<String, dynamic>> rows;
  @override
  void paint(Canvas canvas, Size size) {
    final max = rows.fold<num>(
      1,
      (a, r) => math.max(
        a,
        math.max(_number(r, 'sessions') ?? 0, _number(r, 'totalUsers') ?? 0),
      ),
    );
    final grid = Paint()
      ..color = _line
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (final series in [
      ('sessions', _forest),
      ('totalUsers', const Color(0xffa77b14)),
    ]) {
      final pen = Paint()
        ..color = series.$2
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final path = Path();
      var started = false;
      for (var i = 0; i < rows.length; i++) {
        final n = _number(rows[i], series.$1);
        if (n == null) {
          started = false;
          continue;
        }
        final x = rows.length == 1
            ? size.width / 2
            : size.width * i / (rows.length - 1);
        final y = size.height * (1 - n / max);
        if (!started) {
          path.moveTo(x, y);
          started = true;
        } else {
          path.lineTo(x, y);
        }
        canvas.drawCircle(Offset(x, y), 2.4, Paint()..color = series.$2);
      }
      canvas.drawPath(path, pen);
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) =>
      oldDelegate.rows != rows;
}

const _channelColors = [
  _forest,
  Color(0xff3c8b5b),
  _gold,
  Color(0xffb8d3bd),
  Color(0xffe9d9aa),
  Color(0xff8baca0),
  Color(0xff8b9691),
];
Widget _channelDonut(Object? data) {
  final list = _rows(
    data,
  ).where((row) => (_number(row, 'sessions') ?? 0) > 0).toList();
  final total = list.fold<num>(
    0,
    (sum, row) => sum + _number(row, 'sessions')!,
  );
  if (total == 0) return _breakdown(data);
  return Column(
    children: [
      SizedBox(
        width: 152,
        height: 152,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _ChannelPainter(list, total)),
            ),
            Text(
              _count(total),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < list.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              CircleAvatar(
                radius: 6,
                backgroundColor: _channelColors[i % _channelColors.length],
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  list[i]['label'].toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(_count(_number(list[i], 'sessions'))),
            ],
          ),
        ),
      const Text(
        'Sessions by reported channel',
        style: TextStyle(fontSize: 11, color: Colors.black54),
      ),
    ],
  );
}

class _ChannelPainter extends CustomPainter {
  _ChannelPainter(this.rows, this.total);
  final List<Map<String, dynamic>> rows;
  final num total;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: size.width - 25,
      height: size.height - 25,
    );
    double angle = -math.pi / 2;
    for (var i = 0; i < rows.length; i++) {
      final sweep = 2 * math.pi * _number(rows[i], 'sessions')! / total;
      canvas.drawArc(
        rect,
        angle,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 22
          ..color = _channelColors[i % _channelColors.length],
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ChannelPainter oldDelegate) =>
      oldDelegate.rows != rows || oldDelegate.total != total;
}
