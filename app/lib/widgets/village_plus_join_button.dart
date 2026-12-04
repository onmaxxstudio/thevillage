import 'package:flutter/material.dart';

import '../screens/village_plus_screen.dart';

class VillagePlusJoinButton extends StatelessWidget {
  const VillagePlusJoinButton({super.key, required this.onReturn});

  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const VillagePlusScreen()),
        );
        if (context.mounted) onReturn();
      },
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF003B23),
        foregroundColor: const Color(0xFFFFFAF1),
      ),
      child: const Text('Join Now'),
    );
  }
}
