import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wrenote/src/models.dart';
import 'package:wrenote/src/progress.dart';
import 'package:wrenote/src/story.dart';

void main() {
  final now = DateTime(2026, 12, 22, 12);
  Evidence ev(String k, int daysAgo, [String t = 'x']) => Evidence(k, 'Functions', t, now.subtract(Duration(days: daysAgo)));

  group('streak and xp', () {
    test('streak counts consecutive days ending today or yesterday', () {
      expect(streakDays([], now: now), 0);
      expect(streakDays([ev('fixed', 0), ev('fixed', 1), ev('fixed', 2)], now: now), 3);
      expect(streakDays([ev('fixed', 1), ev('fixed', 2)], now: now), 2); // today not done yet: streak is still alive
      expect(streakDays([ev('fixed', 2), ev('fixed', 3)], now: now), 0); // missed yesterday: broken
      expect(streakDays([ev('fixed', 0), ev('fixed', 2)], now: now), 1); // a gap stops the count
    });
    test('xp rewards proof, counts a page once, and level is one per 100', () {
      expect(xpOf([ev('retest_pass', 0), ev('fixed', 0)]), 35);
      expect(xpOf([ev('page', 0, 'p1'), ev('page', 0, 'p1'), ev('page', 0, 'p2')]), 10);
      expect(xpLevel(0), 1);
      expect(xpLevel(250), 3);
    });
  });

  group('spaced repetition', () {
    test('a new card is due; right waits longer each time; wrong comes straight back', () {
      final s = Srs();
      expect(s.isDue('a', now: now), true);
      s.review('a', true, now: now);
      expect(s.cards['a']!.box, 1);
      expect(s.isDue('a', now: now), false);
      expect(s.isDue('a', now: now.add(const Duration(days: 2))), true);
      s.review('a', true, now: now);
      s.review('a', true, now: now);
      expect(s.cards['a']!.box, 3);
      expect(DateTime(2026, 12, 22).add(const Duration(days: 7)), s.cards['a']!.due);
      s.review('a', false, now: now);
      expect(s.cards['a']!.box, 0);
      expect(s.isDue('a', now: now), true);
    });
    test('box never goes past the last one, and it survives saving', () {
      final s = Srs();
      for (var i = 0; i < 20; i++) { s.review('a', true, now: now); }
      expect(s.cards['a']!.box, srsGaps.length - 1);
      final back = Srs.fromJson(s.toJson());
      expect(back.cards['a']!.box, srsGaps.length - 1);
      expect(back.dueCount(['a', 'b'], now: now), 1);
    });
  });

  group('story card', () {
    test('five templates, eight kinds, four fonts', () {
      expect(storyTemplates.length, 5);
      expect(StoryKind.values.length, 8);
      expect(storyFonts.length, 4);
      expect(StoryStyle(template: 99).t, storyTemplates.last);
      expect(StoryStyle(font: 'Hand').family, 'cursive');
      expect(StoryStyle(accentOverride: Colors.red).accent, Colors.red);
    });
    testWidgets('exports a 1080 x 1920 PNG for every template, with a QR code and the name', (t) async {
      for (var i = 0; i < storyTemplates.length; i++) {
        final key = GlobalKey();
        final style = StoryStyle(template: i, name: 'Sam', link: 'https://example.com/abc');
        await t.pumpWidget(MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 270, height: 480, child: RepaintBoundary(key: key, child: FittedBox(child: StoryCardView(StoryContent(StoryKind.quote, 'Chain rule', 'Multiply by the inner derivative.'), style))))))));
        expect(find.text('Sam'), findsOneWidget);
        expect(find.textContaining('Multiply by the inner'), findsOneWidget);
        final bytes = (await t.runAsync(() => renderStoryPng(key)))!;
        final codec = (await t.runAsync(() => ui.instantiateImageCodec(bytes)))!;
        final frame = (await t.runAsync(() => codec.getNextFrame()))!;
        expect(frame.image.width, 1080);
        expect(frame.image.height, 1920);
        if (i == 0) {
          final jpg = (await t.runAsync(() => pngToJpg(bytes)))!;
          expect(jpg.sublist(0, 2), [0xFF, 0xD8]); // JPEG header
          final jf = (await t.runAsync(() async => (await ui.instantiateImageCodec(jpg)).getNextFrame()))!;
          expect([jf.image.width, jf.image.height], [1080, 1920]);
        }
      }
    });
  });
}
