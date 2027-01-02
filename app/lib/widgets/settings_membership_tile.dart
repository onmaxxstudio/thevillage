import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/settings_membership.dart';
import 'founding_village_banner.dart';

Future<void> openVillagePlusBillingPortal() async {
  final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
      .httpsCallable('createVillagePlusPortal').call();
  final data = result.data;
  final url = data is Map ? Uri.tryParse(data['url']?.toString() ?? '') : null;
  if (url == null || url.scheme != 'https' ||
      url.host != 'billing.stripe.com' ||
      !await launchUrl(url, mode: LaunchMode.externalApplication)) {
    throw StateError('Billing portal could not be opened.');
  }
}

class SettingsMembershipTile extends StatefulWidget {
  const SettingsMembershipTile({
    super.key,
    required this.onUpgrade,
    this.loadMembership = loadSettingsMembership,
    this.openBilling = openVillagePlusBillingPortal,
  });

  final VoidCallback onUpgrade;
  final Future<SettingsMembership> Function() loadMembership;
  final Future<void> Function() openBilling;

  @override
  State<SettingsMembershipTile> createState() => _SettingsMembershipTileState();
}

class _SettingsMembershipTileState extends State<SettingsMembershipTile>
    with WidgetsBindingObserver {
  static const sage = Color(0xFF355C3B);
  static const cream = Color(0xFFFFFAF1);
  static const gold = Color(0xFFA78B48);
  SettingsMembership? _membership;
  bool _loading = true;
  bool _refreshing = false;
  bool _billingLoading = false;
  Timer? _expiryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    _expiryTimer?.cancel();
    SettingsMembership? membership;
    try {
      membership = await widget.loadMembership();
    } catch (_) {
      // Never infer free membership from a network or authentication error.
    }
    if (!mounted) return;
    setState(() {
      _membership = membership;
      _loading = false;
      _refreshing = false;
    });
    // Recheck at the exact campaign end when this screen stays open.
    final end = membership?.end;
    if (end != null) {
      final remaining = end.difference(DateTime.now());
      if (remaining > Duration.zero) {
        // Browser timers have a finite maximum delay. Recheck long offers daily.
        const day = Duration(days: 1);
        _expiryTimer = Timer(remaining > day ? day : remaining, _refresh);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiryTimer?.cancel();
    super.dispose();
  }

  Future<void> _manageBilling() async {
    if (_billingLoading) return;
    setState(() => _billingLoading = true);
    try {
      await widget.openBilling();
    } on FirebaseFunctionsException catch (e) {
      if (!mounted) return;
      if (isMissingBillingAccount(e.message)) {
        // The request has completed; do not animate a spinner behind the dialog.
        setState(() => _billingLoading = false);
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: cream,
            title: const Text('No billing account'),
            content: const Text(
              'There is no Stripe billing account linked to this profile. '
              'Complimentary access does not require one. If you believe you '
              'have a paid subscription, contact Ask the Village support '
              'before subscribing again.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        _billingUnavailable();
      }
    } catch (_) {
      if (mounted) _billingUnavailable();
    } finally {
      if (mounted) setState(() => _billingLoading = false);
    }
  }

  void _billingUnavailable() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Could not open billing. Please try again.'),
    ));
  }

  String _complimentaryDetails(DateTime end) =>
      'Complimentary membership through ${foundingVillageThrough(context, end)} '
      '(Eastern time). No payment required. No automatic charges from this promotion.';

  Future<void> _showDetails(SettingsMembership membership) =>
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: cream,
          title: Text(membership.kind == SettingsMembershipKind.founder
              ? 'Lifetime Village Plus access'
              : 'Founding Village access'),
          content: Text(membership.kind == SettingsMembershipKind.founder
              ? 'Your lifetime entitlement does not require a subscription.'
              : '${_complimentaryDetails(membership.end!)} '
                'When the promotion ends, you may choose to upgrade. '
                'Existing paid subscriptions keep their current terms.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        ),
      );

  Widget _billingTile({required bool primary}) => ListTile(
    leading: const Icon(Icons.credit_card, color: sage),
    title: Text(primary ? 'Manage subscription' : 'Manage existing billing'),
    subtitle: Text(primary
        ? 'Review billing or cancel your membership.'
        : 'Only if you have previously subscribed.'),
    trailing: _billingLoading
        ? const SizedBox(
            width: 24, height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.chevron_right),
    onTap: _billingLoading ? null : _manageBilling,
  );

  @override
  Widget build(BuildContext context) {
    final membership = _membership;
    if (_loading) {
      return const ListTile(
        leading: SizedBox(width: 24, height: 24,
          child: CircularProgressIndicator(strokeWidth: 2)),
        title: Text('Checking membership…'),
      );
    }
    if (membership?.kind == SettingsMembershipKind.paid) {
      return _billingTile(primary: true);
    }
    final Widget primary;
    if (membership == null) {
      primary = ListTile(
        leading: const Icon(Icons.refresh, color: sage),
        title: const Text('Membership status unavailable'),
        subtitle: const Text('Tap to check again.'),
        onTap: _refreshing ? null : _refresh,
      );
    } else if (membership.kind == SettingsMembershipKind.complimentary ||
        membership.kind == SettingsMembershipKind.founder) {
      final founder = membership.kind == SettingsMembershipKind.founder;
      primary = ListTile(
        leading: const Icon(Icons.workspace_premium_outlined, color: gold),
        title: Text(founder ? 'Lifetime Village Plus access' : 'Founding Village access'),
        subtitle: Text(founder
            ? 'Lifetime membership. No subscription required.'
            : _complimentaryDetails(membership.end!)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _showDetails(membership),
      );
    } else {
      primary = ListTile(
        leading: const Icon(Icons.workspace_premium_outlined, color: gold),
        title: const Text('Upgrade to Village Plus'),
        subtitle: const Text('Explore membership options.'),
        trailing: const Icon(Icons.chevron_right),
        onTap: widget.onUpgrade,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        primary,
        const Divider(height: 1),
        // Claims can be inactive for past-due or former subscribers. Keep
        // the authenticated portal available even when the primary UI is free.
        _billingTile(primary: false),
      ],
    );
  }
}
