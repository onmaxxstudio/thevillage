import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';

class VillagePlusJoinButton extends StatefulWidget {
  const VillagePlusJoinButton({super.key, required this.onReturn});

  final VoidCallback onReturn;

  @override
  State<VillagePlusJoinButton> createState() => _VillagePlusJoinButtonState();
}

class _VillagePlusJoinButtonState extends State<VillagePlusJoinButton> {
  bool _startingCheckout = false;

  Future<void> _startCheckout() async {
    if (_startingCheckout) return;
    setState(() => _startingCheckout = true);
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
    return FilledButton(
      onPressed: _startingCheckout ? null : _startCheckout,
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
          : const Text('Join Now'),
    );
  }
}
