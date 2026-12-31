import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/founding_village_promotion.dart';
import 'founding_village_banner.dart';

class VillagePlusJoinButton extends StatefulWidget {
  const VillagePlusJoinButton({super.key, required this.onReturn});

  final VoidCallback onReturn;

  @override
  State<VillagePlusJoinButton> createState() => _VillagePlusJoinButtonState();
}

class _VillagePlusJoinButtonState extends State<VillagePlusJoinButton> with WidgetsBindingObserver {
  bool _startingCheckout = false;
  bool _awaitingReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingReturn) {
      _awaitingReturn = false;
      widget.onReturn();
    }
  }

  Future<void> _startCheckout() async {
    if (_startingCheckout) return;
    setState(() => _startingCheckout = true);
    try {
      if (await activeFoundingVillageEnd() != null) {
        if (mounted) widget.onReturn();
        return;
      }
      if (!mounted) return;
      final result = await FirebaseFunctions.instanceFor(region: 'us-east1')
          .httpsCallable('createVillagePlusCheckout')
          .call();
      final rawUrl = result.data is Map ? result.data['url'] : null;
      final checkoutUrl = rawUrl is String ? Uri.tryParse(rawUrl) : null;
      if (checkoutUrl == null || checkoutUrl.scheme != 'https') {
        throw StateError('The checkout link was not returned.');
      }
      _awaitingReturn = true;
      if (!await launchUrl(checkoutUrl, mode: LaunchMode.externalApplication)) {
        _awaitingReturn = false;
        throw StateError('Could not open the checkout page.');
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'Checkout could not be started.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().replaceFirst('StateError: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _startingCheckout = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FoundingVillageStatus(builder: (context, end) => FilledButton(
      onPressed: _startingCheckout ? null : end != null ? widget.onReturn : _startCheckout,
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF003B23),
        foregroundColor: const Color(0xFFFFFAF1),
      ),
      child: _startingCheckout
          ? const SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(end != null ? 'Free Village Plus' : 'Join Now'),
    ));
  }
}
