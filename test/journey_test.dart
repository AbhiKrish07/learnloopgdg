// One uninterrupted beta journey through the real screens, offline, against a fake AI service:
// sign up, consent, notebook, add a source, study material, course, lesson, questions, progress,
// quit and reopen (data is still there), sign out, a second person (sees nothing of the first), sign back in.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wrenote/main.dart';
import 'package:wrenote/src/notebook.dart';
import 'package:wrenote/src/services.dart';

final aiCalls = <String>[];

http.Client fakeAi() => MockClient((req) async {
  final body = jsonDecode(req.body) as Map;
  final system = '${((body['messages'] as List).first as Map)['content']}';
  Map reply;
  if (system.contains('flashcards')) {
    aiCalls.add('flashcards');
    reply = {
      'cards': [
        for (var i = 1; i <= 8; i++)
          {'front': 'Term $i about the chain rule', 'back': 'Answer $i'},
      ],
    };
  } else if (system.contains('Design a short course')) {
    aiCalls.add('course');
    reply = {
      'units': [
        {
          'name': 'Basics',
          'levels': [
            {
              'title': 'Inner and outer functions',
              'summary': 'Spot the layers',
            },
            {'title': 'Multiplying slopes', 'summary': 'Combine derivatives'},
          ],
        },
        {
          'name': 'Practice',
          'levels': [
            {'title': 'Worked examples', 'summary': 'Apply it'},
          ],
        },
      ],
    };
  } else if (system.contains('Teach one concept')) {
    aiCalls.add('lesson');
    reply = {
      'concept': 'A composition has an inner function and an outer function. Differentiate the outer one, keep the inner one inside, then multiply by the derivative of the inner function.',
      'questions': [
        for (var i = 0; i < 4; i++)
          {
            'type': 'mcq',
            'q': 'Choice question ${i + 1}?',
            'options': ['Right ${i + 1}', 'Wrong', 'Wrong', 'Wrong'],
            'answer': 0,
            'why': 'Because.',
          },
        for (var i = 0; i < 2; i++)
          {
            'type': 'fill',
            'q': 'Type four ${i + 1}',
            'answers': ['4'],
            'why': 'Two plus two.',
          },
      ],
    };
  } else {
    aiCalls.add('other');
    reply = {'flags': [], 'cards': [], 'answer': 'ok'};
  }
  return http.Response(
    jsonEncode({
      'choices': [
        {
          'message': {'content': jsonEncode(reply)},
        },
      ],
    }),
    200,
  );
});

Future<void> settle(WidgetTester t, [int n = 12]) async {
  // Real time must pass too: the on-device database writes to disk outside the test clock.
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 120));
    if (i % 3 == 0)
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
  }
}

Future<void> tapText(WidgetTester t, String text, {bool last = false}) async {
  final f = last ? find.text(text).last : find.text(text).first;
  expect(f, findsWidgets, reason: 'expected to find "$text" on screen');
  await t.ensureVisible(f);
  await t.tap(f);
  await settle(t);
}

