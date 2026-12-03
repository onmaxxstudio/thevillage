import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';

class VillagePlusScreen extends StatefulWidget {
  const VillagePlusScreen({super.key});

  @override
  State<VillagePlusScreen> createState() => _VillagePlusScreenState();
}

class _VillagePlusScreenState extends State<VillagePlusScreen> {
  bool _startingCheckout = false;
  bool _checkingMembership = false;
  bool _membershipActive = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refreshMembership();
  }

  Future<void> _refreshMembership() async {
    if (_checkingMembership) return;
    if (mounted) {
      setState(() {
        _checkingMembership = true;
        _error = null;
      });
    }
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
          .httpsCallable('refreshVillagePlusAccess')
          .call();
      final data = result.data;
      final active = data is Map && data['active'] == true;
      if (mounted) setState(() => _membershipActive = active);
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? 'Membership status could not be checked.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Membership status could not be checked.');
    } finally {
      if (mounted) setState(() => _checkingMembership = false);
    }
  }

  Future<void> _startCheckout() async {
    if (_startingCheckout) return;
    setState(() {
      _startingCheckout = true;
      _error = null;
    });
    try {
      final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
          .httpsCallable('createVillagePlusCheckout')
          .call();
      final rawUrl = result.data is Map ? result.data['url'] : null;
      final checkoutUrl = rawUrl is String ? Uri.tryParse(rawUrl) : null;
      if (checkoutUrl == null || checkoutUrl.scheme != 'https') {
        throw StateError('The checkout link was not returned.');
      }
      if (!await launchUrl(checkoutUrl, mode: LaunchMode.externalApplication)) {
        throw StateError('Could not open the checkout page.');
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Checkout could not be started.');
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('StateError: ', ''));
    } finally {
      if (mounted) setState(() => _startingCheckout = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF073C24);
    const gold = Color(0xFFEBC35D);
    const cream = Color(0xFFFFFAF1);
    const experiences = [
      (Icons.menu_book_outlined, 'My Growth Studio', [
        'Premium guided journaling',
        'Personal growth journeys',
        'Advanced reflection and progress insights',
      ]),
      (Icons.groups_outlined, 'The Village Sessions', [
        'Monthly live group workshops',
        'Guided conversations and practical takeaways',
      ]),
      (Icons.spa_outlined, 'The Monthly Reset', [
        'Monthly personal growth themes',
        'Guided challenges',
        'Downloadable reflection workbooks',
      ]),
    ];
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(title: const Text('Village Plus'), backgroundColor: cream),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(color: green,
                  borderRadius: BorderRadius.circular(24)),
                child: Column(children: [
                  const Icon(Icons.eco_outlined, color: gold, size: 34),
                  const SizedBox(height: 12),
                  Text('Village Plus', textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'VillagePlusDisplay', fontSize: 36,
                      fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 10),
                  const Text('Grow into the life you’re creating.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 20, height: 1.4)),
                  const SizedBox(height: 14),
                  const Text('More than an app. A space to reconnect with yourself, find encouragement, and grow at your own pace.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFE6E9DF), fontSize: 15, height: 1.6)),
                ]),
              ),
              const SizedBox(height: 22),
              for (final experience in experiences)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE7DECB))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(experience.$1, color: green, size: 30),
                      const SizedBox(height: 12),
                      Text(experience.$2, style: TextStyle(fontFamily: 'VillagePlusDisplay',
                        fontSize: 24, fontWeight: FontWeight.w600, color: green)),
                      const SizedBox(height: 10),
                      for (final benefit in experience.$3)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Padding(padding: EdgeInsets.only(top: 3),
                              child: Icon(Icons.check_rounded, size: 18, color: green)),
                            const SizedBox(width: 9),
                            Expanded(child: Text(benefit,
                              style: const TextStyle(fontSize: 15, height: 1.45))),
                          ]),
                        ),
                    ]),
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                _membershipActive ? 'Village Plus access is active.' : 'Village Plus access is inactive.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _membershipActive ? green : Colors.black87,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              const Center(child: Text('\$4.99/month',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: green))),
              const SizedBox(height: 18),
              FilledButton(
                key: const ValueKey('join-village-plus'),
                onPressed: _startingCheckout || _membershipActive ? null : _startCheckout,
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: const Color(0xFFD9DCCF),
                  disabledForegroundColor: green,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18)),
                child: _startingCheckout
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Join Village Plus — \$4.99/month'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _checkingMembership ? null : _refreshMembership,
                child: _checkingMembership
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Check membership'),
              ),
              const SizedBox(height: 12),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent, height: 1.5)),
                ),
              const Text('Secure sandbox checkout. Your membership unlocks after payment confirmation.',
                textAlign: TextAlign.center,
                style: TextStyle(color: green, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}
