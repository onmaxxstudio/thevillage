import 'package:ask_the_village/services/founding_village_promotion.dart';
import 'package:ask_the_village/services/daily_village_question_service.dart';
import 'package:ask_the_village/widgets/founding_village_banner.dart';
import 'package:ask_the_village/widgets/home_overview_layout.dart';
import 'package:ask_the_village/widgets/home_typography.dart';
import 'package:ask_the_village/widgets/village_home_rotator.dart';
import 'package:ask_the_village/widgets/village_plus_banner.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime? ends(
    DateTime now, {
    bool registered = true,
    Map<String, dynamic>? config,
  }) => foundingVillageEnd(
    now: now,
    registered: registered,
    configuration: config,
  );
  test('default dates honor Eastern time including DST', () {
    expect(ends(DateTime.utc(2026, 12, 31, 4, 59, 59)), isNull);
    expect(ends(DateTime.utc(2026, 12, 31, 5)), foundingVillageDefaultEnd);
    expect(
      ends(DateTime.utc(2027, 4, 1, 3, 59, 59)),
      foundingVillageDefaultEnd,
    );
    expect(ends(DateTime.utc(2027, 4, 1, 4)), isNull);
    expect(ends(DateTime.utc(2027, 2, 1), registered: false), isNull);
  });
  test(
    'server override controls expiration and invalid config fails closed',
    () {
      final customEnd = DateTime.utc(2027, 5, 1, 4);
      final config = {'endsAt': Timestamp.fromDate(customEnd)};
      expect(ends(DateTime.utc(2027, 4, 15), config: config), customEnd);
      expect(ends(customEnd, config: config), isNull);
      expect(
        ends(DateTime.utc(2027, 2, 1), config: {'endsAt': 'invalid'}),
        isNull,
      );
    },
  );
  testWidgets('banner fits narrow phone and contains no payment CTA', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FoundingVillageBanner(end: foundingVillageDefaultEnd),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.text('Free access to Village Plus for 3 months'),
      findsOneWidget,
    );
    expect(find.textContaining('No credit card'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    final standalonePhoto = tester.widget<Image>(find.byType(Image));
    expect(
      (standalonePhoto.image as AssetImage).assetName,
      'assets/images/village_plus_calm_retreat.webp',
    );
  });

  for (final width in [320.0, 390.0, 1100.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'complimentary carousel remains compact and rotates at $width / $scale',
        (tester) async {
          tester.view.physicalSize = Size(width, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: VillageHomeRotator(
                    isPlusMember: width == 1100 || scale == 2,
                    promotionalEnd: foundingVillageDefaultEnd,
                    questionStream: Stream.value([
                      VillageQuestionSummary(
                        id: 'legacy-id',
                        question: 'What helps you grow?',
                        publishAt: DateTime.utc(2026, 12, 30, 5),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final slide = find.byKey(
            const ValueKey('village-plus-carousel-slide'),
            skipOffstage: false,
          );
          expect(tester.widget<Opacity>(slide).opacity, 0);
          final initial = tester.getSize(find.byType(VillageHomeRotator));
          expect(find.text('The Village Question'), findsOneWidget);
          expect(find.text('What helps you grow?'), findsOneWidget);
          final questionTitle = tester.widget<Text>(find.text('The Village Question')).style!;
          final questionBody = tester.widget<Text>(find.text('What helps you grow?')).style!;
          final questionAction = tester.widget<Text>(find.text('Share Your Perspective')).style!;
          expect(questionTitle.fontSize, width >= 600 && width < 800 ? 24 : HomeCardTypography.titleSize);
          expect(questionTitle.fontWeight, HomeCardTypography.titleWeight);
          expect(questionBody.fontSize, HomeCardTypography.subtitleSize);
          expect(questionBody.fontWeight, HomeCardTypography.subtitleWeight);
          expect(
            questionAction.fontSize,
            width < 600 && scale == 1 ? 11 : HomeCardTypography.subtitleSize,
          );
          expect(questionAction.fontWeight, HomeCardTypography.titleWeight);
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 15));
          expect(tester.widget<Opacity>(slide).opacity, 1);
          expect(
            find.text('Free access to Village Plus for 3 months'),
            findsOneWidget,
          );
          expect(find.text('Explore Village Plus'), findsOneWidget);
          final plusTitle = tester.widget<Text>(
            find.text('Free access to Village Plus for 3 months'),
          ).style!;
          final plusAction = tester.widget<Text>(find.text('Explore Village Plus')).style!;
          expect(plusTitle.fontSize, HomeCardTypography.titleSize);
          expect(plusTitle.fontWeight, HomeCardTypography.titleWeight);
          expect(plusAction.fontSize, HomeCardTypography.subtitleSize);
          expect(plusAction.fontWeight, HomeCardTypography.titleWeight);
          expect(find.textContaining('March 31, 2027'), findsOneWidget);
          expect(tester.getSize(find.byType(VillageHomeRotator)), initial);
          expect(tester.getSize(find.byType(FoundingVillageBanner)), initial);
          final promoRect = tester.getRect(find.byType(FoundingVillageBanner));
          for (final finder in [
            find.text('Free access to Village Plus for 3 months'),
            find.textContaining('March 31, 2027'),
            find.textContaining('No credit card'),
            find.text('Explore Village Plus'),
          ]) {
            final rect = tester.getRect(finder);
            expect(rect.left, greaterThanOrEqualTo(promoRect.left));
            expect(rect.right, lessThanOrEqualTo(promoRect.right));
            expect(rect.top, greaterThanOrEqualTo(promoRect.top));
            expect(rect.bottom, lessThanOrEqualTo(promoRect.bottom));
          }
          if (width == 390 && scale == 1) {
            // The standalone carousel has larger, unscaled dots. Its
            // content may grow slightly; the actual fitted homepage is
            // checked against the exact reference ratio below.
            expect(initial.height, greaterThanOrEqualTo(initial.width * .24));
            expect(initial.height, lessThanOrEqualTo(initial.width * .24 + 6));
          }
          expect(tester.takeException(), isNull);
          await tester.pump(const Duration(seconds: 15));
          expect(tester.widget<Opacity>(slide).opacity, 0);
          expect(find.text('What helps you grow?'), findsOneWidget);
          expect(tester.getSize(find.byType(VillageHomeRotator)), initial);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  for (final width in [280.0, 320.0, 390.0, 600.0, 1100.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('long question and complete CTA fit at $width / $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const question =
            'What is one practical thing that helped you with '
            'showing up for a struggling friend, and why?';
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: VillageHomeRotator(
                  isPlusMember: true,
                  questionStream: Stream.value([
                    VillageQuestionSummary(
                      id: 'published',
                      question: question,
                      publishAt: DateTime.utc(2026, 12, 30, 5),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final banner = tester.getRect(
          find.byKey(const ValueKey('village-question-banner')),
        );
        final label = find.text(width == 600 && scale == 1
            ? 'Share Your\nPerspective'
            : 'Share Your Perspective');
        final body = find.text(question);
        final button = find.ancestor(
          of: label,
          matching: find.byType(FilledButton),
        );
        for (final finder in [label, body, find.text('The Village Question')]) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: finder, matching: find.byType(RichText)),
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          final rect = tester.getRect(finder);
          expect(rect.left, greaterThanOrEqualTo(banner.left));
          expect(rect.right, lessThanOrEqualTo(banner.right));
          expect(rect.top, greaterThanOrEqualTo(banner.top));
          expect(rect.bottom, lessThanOrEqualTo(banner.bottom));
        }
        expect(
          tester.getRect(button).contains(tester.getCenter(label)),
          isTrue,
        );
        expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  testWidgets('phone homepage matches the approved 675:162 banner reference', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeOverviewLayout(
            header: const SizedBox(height: 30),
            sections: [
              VillageHomeRotator(
                isPlusMember: true,
                promotionalEnd: foundingVillageDefaultEnd,
                questionStream: Stream.value([
                  VillageQuestionSummary(
                    id: 'published',
                    question: 'What helps you grow?',
                    publishAt: DateTime.utc(2026, 12, 30, 5),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    final banner = find.byKey(const ValueKey('village-question-banner'));
    final renderedHeight =
        tester.getBottomLeft(banner).dy - tester.getTopLeft(banner).dy;
    final renderedWidth =
        tester.getTopRight(banner).dx - tester.getTopLeft(banner).dx;
    expect(renderedHeight, closeTo(renderedWidth * .24, 2));
    final referenceRect = tester.getRect(banner);
    final title = find.text('The Village Question');
    final titleRect = tester.getRect(title);
    expect(titleRect.left - referenceRect.left, closeTo(renderedWidth * .20, 1));
    final divider = tester.getRect(
      find.byKey(const ValueKey('reference-question-divider')),
    );
    expect(divider.left - referenceRect.left, closeTo(renderedWidth * (455 / 675), 1));
    expect(divider.height, closeTo(renderedWidth * (89 / 675), 1));
    final label = find.text('Share Your\nPerspective');
    final cta = tester.getRect(
      find.byKey(const ValueKey('reference-question-cta')),
    );
    expect(cta.left - referenceRect.left, closeTo(renderedWidth * (477 / 675), 1));
    expect(cta.width, closeTo(renderedWidth * (156 / 675), 1));
    expect(cta.height, closeTo(renderedWidth * (55 / 675), 2));
    expect(tester.getRect(label).center.dx, lessThan(cta.right));
    expect(
      tester.widget<Text>(title).style!.fontSize,
      closeTo(tester.getSize(banner).width * 34 / 675 / 1.22, .1),
    );
    expect(
      tester.widget<Text>(find.text('What helps you grow?')).style!.fontSize,
      closeTo(tester.getSize(banner).width * 16 / 675 / 1.22, .1),
    );
    final photo = tester.widget<Image>(
      find.descendant(of: banner, matching: find.byType(Image)),
    );
    expect(photo.fit, BoxFit.cover);
    expect(photo.alignment, Alignment.centerLeft);
    // The entire card is an InkWell, so the smaller reference pill
    // retains a larger tap target around it.
    expect(renderedHeight, greaterThan(44));
    expect(tester.takeException(), isNull);
    final questionRect = tester.getRect(banner);
    await tester.pump(const Duration(seconds: 15));
    final plus = find.byKey(const ValueKey('founding-village-banner'));
    expect(tester.getRect(plus), questionRect);
    final plusPhoto = tester.widget<Image>(
      find.descendant(of: plus, matching: find.byType(Image)),
    );
    expect(plusPhoto.image, photo.image);
    expect(plusPhoto.fit, photo.fit);
    expect(plusPhoto.alignment, photo.alignment);
    expect(find.text('Explore Village Plus'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final width in [320.0, 390.0, 768.0, 1100.0]) {
    testWidgets('standard Plus shares Question height at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VillageHomeRotator(
                isPlusMember: false,
                questionStream: Stream.value([
                  VillageQuestionSummary(
                    id: 'published',
                    question: 'What helps you grow?',
                    publishAt: DateTime.utc(2026, 12, 30, 5),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final initial = tester.getRect(find.byType(VillageHomeRotator));
      await tester.pump(const Duration(seconds: 15));
      expect(tester.getRect(find.byType(VillagePlusBanner)), initial);
      expect(find.text('Village Plus'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
