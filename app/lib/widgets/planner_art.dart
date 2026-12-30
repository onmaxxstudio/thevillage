import 'package:flutter/material.dart';

/// The approved monthly-reset mockup's exact pastel family.
class PlannerPalette {
  static const cream = Color(0xFFFCF7EE);
  static const forest = Color(0xFF16481B);
  static const oliveLine = Color(0xFFAAB59A);
  static const tab = Color(0xFFF8EEE0);
  static const intention = Color(0xFFE2E5D1);
  static const peach = Color(0xFFFCECDB);
  static const sage = Color(0xFFECEBDA);
  static const lavender = Color(0xFFF1E7EC);
  static const blue = Color(0xFFE2E9E8);
  static const review = Color(0xFFFAF0DE);
}

enum PlannerIllustration {
  groceries, calendar, circle, reflection, review, sprig, tea, botanical,
}

/// Draw one cell of the small, transparent watercolor artwork sheet.
/// The shared image is decoded once and reused by every illustration.
class PlannerArt extends StatelessWidget {
  const PlannerArt(this.illustration, {super.key, this.size = 58});
  final PlannerIllustration illustration;
  final double size;
  static const asset = 'assets/images/planner-watercolor.webp';

  @override
  Widget build(BuildContext context) {
    final index = illustration.index;
    final sheetSize = size * 3;
    return SizedBox(width: size, height: size,
      child: ClipRect(child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: sheetSize, maxWidth: sheetSize,
        minHeight: sheetSize, maxHeight: sheetSize,
        child: Transform.translate(
          offset: Offset(-(index % 3) * size, -(index ~/ 3) * size),
          child: Image.asset(asset, width: sheetSize, height: sheetSize,
            fit: BoxFit.fill, excludeFromSemantics: true,
            filterQuality: FilterQuality.medium),
        ),
      )),
    );
  }
}

class PlannerShortcutCard extends StatelessWidget {
  const PlannerShortcutCard({super.key, required this.illustration,
    required this.title, required this.tint, required this.onTap, this.detail = ''});
  final PlannerIllustration illustration;
  final String title, detail;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: tint, borderRadius: BorderRadius.circular(16),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(16),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        child: LayoutBuilder(builder: (context, constraints) {
          final compact = constraints.maxWidth < 170;
          return ConstrainedBox(constraints: BoxConstraints(minHeight: compact ? 55 : 62),
            child: Row(children: [
            PlannerArt(illustration, size: compact ? 43 : 62),
            const SizedBox(width: 7),
            Expanded(child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontFamily: 'VillagePlusDisplay',
                  fontSize: compact ? 15 : 17, color: const Color(0xFF172019),
                  fontWeight: FontWeight.w700, height: 1.12)),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(detail, style: const TextStyle(fontSize: 12,
                    color: Color(0xFF4F594B))),
                ],
              ])),
            const SizedBox(width: 3),
            const Icon(Icons.chevron_right, color: PlannerPalette.forest, size: 22),
          ]));
        }),
      ),
    ),
  );
}