void main() {
  testWidgets(
    'beta journey: sign up, study, course, restart, second account, sign back in',
    (t) async {
      SharedPreferences.setMockInitialValues({'key': 'test-key'});
      Ai.clientFactory = fakeAi;
      addTearDown(() => Ai.clientFactory = null);
      await t.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final box = (await t.runAsync(() async {
        Hive.init(Uri.base.resolve('.dart_tool/').toFilePath());
        return Hive.openBox<String>(
          'journey${DateTime.now().microsecondsSinceEpoch}',
        );
      }))!;
      final prefs = (await t.runAsync(SharedPreferences.getInstance))!;

      Future<void> launch() async {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          WrenoteApp(prefs, box, local: true, key: UniqueKey()),
        );
        await settle(t);
      }

      // ---- 1. Sign up
      await launch();
      expect(find.text('Welcome back'), findsOneWidget);
      await tapText(t, 'New here? Create an account');
      await t.enterText(find.widgetWithText(TextField, 'Your name'), 'Sam Lee');
      await t.enterText(
        find.widgetWithText(TextField, 'you@example.com'),
        'sam@example.com',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'At least 8 characters'),
        'correct horse 9',
      );
      await tapText(t, 'Create account', last: true);

      // ---- 2. First run: the tour, then consent (Start stays disabled until the terms box is ticked)
      expect(find.text('Write like paper'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await tapText(t, 'Next');
      }
      expect(find.text('Before you start'), findsOneWidget);
      await t.tap(find.byType(CheckboxListTile).first); // allow AI
      await t.tap(find.byType(CheckboxListTile).last); // agree to terms
      await settle(t);
      await tapText(t, 'Start');

      // ---- 3. Library: empty, then a first notebook
      expect(find.text('Start your first notebook'), findsOneWidget);
      await tapText(t, 'New notebook');
      await t.enterText(
        find.widgetWithText(TextField, 'Title, e.g. Calculus: chain rule'),
        'Calculus: chain rule',
      );
      await tapText(t, 'Create');
      expect(
        find.byType(NotebookScreen),
        findsOneWidget,
        reason: 'the new notebook opens',
      );

      // ---- 4. Studio inside the notebook: add a source, make study material
      await tapText(t, 'Studio');
      await t.enterText(find.widgetWithText(TextField, 'Title'), 'My lecture');
      await t.enterText(
        find.widgetWithText(
          TextField,
          'Paste an article, lecture notes or an abstract',
        ),
        'The chain rule says the derivative of a composition multiplies the outer derivative by the inner derivative. '
        'For sin of x squared the answer is cosine of x squared times two x. Always keep the inner function inside the outer derivative.',
      );
      await tapText(t, 'Add as source');
      expect(
        find.text('My lecture'),
        findsWidgets,
        reason: 'the pasted text is now a source',
      );
      await tapText(t, 'Flashcards');
      expect(aiCalls, contains('flashcards'));
      expect(
        find.text('Back to studio'),
        findsOneWidget,
        reason: 'the finished flashcards open',
      );
      expect(find.textContaining('Term 1'), findsWidgets);
      await tapText(t, 'Back to studio');
      expect(find.text('Back to studio'), findsNothing);
      expect(
        find.text('Flashcards'),
        findsWidgets,
        reason: 'the saved flashcards are listed',
      );

      // ---- 5. Back to the Library, then the course
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(t);
      expect(find.text('Calculus: chain rule'), findsWidgets);
      await tapText(t, 'Path');
      await t.enterText(
        find.widgetWithText(
          TextField,
          'e.g. Calculus basics, Spanish for travel, How neural networks learn',
        ),
        'Chain rule basics',
      );
      await tapText(t, 'Build my course');
      expect(aiCalls, contains('course'));
      expect(find.text('Inner and outer functions'), findsWidgets);
      expect(find.text('Multiplying slopes'), findsWidgets);

      // ---- 6. A lesson: read it, answer all six questions (four right choices, two typed answers)
      await t.tap(
        find.byIcon(Icons.star_rounded).first,
      ); // the current level's round button
      await settle(t, 20);
      expect(aiCalls, contains('lesson'));
      expect(
        find.textContaining('inner function and an outer function'),
        findsOneWidget,
      );
      await tapText(t, 'Start questions');
      for (var i = 1; i <= 4; i++) {
        await tapText(t, 'Right $i');
        await tapText(t, 'Check');
        expect(find.text('Correct'), findsOneWidget);
        await tapText(t, 'Continue');
      }
      for (var i = 0; i < 2; i++) {
        await t.enterText(find.widgetWithText(TextField, 'Your answer'), '4');
        await t.pump();
        await tapText(t, 'Check');
        expect(find.text('Correct'), findsOneWidget);
        await tapText(t, i == 1 ? 'Finish' : 'Continue');
      }
      expect(find.text('Level complete'), findsOneWidget);
      expect(find.textContaining('6 of 6 correct'), findsOneWidget);
      await tapText(t, 'Continue');

      // ---- 7. Progress shows up in Growth
      await tapText(t, 'Growth');
      expect(
        find.textContaining('Inner and outer functions'),
        findsWidgets,
        reason: 'the passed level is recorded',
      );

      // ---- 8. Quit and reopen: everything is still there and nobody has to sign in again
      await launch();
      expect(find.text('Welcome back'), findsNothing);
      expect(
        find.text('Calculus: chain rule'),
        findsWidgets,
        reason: 'the notebook survived a restart',
      );
      await tapText(t, 'Path');
      expect(
        find.text('Multiplying slopes'),
        findsWidgets,
        reason: 'the course survived a restart',
      );
      final callsBefore = aiCalls.length;

      // ---- 9. Sign out. A second person signs up and sees none of the first person's data
      await tapText(t, 'Settings');
      await tapText(t, 'Sign out');
      expect(find.text('Welcome back'), findsOneWidget);
      await tapText(t, 'New here? Create an account');
      await t.enterText(
        find.widgetWithText(TextField, 'Your name'),
        'Alex Kim',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'you@example.com'),
        'alex@example.com',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'At least 8 characters'),
        'another pass 7',
      );
      await tapText(t, 'Create account', last: true);
      for (var i = 0; i < 3; i++) {
        await tapText(t, 'Next');
      }
      await t.tap(find.byType(CheckboxListTile).last);
      await settle(t);
      await tapText(t, 'Start');
      expect(
        find.text('Start your first notebook'),
        findsOneWidget,
        reason: 'a new account starts empty',
      );
      expect(
        find.text('Calculus: chain rule'),
        findsNothing,
        reason: "the first person's notebook must not leak",
      );
      await tapText(t, 'Path');
      expect(
        find.text('Multiplying slopes'),
        findsNothing,
        reason: "the first person's course must not leak",
      );
      expect(find.text('Course maker'), findsOneWidget);

      // ---- 10. Wrong password is refused; the first person signs back in and gets everything back
      await tapText(t, 'Settings');
      await tapText(t, 'Sign out');
      await t.enterText(
        find.widgetWithText(TextField, 'you@example.com'),
        'sam@example.com',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'At least 8 characters'),
        'not the password',
      );
      await tapText(t, 'Sign in', last: true);
      expect(find.text('Wrong email or password.'), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextField, 'At least 8 characters'),
        'correct horse 9',
      );
      await tapText(t, 'Sign in', last: true);
      expect(
        find.text('Calculus: chain rule'),
        findsWidgets,
        reason: 'signing back in restores the notebook',
      );
      await tapText(t, 'Path');
      expect(
        find.text('Multiplying slopes'),
        findsWidgets,
        reason: 'and the course',
      );
      expect(
        aiCalls.length,
        callsBefore,
        reason: 'reopening and switching accounts made no AI calls',
      );
    },
  );
}
