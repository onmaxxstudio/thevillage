import 'package:flutter/material.dart';

class VillagePlusPhoto extends StatelessWidget {
  const VillagePlusPhoto({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/village_plus_cozy.webp',
    fit: compact ? BoxFit.contain : BoxFit.cover,
    alignment: Alignment.centerLeft,
    excludeFromSemantics: true,
  );
}
