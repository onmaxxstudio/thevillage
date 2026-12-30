import 'package:flutter/material.dart';
import 'life_experience_icon.dart';

/// The original Home banner, now with two equally prominent destinations.
class VillageAwaitsBanner extends StatelessWidget {
  const VillageAwaitsBanner({
    super.key,
    required this.onAsk,
    required this.onLifeTogether,
    required this.onBookClub,
    required this.onWatchParties,
    required this.onMeetups,
    required this.onJourneyPartners,
  });

  final VoidCallback onAsk, onLifeTogether, onBookClub, onWatchParties,
      onMeetups, onJourneyPartners;

  static const green = Color(0xFF073C24);
  static const cream = Color(0xFFFFFAF1);
  static const gold = Color(0xFFE4C48A);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final narrow = constraints.maxWidth < 440;
      // Home uses a 768px fitted canvas on phones. Keep its former 184px
      // banner footprint; native narrow or enlarged text layouts may grow.
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.35;
      final height = narrow || largeText ? null : 184.0;
      return Container(
        key: const ValueKey('village-awaits-banner'),
        height: height,
        padding: EdgeInsets.fromLTRB(narrow ? 12 : 22, 8, narrow ? 12 : 22, 8),
        decoration: BoxDecoration(
          color: green,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(color: Color(0x1F172019), blurRadius: 14, offset: Offset(0, 7)),
          ],
        ),
        child: Stack(
          children: [
            Positioned(
              left: -22, bottom: -22,
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: .35,
                  child: Image.asset('assets/images/welcome_branch.png',
                    width: 148, color: gold, colorBlendMode: BlendMode.srcIn,
                    errorBuilder: (_, _, _) => const SizedBox.shrink()),
                ),
              ),
            ),
            if (height != null)
              Column(
                mainAxisSize: MainAxisSize.max,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(height: 54, child: Column(children: [
                    Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: _heading(false))),
                    const SizedBox(height: 2),
                    SizedBox(height: 20, child: FittedBox(fit: BoxFit.scaleDown, child: _tagline())),
                  ])),
                  SizedBox(height: 64, child: _destinations(context, false)),
                  SizedBox(height: 32, child: Row(children: [
                    Expanded(child: _shortcut('Book Club', Icons.menu_book_outlined, onBookClub, fitted: true)),
                    _separator(),
                    Expanded(child: _shortcut('Watch Parties', Icons.movie_outlined, onWatchParties, fitted: true)),
                    _separator(),
                    Expanded(child: _shortcut('Meetups', Icons.coffee_outlined, onMeetups, fitted: true)),
                    _separator(),
                    Expanded(child: _shortcut('Journey Partners', Icons.groups_outlined, onJourneyPartners, fitted: true)),
                  ])),
                  _goldLine(),
                ],
              )
            else
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _heading(true),
                  const SizedBox(height: 3),
                  _tagline(),
                  const SizedBox(height: 8),
                  _destinations(context, true),
                  const SizedBox(height: 5),
                  Row(children: [
                    Expanded(child: _shortcut('Book Club', Icons.menu_book_outlined, onBookClub)),
                    Expanded(child: _shortcut('Watch Parties', Icons.movie_outlined, onWatchParties)),
                  ]),
                  Row(children: [
                    Expanded(child: _shortcut('Meetups', Icons.coffee_outlined, onMeetups)),
                    Expanded(child: _shortcut('Journey Partners', Icons.groups_outlined, onJourneyPartners)),
                  ]),
                  const SizedBox(height: 4),
                  _goldLine(),
                ],
              ),
          ],
        ),
      );
    });
  }

  Widget _heading(bool narrow) => Text('Your Village Awaits',
    textAlign: TextAlign.center,
    style: TextStyle(fontFamily: 'VillagePlusDisplay', color: cream,
        fontSize: narrow ? 25 : 29, fontWeight: FontWeight.w700, height: 1.04));
  Widget _tagline() => const Text('Real People. Real Support. Real Connections.',
    textAlign: TextAlign.center,
    style: TextStyle(color: cream, fontSize: 13, height: 1.15));
  Widget _goldLine() => Container(height: 2, decoration: BoxDecoration(
    color: gold, borderRadius: BorderRadius.circular(2)));
  Widget _destinations(BuildContext context, bool narrow) => Row(children: [
    Expanded(child: _destination(context, 'Ask the Village', 'Ask. Share. Get support.',
      Icons.forum_outlined, onAsk, narrow)),
    Container(width: 1, height: 48, color: gold.withValues(alpha: .65),
      margin: const EdgeInsets.symmetric(horizontal: 10)),
    Expanded(child: _destination(context, 'Life Together', 'Read. Watch. Connect.',
      Icons.diversity_1_outlined, onLifeTogether, narrow)),
  ]);

  Widget _separator() => Container(width: 1, height: 16,
    color: gold.withValues(alpha: .7));

  Widget _destination(BuildContext context, String title, String subtitle,
      IconData icon, VoidCallback onTap, bool narrow) {
    return Material(
      color: cream,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('village-awaits-$title'),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 59),
          padding: EdgeInsets.symmetric(horizontal: narrow ? 8 : 14, vertical: 7),
          child: narrow
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, color: green, size: 24),
                  const SizedBox(height: 3),
                  Text(title, textAlign: TextAlign.center,
                    style: const TextStyle(color: green, fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(subtitle, textAlign: TextAlign.center,
                    style: const TextStyle(color: green, fontSize: 11)),
                ])
              : Row(children: [
                  Icon(icon, color: green, size: 34),
                  const SizedBox(width: 10),
                  Expanded(child: FittedBox(
                    fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, maxLines: 1,
                          style: const TextStyle(color: green, fontWeight: FontWeight.w800,
                            fontSize: 20, height: 1.1)),
                        Text(subtitle, maxLines: 1,
                          style: const TextStyle(color: green, fontSize: 13, height: 1.2)),
                      ],
                    ),
                  )),
                  const Icon(Icons.arrow_forward_rounded, color: green, size: 22),
                ]),
        ),
      ),
    );
  }

  Widget _shortcut(String title, IconData icon, VoidCallback onTap, {bool fitted = false}) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
        child: fitted
          ? Center(child: FittedBox(fit: BoxFit.scaleDown,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                LifeExperienceIcon(icon: icon, size: 21, color: cream),
                const SizedBox(width: 5),
                Text(title, maxLines: 1, style: const TextStyle(
                  color: cream, fontSize: 12, fontWeight: FontWeight.w600)),
              ])))
          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              LifeExperienceIcon(icon: icon, size: 21, color: cream),
              const SizedBox(width: 5),
              Flexible(child: Text(title, textAlign: TextAlign.center,
                style: const TextStyle(color: cream, fontSize: 12, fontWeight: FontWeight.w600))),
            ]),
      ),
    ),
  );
}
