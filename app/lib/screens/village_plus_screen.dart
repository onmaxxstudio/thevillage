import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/village_plus_access.dart';

class VillagePlusScreen extends StatefulWidget {
  const VillagePlusScreen({super.key});

  @override
  State<VillagePlusScreen> createState() => _VillagePlusScreenState();
}

class _VillagePlusScreenState extends State<VillagePlusScreen> {
  bool _startingCheckout = false;
  String? _error;
  late final String? _checkoutResult;
  Future<bool>? _membership;

  @override
  void initState() {
    super.initState();
    _checkoutResult = Uri.base.queryParameters['villagePlusCheckout'];
    if (_checkoutResult == 'success') {
      _membership = currentUserHasVillagePlusAccess();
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
      if (checkoutUrl == null || checkoutUrl.scheme != 'https' || checkoutUrl.host != 'checkout.stripe.com') {
        throw StateError('The checkout link was not returned.');
      }
      if (!await launchUrl(
        checkoutUrl,
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      )) {
        throw StateError('Could not open the checkout page.');
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() => _error = switch (error.code) {
          'already-exists' => 'Your Village Plus membership is already active.',
          'unauthenticated' => 'Sign in before subscribing to Village Plus.',
          _ => 'Checkout is temporarily unavailable. Please try again shortly.',
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open checkout. Please try again.');
      }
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
              const Center(child: Text('\$4.99/month',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: green))),
              const SizedBox(height: 18),
              if (_membership != null)
                FutureBuilder<bool>(
                  future: _membership,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.data == true) {
                      return const Text('Your Village Plus membership is active.',
                        textAlign: TextAlign.center);
                    }
                    return Column(children: [
                      const Text('We’re waiting for payment confirmation. Your access will update when Stripe confirms your subscription.',
                        textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () => setState(() => _membership = currentUserHasVillagePlusAccess()),
                        child: const Text('Refresh membership'),
                      ),
                    ]);
                  },
                )
              else FilledButton(
                key: const ValueKey('join-village-plus'),
                onPressed: _startingCheckout ? null : _startCheckout,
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
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent, height: 1.5)),
                ),
              if (_checkoutResult == 'cancelled')
                const Text('Checkout canceled. You can try again whenever you’re ready.',
                  textAlign: TextAlign.center),
              const Text('Secure checkout with Stripe. Your membership unlocks after payment confirmation.',
                textAlign: TextAlign.center,
                style: TextStyle(color: green, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}
